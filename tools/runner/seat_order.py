"""Serialize new direct orders with CPU admission, operator replacement and board writers."""

import runpy
import time
from contextlib import ExitStack, contextmanager
from pathlib import Path

HERE = Path(__file__).resolve().parent
B = runpy.run_path(str(HERE / "release_board.py"))
T = runpy.run_path(str(HERE / "seat_ticket.py"))
Q, origin = T["Q"], T["ORIGIN"]
require, digest = T["require"], T["digest"]
REFRESH = "09f950f178b5717d177122e7997aee281123d440873fda81ce38b30742e0aecd"
LIMIT = 3


def generation(home, job, posts):
    path = home / "setup/tester-refresh.py"
    require(digest(Q["FILES"]["regular"](path, 65536)) == REFRESH)
    refresh = runpy.run_path(str(path))
    require(digest(Q["FILES"]["regular"](path, 65536)) == REFRESH)
    seat = int(job.seat)
    gen = refresh["generation"](seat)
    since = time.time() - time.monotonic() + gen[1] / 1_000_000
    done, pending = refresh["completed"](job.root, seat, since, posts.raw.decode())
    require(pending is None and len(done) < LIMIT)
    main, group = origin["service"](job.seat)
    require(main == int(gen[0]) and refresh["generation"](seat) == gen)
    return origin["ancestry"](Path("/proc"), main, main, group)


def body(job, provenance, now):
    ready = Q["read"](job.path / "ready")
    return dict(
        ticket=job.ticket,
        ready=digest(ready),
        peer=digest(Q["read"](job.path / "peer")),
        provenance=list(provenance),
        issued=now,
    )


def header(job, raw):
    issued = T["load"](job.path / "issued")
    require(issued.keys() == {"ticket", "ready", "peer", "provenance", "issued"})
    require(type(issued["issued"]) is float and isinstance(issued["provenance"], list))
    require(raw == Q["encode"](body(job, issued["provenance"], issued["issued"])))
    return B["line_for"](job.ticket, issued["issued"], digest(raw), job.arguments)


def command(job):
    return f"python3 -IB ~/Tali/AI/GreatWar/seat.py issue {job.seat} {job.run} {job.ticket['clearance']}"


def available(schedule):
    # gate.lock excludes new CPU entrants. Probe existing work without
    # publishing a global lease: even an abandoned GO must not block a peer exit.
    if Q["present"](schedule.quiet):
        return False
    try:
        with Q["locked"](schedule.folder / "cpu.lock"):
            return True
    except Q["BusyError"]:
        return False


def issue(home, job, check):
    """False is a queued window, never an approval. A failed publication still consumes the ID."""
    role = "prep" + job.seat
    authorization = origin["authenticate"](home, role, command(job))
    with job.schedule.gate(), job.refresh_lock():
        require(not Q["present"](job.schedule.folder / "hold"))
        posts = B["Posts"](job.root)
        require(not B["entries"](posts.active, job.run))
        job.check(time.time())
        job.fresh()
        slot = job.orders / ("active-" + job.seat)
        require(Q["read"](slot) == Q["encode"](job.ticket))
        operator = generation(home, job, posts)
        job.confirm(operator)
        before = check(job)
        if not available(job.schedule):
            return False
        require(authorization == origin["authenticate"](home, role, command(job)))
        job.check(time.time())
        job.confirm(generation(home, job, posts))
        peer = check(job)
        require(before == peer)
        # Systemd, session authentication and peer probes may stall. Never
        # hold up emergency board posts during those calls. A parallel board
        # update invalidates this snapshot, not the pilot's right to requeue.
        with Q["locked"](job.root / "DLL-HANDOFF.md.lock"):
            if posts.read() != posts.raw:
                return False
            posts.unchanged()
            job.check(time.time())
            job.fresh()
            Q["create"](job.path / "peer", peer)
            raw = Q["encode"](body(job, authorization, time.time()))
            Q["create"](job.path / "issued", raw)
            require(Q["read"](slot) == Q["encode"](job.ticket))
            posts.append(header(job, raw))
            return True


@contextmanager
def spend_gate(schedule):
    # Retry acquisition only, never a validation, receipt or launch. The
    # scheduler must reject new workers from publication through handback.
    for _ in range(40):
        with ExitStack() as locks:
            try:
                locks.enter_context(schedule.gate())
                require(not Q["present"](schedule.quiet))
                locks.enter_context(Q["locked"](schedule.folder / "cpu.lock"))
            except Q["BusyError"]:
                pass
            else:
                yield
                return
        time.sleep(0.05)
    raise Q["BusyError"]("dispatch contention")


def spend(job, args, check):
    with spend_gate(job.schedule):
        require(job.arguments == args)
        job.confirm(origin["operator"](job.seat))
        require(Q["read"](job.orders / ("active-" + job.seat)) == Q["encode"](job.ticket))
        require(check(job) == Q["read"](job.path / "peer"))
        require(not Q["present"](job.schedule.folder / "hold"))
        order = Q["read"](job.path / "issued")
        board = B["Posts"](job.root)
        expected = header(job, order)
        B["validate"](board.active, expected, job.run)
        issued = T["load"](job.path / "issued")["issued"]
        now = time.time()
        require(0 <= now - issued < B["P"]["BOARD_FRESHNESS"])
        record = B["P"]["Record"](job.root, job.seat, job.run)
        stamp, last = record.observations(Q["FILES"]["regular"](record.path, B["P"]["LIMIT"]), now)
        require(issued <= stamp <= last <= now)
        B["consume"](record.board, board.raw, stamp, expected)
        Q["create"](
            job.path / "spent", Q["encode"](dict(ids=record.ids, order=digest(order), launcher=origin["launcher"](job)))
        )
