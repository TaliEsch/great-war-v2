"""Copy 2 supervisor, outside the game service. Never touch another job's controls."""

import fcntl
import os
import re
import runpy
import signal
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).parent.resolve(strict=True)
P = runpy.run_path(str(ROOT / "progress.py"))
require = P["require"]
CONTROL = Path.home() / "setup" / "copy2.sh"
FILES = P["FILES"]
PEER_SECONDS = FILES["PEER_SECONDS"]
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


class PeerSettledError(Exception):
    """Refuse a stale action without converting a successful peer boot to STOP."""


def peer_owner(root, proc):
    try:
        return watcher_identity(root, proc)
    except OSError as error:
        raise ValueError("missing live peer") from error


def watcher_identity(root, proc):
    # Identify the listener, then demand a fresh permit from that same PID.
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(1)
        client.connect(str(P["endpoint"](root, "1")))
        pid, uid, _ = struct.unpack("3i", client.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))
        require(uid == os.getuid() and pid > 1)
    name = P["permit"](root, "1", watcher=pid)
    _, parent, sid, tick = process(pid, proc)
    command = (proc / str(pid) / "cmdline").read_bytes().split(b"\0")
    expected = ["python3", "-IB", root / "progress.py", "watch", "1", name, str(parent), ""]
    require(command == list(map(os.fsencode, expected)))
    _, _, session, born = process(parent, proc)
    require(session == sid and sid > 1 and born <= tick)
    with (proc / str(parent) / "cmdline").open("rb") as args:
        prefix = b"/bin/bash\0" + os.fsencode(root / "game-session") + b"\0--mod\0"
        require(args.read(len(prefix)) == prefix)
    return name, pid, tick, parent, born, sid


def marker(path):
    try:
        info = P["private"](path)
    except FileNotFoundError as error:
        raise ValueError("missing active marker") from error
    require(info.st_size == 0)
    if not 0 <= time.time_ns() - info.st_mtime_ns <= PEER_SECONDS * 10**9:
        raise ValueError("missing paired screen or network")
    return info.st_dev, info.st_ino, info.st_ctime_ns


def present(path):
    try:
        path.lstat()
    except FileNotFoundError:
        return False
    return True


class PeerPendingError(ValueError):
    """Drop the start lock before waiting for this authenticated owner."""


def other(root, proc=Path("/proc"), *, locked=False, expected=(None, None), probe=None):
    screen_path = root / ".game-session-screen"
    active = root / ".game-run-active"
    net = root / ".game-session-net"
    until, waited = probe if probe is not None else (time.monotonic() + PEER_SECONDS, None)
    first, owner = expected
    while True:
        pair = None
        if present(screen_path):
            pair = private_screen(screen_path, SCREEN + rb" ([1-9][0-9]{0,9})\n")[0]
        if present(net):
            if pair is None:  # Screen AND net may have appeared between reads.
                pair = private_screen(screen_path, SCREEN + rb" ([1-9][0-9]{0,9})\n")[0]
            if owner is None:
                return pair
            require(marker(active) == first and peer_owner(root, proc) == owner)
            result = attribute(root, proc, pair)
            require(result[2] == owner[-1] and result[-2][0] == first and time.monotonic() < until)
            if waited is not None:
                waited.append(pair)
            return pair
        if owner is None and pair is None and not present(active):
            return None
        identity_now = marker(active)
        live = peer_owner(root, proc)
        if owner is None:
            first, owner = identity_now, live
        require(first == identity_now and live == owner)
        if locked:
            raise PeerPendingError(first, owner)
        if time.monotonic() >= until:
            raise ValueError("missing paired screen or network")
        time.sleep(0.25)


def screen(root, name, pid):
    record, since = bound(root, name)
    path = Path.home() / "setup/gw-second.env"
    (x, wayland), info = private_screen(path, SCREEN + rb"\n")
    require(since <= info.st_mtime_ns <= time.time_ns())
    until = time.monotonic() + PEER_SECONDS
    waited = []
    pair = other(root, probe=(until, waited))
    require(not pair or (x != pair[0] and wayland != pair[1]))
    key = record.folder / "operator.screen"
    version = f"{info.st_dev}:{info.st_ino}:{info.st_ctime_ns} ".encode() + x + b" " + wayland
    try:
        receipt(key, version)
    except FileExistsError:
        P["private"](key)
        require(P["regular"](key, 256) == version)
    P["permit"](root, "2", name, pid)
    current = other(root, probe=(until, waited))
    require(path.lstat().st_ctime_ns == info.st_ctime_ns)
    require(not current or (x != current[0] and wayland != current[1]))
    if waited:
        require(current == waited[0] and (not pair or current == pair))
        # The peer may have arrived during the second probe. A STOP during
        # that wait is a real refusal, not an invitation to inspect and retry.
        P["permit"](root, "2", name, pid)
        raise PeerSettledError
    require(current == pair)
    print(x.decode("ascii"), wayland.decode("ascii"))


