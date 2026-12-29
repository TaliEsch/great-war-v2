"""Bind a live approval to the assigned agent's fresh tool invocation, never a board label."""

import os
import re
import runpy
import sqlite3
import subprocess
import time
from contextlib import closing
from pathlib import Path

Q = runpy.run_path(str(Path(__file__).resolve().with_name("quiet.py")))
require = Q["require"]
MAX_AGE_MS = 30000
START_TICKS = 19
MATCH = """
select p.message_id,p.ordinal,p.time_created from session_part p
join session_message m on m.session_id=p.session_id and m.id=p.message_id
where p.session_id=? and p.type='tool' and m.type='assistant'
and p.time_created between ? and ?
and json_extract(p.data,'$.name')='shell'
and json_extract(p.data,'$.state.status')='running'
and json_extract(p.data,'$.state.input.command')=?
"""


def origin(db, session, command, now):
    # No message text, transcripts, command output or unrelated sessions.
    with closing(sqlite3.connect(db.as_uri() + "?mode=ro", uri=True, timeout=0.25)) as conn:
        conn.execute("PRAGMA query_only=ON")
        rows = conn.execute(MATCH, (session, now - MAX_AGE_MS, now, command)).fetchall()
    ((message, ordinal, created),) = rows
    require(re.fullmatch("msg_[A-Za-z0-9]+", message) and type(ordinal) is int and ordinal >= 0)
    return f"{message}:{ordinal}", created


def agent(home, role):
    require(re.fullmatch(r"prep[12]", role))
    raw = Q["FILES"]["regular"](home / "setup" / f"twwf-{role}-session-id", 128)
    require(re.fullmatch(rb"ses_[A-Za-z0-9]+\n?", raw))
    return raw.strip().decode("ascii")


def authenticate(home, role, command):
    expected = agent(home, role)
    require(os.environ.get("OPENCODE_SESSION_ID") == expected)
    database = home / ".local/share/opencode/opencode.db"
    require(database.resolve(strict=True) == database)
    part, stamp = origin(database, expected, command, time.time_ns() // 1000000)
    require(expected == agent(home, role))
    return expected, part, stamp


def service(seat):
    require(seat in ("1", "2"))
    result = subprocess.run(
        [
            "/usr/bin/systemctl",
            "--user",
            "show",
            f"tester{seat}-live.service",
            "-p",
            "ActiveState,MainPID,ControlGroup",
        ],
        check=True,
        timeout=3,
        capture_output=True,
        text=True,
    )
    lines = result.stdout.splitlines()
    props = dict(line.split("=", 1) for line in lines)
    require(
        len(lines) == len(props)
        and props.keys() == {"ActiveState", "MainPID", "ControlGroup"}
        and props["ActiveState"] == "active"
    )
    group = props["ControlGroup"]
    require(group.startswith("/") and group.endswith(f"/tester{seat}-live.service"))
    return int(props["MainPID"]), group


def ancestry(proc, pid, main, group):
    require(main > 1)
    for _ in range(32):
        node = proc / str(pid)
        require(pid > 1 and node.stat().st_uid == os.getuid())
        require((node / "cgroup").read_text() == f"0::{group}\n")
        _, delim, row = (node / "stat").read_bytes().rpartition(b") ")
        fields = row.split()
        require(delim and len(fields) > START_TICKS and fields[0] not in (b"Z", b"X"))
        if pid == main:
            return main, int(fields[START_TICKS]), group
        pid = int(fields[1])
    raise ValueError("unbound operator")


def operator(seat):
    pid, proc = os.getpid(), Path("/proc")
    first = ancestry(proc, pid, *service(seat))
    require(first == ancestry(proc, pid, *service(seat)))
    return first


def launcher(job, proc=Path("/proc")):
    """The bash parent still has its original launcher open, not a pilot shell."""
    pid = os.getppid()
    expected = job.root / "game-session" if job.seat == "1" else Path.home() / "setup/copy2.sh"
    main, group = service(job.seat)
    node = proc / str(pid)
    first = ancestry(proc, pid, pid, group)
    require((node / "exe").readlink() == Path("/usr/bin/bash"))
    fd = node / "fd/255"
    require(fd.readlink() == expected and os.path.samestat(fd.stat(), expected.lstat()))
    if job.seat == "1":
        out = job.evidence / "runner.log"
        require((node / "fd/1").readlink() == out and os.path.samestat((node / "fd/1").stat(), out.lstat()))
    ancestry(proc, pid, main, group)
    require(first == ancestry(proc, pid, pid, group) and service(job.seat) == (main, group))
    return list(first)
