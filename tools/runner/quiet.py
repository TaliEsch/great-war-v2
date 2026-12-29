"""Local window arbitration. A lost owner leaves a visible, blocking reservation."""

import fcntl
import json
import os
import re
import runpy
import stat
from contextlib import contextmanager
from pathlib import Path

FILES = runpy.run_path(str(Path(__file__).resolve().with_name("guard_files.py")))
require = FILES["require"]
FOLDER, PRIVATE, LAST = 0o700, 0o600, 999


def present(path):
    try:
        path.lstat()
    except FileNotFoundError:
        return False
    return True


def check_dir(path):
    require(path.is_absolute() and path.resolve(strict=True) == path)
    require(FILES["directory"](path) and stat.S_IMODE(path.lstat().st_mode) == FOLDER)


def private(path):
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) and stat.S_IMODE(info.st_mode) == PRIVATE)
    require(info.st_uid == os.getuid() and info.st_nlink == 1)
    return info


def read(path):
    private(path)
    return FILES["regular"](path, 65536)


def encode(data):
    return (json.dumps(data, sort_keys=True, separators=(",", ":"), allow_nan=False) + "\n").encode("ascii")


def create(path, raw):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "wb") as file:
        file.write(raw)
        file.flush()
        os.fsync(fd)
        require(os.path.samestat(os.fstat(fd), private(path)))
    FILES["sync"](path.parent)


class BusyError(BlockingIOError):
    """Transition lock not acquired. Nothing inside that transaction ran."""


@contextmanager
def locked(path):
    info = private(path)
    fd = os.open(path, os.O_RDWR | os.O_NOFOLLOW | os.O_NONBLOCK)
    try:
        require(os.path.samestat(info, os.fstat(fd)))
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise BusyError(path.name) from exc
        require(os.path.samestat(info, private(path)))
        yield
        require(os.path.samestat(info, private(path)))
    finally:
        os.close(fd)


def lease(seat, run, clearance, index, kind):
    require(seat in ("1", "2") and re.fullmatch(r"P[1-9][0-9]*[a-z]?", run))
    require(re.fullmatch("[0-9a-f]{64}", clearance))
    require(type(index) is int and 0 <= index <= LAST)
    require(kind in ("start", "load", "exit") and (kind == "start") == (index == 0))
    return dict(seat=seat, run=run, clearance=clearance, index=index, kind=kind)


class Schedule:
    """All transitions under gate.lock. CPU readers yield to any quiet.json entry."""

    def __init__(self, folder):
        self.folder = folder
        self.quiet = folder / "quiet.json"

    @contextmanager
    def gate(self):
        check_dir(self.folder)
        with locked(self.folder / "gate.lock"):
            yield

    def reserve(self, ticket):
        # Publish before checking cpu.lock so a stream of jobs cannot starve a load.
        payload = encode(lease(**ticket))
        if not present(self.quiet):
            create(self.quiet, payload)
        if read(self.quiet) != payload:
            return False
        try:
            with locked(self.folder / "cpu.lock"):
                return read(self.quiet) == payload
        except BusyError:
            return False

    def release(self, ticket):
        # Caller proves a fresh SETTLED or verified closure; elapsed time never suffices.
        require(read(self.quiet) == encode(lease(**ticket)))
        self.quiet.unlink()
        FILES["sync"](self.folder)
