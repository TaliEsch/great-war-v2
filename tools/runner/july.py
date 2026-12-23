"""Offline, single-kit Step 4 guard migration for the Ornes return."""

import inspect
import re
from pathlib import Path

from tools.runner import carry_ids as old
from tools.runner.guard_files import digest, require

FIXTURE = "2b7708dc73d3fb68a499f62e90cd710223afb0c65b3cf752feab38011381834b"
ARCHIVE = "V2-TEST-ornes-50ba3ed08060.zip"
SEAL = "af2564a2af62d384eb58e5151f8302d488f3b13e9bf1ef5e62f8044f89be1610"

BIND = """if [[ $mode == --carryover-* ]]; then
    [[ $name == P132-M3B && $expected == @seal@ ]] || exit 2
    case ${run##*/}:$mode:$minutes in
        P132[a-c]:--carryover-capture:75|P132[d-f]:--carryover-capture:105|P132[g-i]:--carryover-load:75) ;;
        *) exit 2;;
    esac
elif [[ ${run##*/} =~ ^P132[a-i]$ || ${zip##*/} == V2-TEST-ornes-* ]]; then
    exit 2
fi
"""
LIMIT = """if [[ $name == P132-M3B ]]; then
    [[ $minutes == 75 || $minutes == 105 ]] || exit 2
elif [[ $minutes == 45 ]]; then"""
IMPORT = """if [[ $mode == --carryover-capture && $minutes == 75 ]]; then
    "$D/game-fixture" import P109-M3A "$zip" >/dev/null
    echo 'fixture import: P109-M3A verified'
fi
"""
WINDOW = """
def watch_seconds(step, run, argv):
    if step != 4:
        return 2100
    require(len(argv) == 8 and argv[2] == b"--mod" and argv[7] == b"")
    require(argv[5] == b"P132-M3B" and argv[3].split(b"/")[-1] == b"@archive@")
    require((argv[4], argv[6]) == window(run.name))
    return (int(argv[6]) + 20) * 60

"""


def window(run):
    """Shared by the pinned watch and fixture. Neither may infer a default operation."""

    if re.fullmatch("P132[a-c]", run):
        return b"--carryover-capture", b"75"
    if re.fullmatch("P132[d-f]", run):
        return b"--carryover-capture", b"105"
    if re.fullmatch("P132[g-i]", run):
        return b"--carryover-load", b"75"
    raise ValueError("wrong series")


def guards(session, extension):
    """Admit exactly the two independent capture routes and one reload route."""

    require(re.fullmatch("[0-9a-f]{64}", SEAL) and re.fullmatch(r"V2-TEST-ornes-[0-9a-f]{12}\.zip", ARCHIVE))
    shell, migrated = old.migrate(session, extension)
    change = old._replace
    # Bind before the watch rewrite: on the host this expression is inside
    # the branch replaced by watch_seconds; an independent caller check must
    # enforce the same name if the guard keeps it outside that branch.
    code = change(migrated.decode(), f'rb"{old.FIXTURE}"', 'rb"P132-M3B"')
    code = old._recovery_watch(code)
    script = old._recovery_shell(shell.decode())
    script = change(script, old.ARGS, "    [[ $# == 3 && $2 == P132-M3B && ${zip##*/} == " + ARCHIVE + " ]] || exit 2")
    script = change(script, old.LIMIT, LIMIT)
    script = change(script, old.BIND, BIND.replace("@seal@", SEAL))
    script = change(script, "^P10[89][a-z]?$", "^P132[a-i]$")
    start = "if [[ $mode == --save-fixture ||"
    script = change(script, start, IMPORT + start)
    code = change(code, '"P109[o-w]"', '"P132[a-i]"')
    code = change(code, old.WINDOW, "\n" + inspect.getsource(window) + WINDOW.replace("@archive@", ARCHIVE))
    return script.encode(), code.encode()


JUNE_ZIP = "d71ae252ce48a1fb0bc54a7b11d3a96df4925392f26e0cd561ffe3fe6aef2bdb"
JUNE_META = "7b77c9012744e7157387173c227434f21d00c6a2d4611ad917b4b28f07851875"
JUNE_SAVE = "8a0f36adbb6beaa25cad0951de03ce06e88c5b7043e726ff3bb899d7908487be"

# Inject these policies only in the review copy. No additional switch, argument,
# fallback or environment variable on the ordinary fixture command.
ATTEST = r"""
def attest(stack, archive, manifest):
    with regular(directory(stack, manifest.parent), manifest.name) as src:
        lines = [line for line in src if b'"buildid"' in line.lower()]
        require(len(lines) == 1 and re.fullmatch(rb'\s*"buildid"\s+"17044257"\s*', lines[0]))
    require(archive.name == ARCHIVE and archive.is_absolute() and '..' not in archive.parts)
    with regular(directory(stack, archive.parent, private=True), archive.name) as src:
        require(digest(src) == SEAL)
    root = directory(stack, HOST)
    with regular(root, '.game-zip-sha256') as pin:
        require(stat.S_IMODE(os.fstat(pin.fileno()).st_mode) == 0o400)
        require(pin.read() == (SEAL + '\n').encode())
    result = []
    for name in ('.game-run-active', '.game-session-snapshot.ok'):
        with regular(root, name, private=True) as marker:
            st = os.fstat(marker.fileno())
            require(st.st_size == 0)
            result.append((st.st_dev, st.st_ino, st.st_ctime_ns))
    return result


"""

