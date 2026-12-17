"""Host side of tools/maps/studio/launch. No input or display operations here."""

import fcntl
import hashlib
import os
import re
import stat
import subprocess as sp
import sys
from contextlib import suppress
from pathlib import Path

from tools.twwf import thermal

from . import drive, mapio
from .mapio import DOCS, ROOT, private

LOCK_FIELDS = 9
REQUIRED_NICE = 19


def check(condition, reason):
    """Refuse uncertain host state."""
    if not condition:
        raise SystemExit(reason)


LOCK = Path("/home/tali/Tali/AI/GreatWar/editor-lock")
SLOTS = tuple(LOCK.with_name(f"editor-slot-{i}.lock") for i in (1, 2))


def _slot_matches(st):
    # The wrapper creates slots independently, so earlier slots may not exist yet.
    for path in SLOTS:
        with suppress(FileNotFoundError):
            if os.path.samestat(st, path.stat()):
                return True
    return False


def held(pid):
    """Return the actual flock inode held by this process, never just an open fd."""
    # editor-lock opens a descriptor in bash and flocks it in a short-lived
    # subprocess. Check fdinfo for the actual locked open file description;
    # /proc/locks can report the exited flock PID, not the living shell.
    base = Path("/proc") / str(pid)
    for fd in (base / "fd").iterdir():
        try:
            st = fd.stat()
            if not _slot_matches(st):
                continue
            dev = st.st_dev
            ident = f"{os.major(dev):02x}:{os.minor(dev):02x}:{st.st_ino}"
            for line in (base / "fdinfo" / fd.name).read_text().splitlines():
                parts = line.split()
                if (
                    len(parts) == LOCK_FIELDS
                    and parts[0] == "lock:"
                    and parts[2:5] == ["FLOCK", "ADVISORY", "WRITE"]
                    and parts[6:] == [ident, "0", "EOF"]
                ):
                    return st.st_ino
        except FileNotFoundError:
            continue  # e.g. transient directory fd


def locked():
    """Require the same live editor slot in the worker and coordinator."""
    check(not any(p.is_symlink() for p in SLOTS), "linked coordinator")
    mine = held("self")
    check(mine and mine == held(os.getppid()), "editor slot required; use heavy claim and launch")
    return mine


def peer(pid, parents, mine):
    """Recognize only a verified second editor tree."""
    # Only discount descendants of the other live editor-slot owner. A
    # similarly named Wine process elsewhere must still stop the launch.
    seen = set()
    while pid in parents and pid not in seen:
        seen.add(pid)
        parent, command = parents[pid]
        if re.match(r"^(?:/bin/)?bash " + re.escape(str(LOCK)) + r" (?!\-\-game\b)", command):
            try:
                other = held(pid)
            except OSError:
                return False
            return other and other != mine
        pid = parent
    return False


def idle(mine=None):
    """Veto game activity even when an editor peer exists."""
    processes = sp.check_output(["ps", "-Aww", "-o", "pid=,ppid=,comm=,args="], timeout=10, text=True, errors="replace")
    parents = {}
    suspect = []
    for raw in processes.splitlines():
        line = raw
        match = re.match(r"^\s*(\d+)\s+(\d+)\s+(\S+)\s+(.*)", line)
        if match:
            pid, parent, name, args = match.groups()
            parents[pid] = (parent, args)
            line = name + " " + args
        if re.search(
            r"(?i)^\s*(?:\S+\.exe\b|wine|proton|greatwar|thegreatwar|public_pg|"
            r"pressure-vessel|reaper\b|steam-launch-wr)|"
            r"(?:[\\/ ]TheGreatWar[\\/]|[\\/]compatdata[\\/]2109370\b|SteamLaunch AppId=)",
            line,
        ):
            suspect.append((pid if match else None, line))
    for pid, line in suspect:
        if (
            mine
            and pid
            and not re.search(
                r"(?i)Client(?:Launcher)?G\d+|InstanceServerG|SteamLaunch AppId=|compatdata[\\/]2109370", line
            )
            and peer(pid, parents, mine)
        ):
            continue
        raise SystemExit(
            "Possible game process; refusing editor ("
            + ("shell or tool" if line.split()[0] in ("bash", "sh", "node", "python3") else "other")
            + ")"
        )


