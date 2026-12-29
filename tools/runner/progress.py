"""Read a single operator's evidence directly. No relay, game state or synthetic progress."""

import fcntl
import os
import re
import runpy
import select
import socket
import stat
import struct
import sys
import time
from datetime import datetime
from pathlib import Path

FILES = runpy.run_path(str(Path(__file__).resolve().with_name("guard_files.py")))
require = FILES["require"]
regular = FILES["regular"]
PRIVATE = 0o600
FOLDER = 0o700
LIMIT = 1 << 20
REMIND, INVESTIGATE, EXPIRE = 45, 120, 225
RUN = r"P[1-9][0-9]*[a-z]?"
EDGE = b"\n## Answers from Gemini"
POST = re.compile(r"^- (\d{4}-\d\d-\d\d \d\d:\d\d) UTC (.+?) → ([^:]+): (.*)$")
ROW = re.compile(r"(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d(?:\.\d{3})?Z) (\S.*)")


def level(age):
    if age >= EXPIRE:
        raise ValueError("operator progress expired")
    require(age >= 0)
    if age >= INVESTIGATE:
        return "investigate inactivity"
    return "progress reminder" if age >= REMIND else ""


def observation(line):
    if re.search(r"\b(?:stop|crash|crashed)\b", line, re.I):
        raise ValueError("operator STOP")
    match = ROW.fullmatch(line)
    require(match)
    stamp, text = match.groups()
    if re.match(r"(?:progress reminder|investigat(?:e|ing|ion)|timer|heartbeat|reminder|tick)\b", text, re.I):
        return datetime.fromisoformat(stamp).timestamp(), None
    return datetime.fromisoformat(stamp).timestamp(), text


def private(path):
    info = path.lstat()
    require(stat.S_IMODE(info.st_mode) == PRIVATE and stat.S_ISREG(info.st_mode))
    require(info.st_uid == os.getuid() and info.st_nlink == 1)
    return info


class Board:
    """Bind the exact GO and retain every later post, including orders before boot."""

    def __init__(self, root, seat, run):
        self.path = root / "DLL-HANDOFF.md"
        self.who = "Tester" + seat
        self.go = f"[NOW] GO {run} {self.who}"
        self.stop = re.compile(rf"(?:\[NOW\] )?(?:STOP {run}|{run} (?:STOP|end now))\b", re.I)
        self.history = b""
        self.version = None

    def read(self, start):
        info = self.path.lstat()
        version = info.st_dev, info.st_ino, info.st_ctime_ns, info.st_size
        if version == self.version:
            return
        raw = regular(self.path, 32 << 20)
        require(os.path.samestat(info, self.path.lstat()) and raw.count(EDGE) == 1)
        # Board posts are inserted immediately above EDGE, not at EOF.
        active = raw.partition(EDGE)[0]
        token = b": " + self.go.encode()
        require(active.count(token) == 1)
        tail = active[active.rindex(b"\n", 0, active.index(token)) + 1 :]
        require(tail.startswith(self.history))
        first, *later = tail.decode().splitlines()
        match = POST.fullmatch(first)
        require(match and match[2] == "lead" and self.who in match[3].split("/"))
        require(match[4].split()[:4] == self.go.split())
        # GO has minute precision. Disallow a prior booking as a launch token.
        require(0 <= start - datetime.fromisoformat(match[1] + "Z").timestamp() < EXPIRE)
        for line in later:
            post = POST.fullmatch(line)
            require(post)
            if self.who in post[3].split("/") and self.stop.match(post[4]):
                raise ValueError("operator STOP")
        self.version, self.history = version, tail