POLICY = (
    r"""
def caller(mode, name, archive):
    host = Path(__file__).parent
    require(host == HOST and not Path(__file__).is_symlink())
    parent = Path('/proc') / str(os.getppid())
    log = Path(os.readlink(parent / 'fd/1'))
    require(log.parent.parent == host / 'play-evidence' and log.name == 'runner.log')
    require((parent / 'exe').resolve() == Path('/usr/bin/bash'))
    argv = (parent / 'cmdline').read_bytes().split(b'\0')
    flag, minutes = window(log.parent.name)
    require(argv[1:] == [os.fsencode(host / 'game-session'), b'--mod', os.fsencode(archive),
                         flag, b'P132-M3B', minutes, b''])
    shortcut = flag == b'--carryover-capture' and minutes == b'75'
    if mode == 'import' and shortcut:
        require(name == 'P109-M3A')
    else:
        require(name == 'P132-M3B' and (mode == 'capture') == (flag == b'--carryover-capture'))
    return shortcut


"""
    + ATTEST
    + r"""
def imported(stack, store, previous):
    fixture, save, expected, checksum = metadata(stack, store, 'P109-M3A', ('17044257', JUNE_ZIP))
    require(checksum == JUNE_META and expected == JUNE_SAVE and save.casefold() not in previous)
    with regular(fixture, save, private=True) as src:
        require(digest(src) == JUNE_SAVE)
    return save


def exclude(folder, save):
    aliases = [n for n in os.listdir(folder) if n.rstrip(' .').casefold() == save.casefold()]
    require(aliases == [save])
    with regular(folder, save) as src:
        require(digest(src) == JUNE_SAVE, 'June save changed')


def run(stack, mode, name, archive):
    os.umask(0o077)
    archive = Path(archive)
    shortcut = caller(mode, name, archive)
    steam = STEAM.resolve(strict=True)
    manifest = steam / MANIFEST
    initial = attest(stack, archive, manifest)
    previous = names(saves(stack, directory(stack, HOST / '.game-session-snapshot')))
    store = directory(stack, HOST / 'play-evidence/fixtures', private=True)
    profile = directory(stack, steam / PROFILE)
    save = imported(stack, store, previous) if shortcut else None
    capturing = mode == 'capture'
    folder = saves(stack, profile) if capturing else None
    if capturing and save:
        require(folder is not None)
        exclude(folder, save)
        previous.add(save.casefold())

    def verify():
        require(shortcut == caller(mode, name, archive) and initial == attest(stack, archive, manifest))
        if save:
            require(imported(stack, store, set()) == save)
            if capturing:
                exclude(folder, save)

    key = ('17044257', JUNE_ZIP if shortcut and not capturing else SEAL)
    context = Snapshot(previous, key, verify)
    if capturing:
        require(name.casefold() not in names(store))
        capture(stack, store, name, folder, context)
    else:
        import_save(stack, store, name, profile, context)


"""
)


def _roots(script):
    """Bind only the private host's existing defaults; never accept caller paths."""

    def path(key, var):
        start = key + "=${" + var + ":-"
        (line,) = (line for line in script.splitlines() if line.startswith(start))
        require(line.endswith("}"))
        result = Path(line[len(start) : -1])
        require(result.is_absolute() and ".." not in result.parts)
        return result

    user, acf = path("U", "TWWF_GUARD_U"), path("ACF", "TWWF_ACF")
    steam = acf.parent.parent
    host = path("S", "TWWF_GUARD_S").parent
    return dict(HOST=host, STEAM=steam, PROFILE=user.relative_to(steam), MANIFEST=acf.relative_to(steam))


def host_paths(code, original, pins):
    """Seal the existing host paths and modes into a standalone fixture helper."""
    # Private fixtures stay 0700/0600. The existing Steam and host directories
    # can be group-writable, never world-writable. Refuse links and shared files.
    private_checks = 2  # directory and file
    require(code.count("not st.st_mode & 0o022") == private_checks)
    code = code.replace("not st.st_mode & 0o022", "not st.st_mode & 0o002")
    for key, path in _roots(original.decode()).items():
        code += f"{key} = Path({str(path)!r})\n"
    for key, value in pins.items():
        code += f"{key} = {value!r}\n"
    return code


def fixture(original):
    """Generate a private, single-purpose fixture from the reviewed exclusive copy primitive."""
    require(digest(original) == FIXTURE)
    pins = dict(ARCHIVE=ARCHIVE, SEAL=SEAL, JUNE_ZIP=JUNE_ZIP, JUNE_META=JUNE_META, JUNE_SAVE=JUNE_SAVE)
    require(re.fullmatch("[0-9a-f]{64}", SEAL))
    base = Path(__file__).with_name("game-fixture").read_text()
    base = old._replace(base, '"capture", "verify"', '"capture"')
    code = base[: base.index("def binding(")] + base[base.index("def saves(") : base.index("def listed(")]
    code = old._replace(code, "len(manual or new)", "len(manual)")
    code = old._replace(code, "return (manual or new)[0]", "return manual[0]")
    code = old._replace(code, "one new manual save or one autosave", "one new manual save")
    code = old._replace(
        code,
        "checksum = write_file(cleanup, staged, save, src)",
        "checksum = write_file(cleanup, staged, save, src)\n            require(checksum != JUNE_SAVE)",
    )
    code = host_paths(code, original, pins)
    return (code + "\n" + inspect.getsource(window) + POLICY + base[base.index("if __name__ ==") :]).encode()