def inkling(user=False):
    """Require the known service inactive; fail on unknown state."""
    cmd = ["systemctl", "--no-ask-password"] + (["--user"] if user else [])

    def state():
        """Read both load and activity state from the same manager."""
        return sp.check_output(
            [*cmd, "show", "llama.service", "-p", "LoadState", "-p", "ActiveState"], timeout=10, text=True
        ).splitlines()

    s = state()
    if user and set(s) == {"LoadState=not-found", "ActiveState=inactive"}:
        return
    check("LoadState=loaded" in s, "Cannot identify Inkling")
    if "ActiveState=active" in s:
        sp.run([*cmd, "stop", "llama.service"], check=True, timeout=30)
    check("ActiveState=inactive" in state(), "Inkling not inactive")


DATA = Path("/home/tali/Tali/AI/GreatWar/twwf-extended/work/game/Data")
NAMES = {
    "CONFIG.MEG",
    "MAPS.MEG",
    "MEGAFILES.XML",
    "MODELS.MEG",
    "MOVIES.MEG",
    "MUSIC.MEG",
    "SFX2D_ALL.MEG",
    "SFX2D_DE-DE.MEG",
    "SFX2D_EN-US.MEG",
    "SFX2D_ES-ES.MEG",
    "SFX2D_FR-FR.MEG",
    "SFX2D_RU-RU.MEG",
    "SFX3D.MEG",
    "SHADERS.MEG",
    "TEXTURES1.MEG",
    "TEXTURES2.MEG",
    "TEXTURES3.MEG",
    "TEXTURES4.MEG",
}


EDITOR = "Public_PGTerrainEditor64.exe"
BINS = {
    "game/" + EDITOR: "d9b08a85535e22a04ba8cd3780d1f5a44dd8060ce55bf7190f847bf4a61554e7",
    "game/mfc140.dll": "85c9fca2e4d833487fd1b191ebf3575e7bad65b93928f7013049b1238ddcba68",
    "x/usr/bin/Xvfb": "4adf27968d6f78f329f88beb71cbd3d181fa2018850a95ae3716afae2ae236c9",
}


def data(folder):
    """Accept standalone Data and only authorized aliases; always mount it read-only."""

    def inventory(root):
        """Never follow an alias, including on the reference side."""
        private(root)
        files = {p.name: p.lstat() for p in root.iterdir()}
        check(files.keys() == NAMES, "different Data contents")
        for st in files.values():
            check(stat.S_ISREG(st.st_mode) and st.st_uid == os.getuid() and st.st_size, "unsafe Data")
        return files

    shared = {name: st for name, st in inventory(folder).items() if st.st_nlink > 1}
    if shared:
        reference = inventory(DATA)
        check(all(os.path.samestat(st, reference[name]) for name, st in shared.items()), "unexpected Data link")


def independent(root, *, runtime=False, skip=None):
    """Never follow links; only permit Proton-internal aliases in the sandbox."""
    private(root)
    links = {}

    def visit(directory):
        """Walk real directories, accounting for every internal hard link."""
        for path in directory.iterdir():
            if path == skip:
                continue
            st = path.lstat()
            check(st.st_uid == os.getuid(), "foreign owner")
            if stat.S_ISDIR(st.st_mode):
                visit(path)
            elif runtime and stat.S_ISLNK(st.st_mode):
                # Proton's z: targets the namespace root. No host-side following,
                # and no absolute links into host home, Steam or another prefix.
                target = path.readlink()
                local = Path("/") / root.name / path.relative_to(root).parent / target
                dest = Path(os.path.normpath(local))
                check(
                    (dest == Path("/") and path.name == "z:")
                    or dest.is_relative_to("/" + root.name)
                    or dest.is_relative_to("/proton")
                    or dest.is_relative_to("/usr")
                    or dest
                    in {
                        Path("/home") / name
                        for name in ("Documents", "Desktop", "Downloads", "Pictures", "Music", "Videos")
                    },
                    "external runtime link",
                )
            else:
                check(stat.S_ISREG(st.st_mode), "unexpected file or link")
                if st.st_nlink > 1:
                    check(runtime, "linked file")
                    key = (st.st_dev, st.st_ino)
                    links[key] = links.get(key, st.st_nlink) - 1

    visit(root)
    check(not any(links.values()), "file shared with another tree")