class Record:
    """One private phase inode, append only. A new line cannot conceal a previous timeout."""

    def __init__(self, root, seat, name):
        require(seat in ("1", "2") and re.fullmatch(RUN, name))
        self.name = name
        self.folder = root / ("play-evidence" if seat == "1" else "tester2") / name
        self.path = self.folder / "phase.log"
        self.board = Board(root, seat, name)
        self.ids = self.identity()
        self.previous = b""
        self.start = self.last = None
        self.warning = ""

    def identity(self):
        paths = self.folder.parent, self.folder
        dirs = tuple(FILES["directory"](d) for d in paths)
        require(all(dirs) and all(stat.S_IMODE(d.lstat().st_mode) == FOLDER for d in paths))
        info = private(self.path)
        return (*dirs, info.st_dev, info.st_ino)

    def check(self):
        require(self.identity() == self.ids)
        data = regular(self.path, LIMIT)
        require(data.startswith(self.previous) and data.endswith(b"\n"))
        for line in data[len(self.previous) :].decode().splitlines():
            stamp, text = observation(line)
            if text is None:
                require(self.last is not None)
                continue
            if self.last is None:
                require(text.startswith(f"LOAD_START {self.name} "))
                self.start = stamp
            else:
                level(stamp - self.last)
            self.last = stamp
        require(self.start is not None)
        if not self.previous:
            level(time.time() - self.start)
        self.board.read(self.start)
        require(self.identity() == self.ids and self.path.lstat().st_size == len(data))
        notice = level(time.time() - self.last)
        if notice and notice != self.warning:
            print(f"{self.name}: {notice}", flush=True)
        self.warning, self.previous = notice, data

    def stop(self):
        require(self.ids == self.identity())
        fd = os.open(self.path, os.O_RDWR | os.O_APPEND | os.O_NONBLOCK | os.O_NOFOLLOW)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            require(self.ids == self.identity() and os.path.samestat(os.fstat(fd), private(self.path)))
            data = os.read(fd, LIMIT + 1)
            if b"STOP" not in data.splitlines():
                row = b"STOP\n" if data.endswith(b"\n") else b"\nSTOP\n"
                require(os.write(fd, row) == len(row))
            os.fsync(fd)
        finally:
            os.close(fd)


def endpoint(root, seat):
    require(seat in ("1", "2"))
    return root / ("play-evidence" if seat == "1" else "tester2") / ".operator.sock"


def permit(root, seat, expected=None, watcher=None):
    """A fresh reply for every operation, never a cached all-clear or a PID file."""
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(1)
        client.connect(str(endpoint(root, seat)))
        pid, uid, _gid = struct.unpack("3i", client.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))
        require(uid == os.getuid() and (watcher is None or pid == watcher))
        client.sendall(b"?")
        raw = client.recv(128).decode("ascii")
        require(re.fullmatch(RUN + "\n", raw))
        require(expected is None or raw == expected + "\n")
        return raw.strip()


def monitor(record, listener, alive):
    while alive():
        record.check()
        if select.select([listener], [], [], 0.25)[0]:
            with listener.accept()[0] as peer:
                peer.settimeout(0.25)
                require(peer.recv(1) == b"?" and alive())
                record.check()
                peer.sendall((record.name + "\n").encode("ascii"))


def supervise(root, seat, name, alive):
    record = Record(root, seat, name)
    path = endpoint(root, seat)
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(str(path))
        info = path.lstat()
        try:
            listener.listen()
            monitor(record, listener, alive)
        except BaseException:
            record.stop()
            raise
        finally:
            if os.path.samestat(info, path.lstat()):
                path.unlink()


def main(root, args):
    os.umask(0o077)
    try:
        mode, seat, name, *extra = args
        if mode == "watch":
            parent = os.getppid()
            require(parent > 1 and not extra)
            supervise(root, seat, name, lambda: os.getppid() == parent)
        else:
            require(mode == "check")
            (watcher,) = extra
            permit(root, seat, name, int(watcher))
    except (OSError, ValueError, OverflowError) as error:
        if str(error) in ("operator STOP", "operator progress expired"):
            print(error, flush=True)
        sys.exit("stop reason=operator need=active got=stop-expiry-or-lost-evidence")


if __name__ == "__main__":
    main(Path(__file__).resolve().parent, sys.argv[1:])
