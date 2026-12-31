"""Copy 2 supervisor, outside the game service. Never touch another job's controls."""

import os
import re
import runpy
import signal
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).parent.resolve(strict=True)
P = runpy.run_path(str(ROOT / "progress.py"))
require = P["require"]
CONTROL = Path.home() / "setup" / "copy2.sh"
START_SECONDS = 15
DRAIN_SECONDS = 180
PAIRED_HOT = 88_000
START_TICK = 19  # /proc/PID/stat, indexed after the closing parenthesis


def receipt(path, data):
    with path.open("xb") as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())


def identity(record):
    return (":".join(map(str, record.ids)) + "\n").encode("ascii")


def bound(root, name):
    record = P["Record"](root, "2", name)
    path = record.folder / "operator.started"
    info = P["private"](path)
    require(P["regular"](path, 256) == identity(record))
    return record, info.st_mtime_ns


def private_screen(path, pattern):
    info = P["private"](path)
    result = re.fullmatch(pattern, P["regular"](path, 128))
    require(result and path.lstat().st_ctime_ns == info.st_ctime_ns)
    require(int(result[1][1:]) > 1)
    return result.groups(), info


SCREEN = rb"(:[1-9][0-9]*) (gamescope-(?:0|[1-9][0-9]*))"


def other(root):
    path = root / ".game-session-screen"
    try:
        path.lstat()
    except FileNotFoundError:
        try:
            (root / ".game-run-active").lstat()
        except FileNotFoundError:
            return None
        raise ValueError("missing paired screen") from None
    return private_screen(path, SCREEN + rb" ([1-9][0-9]{0,9})\n")[0]


def screen(root, name, pid):
    record, since = bound(root, name)
    path = Path.home() / "setup/gw-second.env"
    (x, wayland), info = private_screen(path, SCREEN + rb"\n")
    require(since <= info.st_mtime_ns <= time.time_ns())
    pair = other(root)
    require(not pair or (x != pair[0] and wayland != pair[1]))
    key = record.folder / "operator.screen"
    version = f"{info.st_dev}:{info.st_ino}:{info.st_ctime_ns} ".encode() + x + b" " + wayland
    try:
        receipt(key, version)
    except FileExistsError:
        P["private"](key)
        require(P["regular"](key, 256) == version)
    P["permit"](root, "2", name, pid)
    require(path.lstat().st_ctime_ns == info.st_ctime_ns and other(root) == pair)
    print(x.decode("ascii"), wayland.decode("ascii"))


def process(pid, proc):
    folder = proc / str(pid)
    require(pid > 1 and folder.stat().st_uid == os.getuid())
    row = (folder / "stat").read_bytes()
    head, sep, rest = row.rpartition(b") ")
    fields = rest.split()
    require(sep and len(fields) > START_TICK and fields[0] not in (b"Z", b"X"))
    return head, int(fields[1]), int(fields[3]), int(fields[START_TICK])


def paired(root, proc=Path("/proc")):
    """Attribute only the live ancestor of Copy 1's pinned isolated network anchor."""
    pair = other(root)
    net = root / ".game-session-net"
    if pair is None:
        try:
            net.lstat()
        except FileNotFoundError:
            return None
        raise ValueError("orphaned network marker")
    marks = []
    for path in (root / ".game-run-active", root / ".game-session-screen", net):
        info = P["private"](path)
        marks.append((info.st_dev, info.st_ino, info.st_ctime_ns))
    raw = P["regular"](net, 128)
    require(re.fullmatch(rb"[1-9][0-9]* [1-9][0-9]* [1-9][0-9]*\n", raw))
    anchor, start, ino = map(int, raw.split())
    require((proc / str(anchor) / "ns/net").stat().st_ino == ino != (proc / "self/ns/net").stat().st_ino)
    gs = int(pair[2])
    head, _, sid, born = process(gs, proc)
    # The compositor renames its main thread after startup (P265h).
    require(head in (f"{gs} (gamescope".encode(), f"{gs} (gamescope-wl".encode()))
    require(sid > 1 and born <= start)
    scope = proc / str(gs)
    require(os.readlink(scope / "exe") == "/usr/games/gamescope")
    with (scope / "cmdline").open("rb") as command:
        first = b"/usr/games/gamescope\0"
        require(command.read(len(first)) == first)
    current = anchor
    for _ in range(16):
        _, parent, group, tick = process(current, proc)
        require(group == sid and (current != anchor or tick == start))
        if parent == gs:
            return gs, born, sid, anchor, start, ino, marks, pair
        current = parent
    raise ValueError("orphaned display")


def members(pattern):
    result = subprocess.run(
        ["pgrep", "-u", str(os.getuid()), "-f", pattern], capture_output=True, timeout=1, check=False
    )
    if result.returncode == 1 and not result.stdout and not result.stderr:
        return ()
    require(result.returncode == 0 and not result.stderr and re.fullmatch(rb"(?:[1-9][0-9]*\n)+", result.stdout))
    return tuple(sorted(map(int, result.stdout.split())))