def binaries(work):
    """Verify the original private editor inputs; never provision from Steam."""
    check([p.name for p in (work / "game").iterdir() if p.suffix.lower() == ".exe"] == [EDITOR], "foreign executable")
    for name, pin in BINS.items():
        path = work / name
        check(path.resolve() == path and path.is_file() and mapio.digest(path) == pin, "unreviewed " + name)
    for name in ("proton/version", "proton/proton"):
        path = work / name
        check(path.resolve() == path and path.is_file(), "invalid runtime")
    check((work / "proton/version").read_text().strip() == "1795447021 proton-11.0-3-x86_64", "Proton version")


def bind(work, job, run):
    """Bind private roots, then mask Data and any selected map overlay."""
    args = []
    for name in ("proton", "x", "game", "home", "prefix", "inputs"):
        src = work / name
        independent(src, runtime=name in ("proton", "prefix"), skip=work / "game/Data")
        args.extend(["--bind" if name in ("home", "prefix", "game") else "--ro-bind", str(src), "/" + name])
    data(work / "game/Data")
    binaries(work)
    args.extend(["--ro-bind", str(work / "game/Data"), "/game/Data"])
    maps = work / DOCS
    # Never resolve a Proton-internal alias against the host's home directory.
    for path in reversed((maps, *maps.parents)):
        if path.is_relative_to(work / "prefix"):
            check(not path.is_symlink(), "unsafe Documents")
    if job.mode == "init":
        check(not any((work / "prefix").iterdir()), "need fresh prefix")
        if job.policy:
            mapio.overlay(work, job, run)  # authenticate, never mount before init
        return args
    check((work / "prefix/pfx").is_dir(), "uninitialized prefix")
    if maps.exists():
        independent(maps)
    source, extras = mapio.overlay(work, job, run)
    if source != maps:
        independent(source)
        if job.mode in ("sparse", "sealed", "duplicate", "author", "sample"):
            check(not any(maps.glob("*")), "unexpected Documents maps")
        args.extend(extras)
        args.extend(["--ro-bind" if job.readonly else "--bind", str(source), "/" + DOCS])
    mapio.selections(job, [p.name for p in source.glob("*")])
    return args


