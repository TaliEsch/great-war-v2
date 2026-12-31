"""Advisory messages for a busy tester. Never issue input, alter progress or authorize play."""

import fcntl
import os
import re
import stat
import sys
from pathlib import Path

LIMIT = 16 * 1024
MAX_LINES = 64
FLAGS = os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC


def private(fd, mode):
    st = os.fstat(fd)
    if st.st_uid != os.getuid() or st.st_mode != mode:
        raise ValueError
    return st


def messages(fd):
    st = private(fd, stat.S_IFREG | 0o600)
    if st.st_nlink != 1 or st.st_size > LIMIT:
        raise ValueError
    raw = os.read(fd, LIMIT + 1)
    if len(raw) != st.st_size or raw.count(b"\n") > MAX_LINES:
        raise ValueError
    # Never acknowledge a partial append or relay terminal control sequences.
    lines = raw.split(b"\n")[:-1]
    return [text for line in lines if (text := line.decode()).isprintable() and text.strip()]


def deliver(directory, run):
    private(directory, stat.S_IFDIR | 0o700)
    try:
        fd = os.open("NOTES.txt", os.O_RDONLY | FLAGS, dir_fd=directory)
    except FileNotFoundError:
        return
    with os.fdopen(fd, "rb"):
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        for index, text in enumerate(messages(fd), 1):
            receipt = f".note-{index}"
            try:
                seen = os.open(receipt, os.O_WRONLY | os.O_CREAT | os.O_EXCL | FLAGS, 0o600, dir_fd=directory)
            except FileExistsError:
                continue
            os.close(seen)
            print(f"NOTE {run}: {text}", file=sys.stderr, flush=True)


def notify(host, seat, run):
    if seat not in ("play-evidence", "tester2") or not re.fullmatch(r"P[1-9][0-9]{0,8}[a-z]?", run):
        return
    try:
        root = os.open(host / seat, os.O_RDONLY | os.O_DIRECTORY | FLAGS)
        try:
            private(root, stat.S_IFDIR | 0o700)
            directory = os.open(run, os.O_RDONLY | os.O_DIRECTORY | FLAGS, dir_fd=root)
            try:
                deliver(directory, run)
            finally:
                os.close(directory)
        finally:
            os.close(root)
    except (OSError, ValueError):
        print(f"{run}: check board directly; notes unavailable", file=sys.stderr)


if __name__ == "__main__":
    notify(Path(__file__).parent.resolve(), "tester2", sys.argv[1])