def process(pid, proc):
    folder = proc / str(pid)
    require(pid > 1 and folder.stat().st_uid == os.getuid())
    row = (folder / "stat").read_bytes()
    head, sep, rest = row.rpartition(b") ")
    fields = rest.split()
    require(sep and len(fields) > START_TICK and fields[0] not in (b"Z", b"X"))
    return head, int(fields[1]), int(fields[3]), int(fields[START_TICK])


def paired(root, proc=Path("/proc"), *, locked=False):
    """Attribute only the live ancestor of Copy 1's pinned isolated network anchor."""
    pair = other(root, proc, locked=locked)
    return None if pair is None else attribute(root, proc, pair)


def attribute(root, proc, pair):
    net = root / ".game-session-net"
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


def sample(root, *, locked=False):
    pair = paired(root, locked=locked)
    launchers = members(r"gw-secon[d]|steam-link\.p[y]")
    scopes = members(r"gamescop[e] ")
    return pair, launchers, scopes


def stable_inventory(root):
    # Surface a partial peer to the caller, even between the two samples.
    before = sample(root, locked=True)
    try:
        after = sample(root, locked=True)
    except PeerPendingError:
        require(before == (None, (), ()))
        raise
    require(before == after)
    return before


def inventory(root, *, locked=False, expected=None):
    until = time.monotonic() + PEER_SECONDS
    try:
        pair, launchers, scopes = stable_inventory(root)
    except PeerPendingError as pending:
        if locked:
            raise
        # No lock held. Only this same, authenticated boot can replace empty.
        expected = pending.args
        other(root, expected=expected, probe=(until, None))
        pair, launchers, scopes = stable_inventory(root)
        other(root, locked=True, expected=expected)
        require(time.monotonic() < until)
    if expected:
        require(pair and pair[-2][0] == expected[0] and pair[2] == expected[1][-1])
    raw = len(set(launchers) | set(scopes))
    owner = None
    if pair:
        require(scopes.count(pair[0]) == 1 and pair[0] not in launchers)
        owner = pair[0]
    if locked:
        require(raw == int(owner is not None))
        return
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
    return FILES["service_state"](result.returncode, result.stdout.strip())


def status():
    result = subprocess.run(
        [CONTROL, "status"], check=True, capture_output=True, text=True, timeout=FILES["STATUS_SECONDS"]
    )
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


def locked_idle(root, name, fd=9):
    # The parent shell retains this same open file description through submission.
    require(os.path.samestat(os.fstat(fd), (root / "tester2").lstat()))
    signal.alarm(FILES["LOCK_SECONDS"])
    fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    record = P["Record"](root, "2", name)
    expected = None
    for _ in range(2):
        record.check()
        require(game_state() == "closed" and not present(record.folder / "operator.started"))
        try:
            if expected:
                other(root, locked=True, expected=expected)
            inventory(root, locked=True, expected=expected)
        except PeerPendingError as pending:
            require(not expected)
            expected = pending.args
            fcntl.flock(fd, fcntl.LOCK_UN)
            signal.alarm(0)
            other(root, expected=expected)
            signal.alarm(FILES["LOCK_SECONDS"])
            fcntl.flock(fd, fcntl.LOCK_EX)
        else:
            require(game_state() == "closed")
            record.check()
            signal.alarm(0)
            return
    raise ValueError("unstable launch")


def main(root, args):
    os.umask(0o077)
    if args == ["inventory"]:
        inventory(root)
        return
    mode, name, *extra = args
    require(re.fullmatch(P["RUN"], name))
    if mode == "idle" and extra == ["locked"]:
        locked_idle(root, name)
        return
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
    except PeerSettledError:
        print("Peer ready; action withheld, inspect before continuing", file=sys.stderr)
        sys.exit(76)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        known = {"operator STOP": "STOP", "missing paired screen or network": "missing-peer-markers"}
        reason = known.get(str(error), type(error).__name__)
        print(f"stop reason=operator need=active got={reason}", flush=True)
        sys.exit(75)