def sandbox(work, run, job, sensor):
    """One closed namespace, local display and in-namespace temperature monitor."""
    args = [
        "bwrap",
        "--unshare-all",
        "--unshare-user",
        "--disable-userns",
        "--die-with-parent",
        "--new-session",
        "--clearenv",
        "--proc",
        "/proc",
        "--dev",
        "/dev",
        "--tmpfs",
        "/tmp",
        "--tmpfs",
        "/run",
        "--dir",
        "/run/xdg",
        "--dir",
        "/steam",
    ]
    for d in ["bin", "lib", "lib64", "sbin"]:
        args.extend(["--symlink", "usr/" + d, "/" + d])
    for d in [
        "/usr",
        "/etc/fonts",
        "/etc/ld.so.cache",
        "/etc/passwd",
        "/etc/group",
        "/etc/localtime",
        "/etc/X11/xkb",
        "/sys/devices/system/cpu",
    ]:
        args.extend(["--ro-bind", d, d])
    # Debian NumPy resolves these via alternatives. Link only to libraries
    # already on the read-only /usr mount, never expose host /etc/alternatives.
    for lib in ("blas", "lapack"):
        soname = f"lib{lib}.so.3"
        args.extend(
            [
                "--symlink",
                f"/usr/lib/x86_64-linux-gnu/{lib}/{soname}",
                "/etc/alternatives/" + soname + "-x86_64-linux-gnu",
            ]
        )
    args.extend(bind(work, job, run))
    args.extend(["--bind", str(run), "/evidence", "--ro-bind", str(sensor.resolve(strict=True)), "/temp"])
    if job.readonly and "layer" in job.options:
        args.extend(["--ro-bind", str(run / "copy"), "/evidence/copy"])
    for name in ("drive.py", "mapio.py", "screen.py", "thermal.py"):
        package = "tools/twwf" if name == "thermal.py" else "tools/maps"
        path = ROOT / package / name
        check(path.resolve() == path and path.is_file(), "unsafe module")
        args.extend(["--ro-bind", str(path), "/drive.py" if name == "drive.py" else f"/{package}/{name}"])
    args.extend(["--ro-bind", str(mapio.CONFIG), "/maps/editor.json"])
    env = dict(
        PATH="/usr/bin:/bin",
        HOME="/home",
        USER="tali",
        LANG="C.UTF-8",
        DISPLAY=":93",
        XDG_RUNTIME_DIR="/run/xdg",
        STEAM_COMPAT_DATA_PATH="/prefix",
        STEAM_COMPAT_CLIENT_INSTALL_PATH="/steam",
        STEAM_COMPAT_INSTALL_PATH="/game",
        VK_DRIVER_FILES="/usr/share/vulkan/icd.d/lvp_icd.json",
        __EGL_VENDOR_LIBRARY_FILENAMES="/usr/share/glvnd/egl_vendor.d/50_mesa.json",
        LIBGL_ALWAYS_SOFTWARE="1",
        LP_NUM_THREADS="1",
        OPENBLAS_NUM_THREADS="1",
        DXVK_FRAME_RATE="6" if job.policy == "sparse" else "12",
        PROTON_USE_WINED3D="1",
        PROTON_USE_XALIA="0",
        DXVK_LOG_LEVEL="info",
        DXVK_LOG_PATH="Z:\\evidence",
        WINEDEBUG="-all,err+all",
    )
    env.update(
        STEPS_HASH=hashlib.sha256(job.steps.encode("ascii")).hexdigest(),
        MAPS_READONLY=str(int(job.readonly)),
        BIND_MODE=job.mode,
    )
    for key, val in env.items():
        args.extend(["--setenv", key, val])
    # -E -s excludes Python environment/user packages. The package root is
    # the otherwise empty namespace root, never a writable game directory.
    args.extend(["--chdir", "/", "/usr/bin/python3", "-EsB", "-m", "tools.twwf.thermal"])
    return args


def main(tag, name, version=None):
    """Only under editor-lock; keep the slot and independent prefix lock to teardown."""
    slot = locked()
    check(os.sched_getaffinity(0) == {0} and os.nice(0) == REQUIRED_NICE, "require slot wrapper")
    check(Path.cwd() == ROOT and re.fullmatch("[a-zA-Z0-9_-]+", tag), "bad checkout or tag")
    os.umask(0o077)
    job = mapio.recipe(name, version)
    drive.validate(job.steps, job.mode)
    work = ROOT / "work"
    private(work, exact=True)
    if job.lead:
        work /= "lead-editor"
        private(work, exact=True)
    sp.run(["git", "check-ignore", "-q", str(work / "probe")], check=True, timeout=10)
    fd = os.open(work, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        (work / "runs").mkdir(mode=0o700, exist_ok=True)
        private(work / "runs", exact=True)
        run = work / "runs" / tag
        run.mkdir(mode=0o700)
        (run / "steps").write_text(job.steps)
        sensor = thermal.sensor()
        watch = thermal.Window()
        thermal.read(sensor, watch)
        args = sandbox(work, run, job, sensor)
        peer_slot = None if job.mode == "pocket" else slot
        idle(peer_slot)
        inkling(user=True)
        inkling()
        idle(peer_slot)
        check(locked() == slot, "lost slot")
        thermal.read(sensor, watch)
        args.append(watch.token())
        # The in-namespace alarm and thermal abort terminate the driver. PID 1
        # then reaps all children before bwrap returns to the coordinator.
        with (run / "console").open("x") as out:
            code = sp.run(args, check=False, stdin=sp.DEVNULL, stdout=out, stderr=sp.STDOUT).returncode
        check(locked() == slot, "lost slot")
        if job.policy == "sparse":
            data(work / "game/Data")
            mapio.confirm(work, run, code, job)
        raise SystemExit(code)
    finally:
        os.close(fd)


if __name__ == "__main__":
    main(*sys.argv[1:])
