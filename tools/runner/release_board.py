"""Atomic direct orders. Board headers alone cannot grant an admission."""

import os
import re
import runpy
import stat
import time
from datetime import UTC, datetime
from pathlib import Path

HERE = Path(__file__).resolve().parent
Q = runpy.run_path(str(HERE / "quiet.py"))
P = runpy.run_path(str(HERE / "progress.py"))
require = Q["require"]
LIMIT = 32 << 20


def entries(active, run):
    require(re.fullmatch(P["RUN"], run))
    # Every issuer, old and new, including an otherwise malformed or misaddressed GO.
    pattern = rb"(?m)^- [^\n]*?:[ \t]*(?:\[NOW\][ \t]+)?GO[ \t]+" + run.encode() + rb"\b[^\n]*$"
    return list(re.finditer(pattern, active, re.I))


def instruction(seat, arguments):
    # Arguments came through Ticket.argument_list. Never copy a private path to the board.
    minutes, *extra = arguments
    require(re.fullmatch(r"(?:[1-9][0-9]?|1[01][0-9]|120)", minutes))
    if seat == "2":
        require(not extra)
        return f"minutes={minutes}"
    _, _, mode, name = extra
    if mode:
        require(mode in ("--carryover-load", "--carryover-capture", "--capture-fixture", "--save-fixture"))
        require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9-]{0,47}", name))
        return f"minutes={minutes} {mode} {name}"
    require(not name)
    return f"minutes={minutes} no fixture"


def line_for(ticket, stamp, receipt, arguments):
    seat, run = ticket["seat"], ticket["run"]
    require(ticket == Q["lease"](seat, run, ticket["clearance"], 0, "start"))
    require(re.fullmatch("[a-f0-9]{64}", receipt))
    return (
        f"- {datetime.fromtimestamp(stamp, UTC):%Y-%m-%d %H:%M} UTC Prep{seat} → Tester{seat}/lead/Coordinator: "
        f"[NOW] GO {run} Tester{seat} ONCE receipt={receipt} clearance={ticket['clearance']} "
        f"{instruction(seat, arguments)}. Use only your approved seat, current GUIDE and guarded windows. "
        "Emergency STOP immediately."
    ).encode()


def validate(active, expected, run):
    (order,) = entries(active, run)
    require(order.group() == expected)
    return active[order.start() :]


class Posts:
    """Stable read snapshot. Only append under DLL-HANDOFF.md.lock."""

    def __init__(self, root):
        self.path = root / "DLL-HANDOFF.md"
        for _ in range(4):
            self.original = self.path.lstat()
            try:
                self.raw = self.read()
            except (OSError, ValueError):
                if self.same_revision():
                    raise
                continue
            if self.same_revision():
                self.active, _, self.archive = self.raw.partition(P["EDGE"])
                return
        raise ValueError("unstable board")

    def same_revision(self):
        now = self.path.lstat()
        return (
            os.path.samestat(now, self.original)
            and now.st_ctime_ns == self.original.st_ctime_ns
            and now.st_size == self.original.st_size
        )

    def read(self):
        raw = Q["FILES"]["regular"](self.path, LIMIT)
        require(raw.count(P["EDGE"]) == 1)
        return raw

    def unchanged(self):
        require(self.same_revision())

    def append(self, line):
        require(b"\n" not in line and b"\r" not in line and P["POST"].fullmatch(line.decode()))
        content = self.active.rstrip(b"\n") + b"\n" + line + b"\n" + P["EDGE"] + self.archive
        require(len(content) <= LIMIT)
        scratch = self.path.with_name(f".order-{os.getpid()}-{time.monotonic_ns()}")
        Q["create"](scratch, content)
        mode = stat.S_IMODE(self.original.st_mode)
        require(mode & ~0o664 == 0)
        scratch.chmod(mode)
        self.unchanged()
        os.replace(scratch, self.path)
        Q["FILES"]["sync"](self.path.parent)
        require(self.read() == content)


def consume(board, raw, start, expected):
    # Replacement for Board.consume in the reviewed successor only. The exact claim
    # remains necessary even if an operator omitted an old board post in a handover.
    require(raw.count(P["EDGE"]) == 1)
    run = board.go.split()[2]
    tail = validate(raw.partition(P["EDGE"])[0], expected, run)
    require(tail.startswith(board.history))
    post = P["POST"].fullmatch(expected.decode())
    require(board.addressed(post) and post[2] == "Prep" + board.who[-1])
    require(0 <= start - datetime.fromisoformat(post[1] + "Z").timestamp() < P["BOARD_FRESHNESS"])
    for line in tail.decode().splitlines()[1:]:
        post = P["POST"].fullmatch(line)
        if board.addressed(post) and board.stop.match(post[4]):
            raise ValueError("operator STOP")
    board.history = tail
