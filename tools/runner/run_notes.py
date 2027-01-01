"""Advisory messages for a busy tester. Never issue input, alter progress or authorize play."""

import os
import re
import runpy
import stat
import sys
from pathlib import Path

LIMIT = 16 * 1024
MAX_LINES = 64
FLAGS = os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC


REGULAR = runpy.run_path(str(Path(__file__).resolve().with_name("guard_files.py")))["regular"]


def private(fd):
    st = os.fstat(fd)
    if st.st_uid != os.getuid() or st.st_mode != stat.S_IFDIR | 0o700:
        raise ValueError


def messages(raw):
    if raw.count(b"\n") > MAX_LINES:
        raise ValueError
    # Never acknowledge a partial append or relay terminal control sequences.
    lines = raw.split(b"\n")[:-1]
    return [text for line in lines if (text := line.decode()).isprintable() and text.strip()]


def deliver(directory, run):
    private(directory)
    try:
        raw = REGULAR("NOTES.txt", LIMIT, dir_fd=directory, mode=0o600, lock=True)
    except FileNotFoundError:
        return
    for index, text in enumerate(messages(raw), 1):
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
            private(root)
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