def sample(root):
    pair = paired(root)
    launchers = members(r"gw-secon[d]|steam-link\.p[y]")
    scopes = members(r"gamescop[e] ")
    return pair, launchers, scopes


def inventory(root):
    before = sample(root)
    require(sample(root) == before)
    pair, launchers, scopes = before
    raw = len(set(launchers) | set(scopes))
    owner = None
    if pair:
        require(scopes.count(pair[0]) == 1 and pair[0] not in launchers)
        owner = pair[0]
    print(f"programs left: {raw - int(owner is not None)}")
    print(f"raw: {raw} Copy 1 PID: {owner or 'none'}")


def game_state():
    result = subprocess.run(
        ["systemctl", "--user", "is-active", "copy2-game.service"],
        check=False,
        capture_output=True,
        text=True,
        timeout=1,
    )
    return {
        (0, "active"): "open",
        (0, "reloading"): "open",
        (3, "activating"): "starting",
        (3, "deactivating"): "draining",
        (3, "inactive"): "closed",
        (3, "failed"): "closed",
        (4, "unknown"): "closed",
        (4, "inactive"): "closed",
    }.get((result.returncode, result.stdout.strip()))


def status():
    result = subprocess.run([CONTROL, "status"], check=True, capture_output=True, text=True, timeout=7)
    state, count, *_ = result.stdout.splitlines()
    require(state in ("OPEN", "STARTING", "DRAINING", "CLOSED") and re.fullmatch(r"programs left: [0-9]+", count))
    return state == "OPEN", state == "CLOSED" and count == "programs left: 0"


def close(name):
    # The same run-bound, serialized stop as the operator. No second attempt.
    subprocess.run([CONTROL, "stop", name], timeout=12, check=True)


def drain(record=None):
    until = time.monotonic() + DRAIN_SECONDS
    while time.monotonic() < until:
        if record:
            record.check()
        try:
            closed = status() == (False, True)
        except subprocess.CalledProcessError:
            # Processes can disappear between the two inventory samples.
            closed = False
        if closed:
            if record:
                record.check()
            print("CLOSED programs left: 0", flush=True)
            return
        time.sleep(0.25)
    raise ValueError("drain unconfirmed")


class Lifetime:
    """Serve the point gates until closure begins; never issue a permit through drain."""

    def __init__(self, root, thermal):
        self.paired = root / ".game-run-active"
        self.hot_since = None
        self.until = time.monotonic() + START_SECONDS
        self.opened = False
        self.thermal = thermal
        self.window = thermal["Window"]()
        self.peak = 0

    def sample(self):
        # Preserve the game's own paired, memory and time caps. Reject a bad sensor or 95°C now.
        raw = self.thermal["sensor"]().read_text()
        require(re.fullmatch(r"[1-9][0-9]{0,5}\n?", raw))
        value = int(raw)
        if value > self.peak:
            print(f"Copy 2 peak Tctl {value}", flush=True)
            self.peak = value
        now = time.monotonic_ns()
        require(self.window.accept(now, value))
        try:
            self.paired.lstat()
        except FileNotFoundError:
            self.hot_since = None
            return
        if value < PAIRED_HOT:
            self.hot_since = None
        elif self.hot_since is None:
            self.hot_since = now
        require(self.hot_since is None or now - self.hot_since < self.thermal["HOLD"])

    def __call__(self):
        self.sample()
        state = game_state()
        require(state is not None)
        if state == "open":
            self.opened = True
        elif self.opened or state == "draining":
            return False
        else:
            require(time.monotonic() < self.until)
        return True


def terminate(*_args):
    raise ValueError("monitor terminated")


def watch(root, name):
    record = P["Record"](root, "2", name)
    # A successful or interrupted start spends this job. Do not unlink even on failure.
    receipt(record.folder / "operator.started", identity(record))
    previous = signal.signal(signal.SIGTERM, terminate)
    try:
        record.check()
        thermal = runpy.run_path(str(root / "thermal.py"))
        P["supervise"](root, "2", name, Lifetime(root, thermal), record)
        drain(record)
    except BaseException:
        try:
            record.stop()
        finally:
            # On failure exit immediately: BindsTo must tear down the game unit.
            close(name)
            drain()
        raise
    finally:
        signal.signal(signal.SIGTERM, previous)


def main(root, args):
    os.umask(0o077)
    if args == ["inventory"]:
        inventory(root)
        return
    mode, name, *extra = args
    require(re.fullmatch(P["RUN"], name))
    require(not extra or mode in ("permit", "screen"))
    if mode == "idle":
        require(status() == (False, True))
    elif mode == "watch":
        watch(root, name)
    elif mode == "flush":
        bound(root, name)[0].stop()
    else:
        require(mode in ("permit", "screen"))
        (pid,) = extra
        require(int(pid) > 1)
        if mode == "screen":
            screen(root, name, int(pid))
        else:
            P["permit"](root, "2", name, int(pid))


if __name__ == "__main__":
    try:
        main(ROOT, sys.argv[1:])
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        known = {"operator STOP": "STOP"}
        reason = known.get(str(error), type(error).__name__)
        print(f"stop reason=operator need=active got={reason}", flush=True)
        sys.exit(75)
