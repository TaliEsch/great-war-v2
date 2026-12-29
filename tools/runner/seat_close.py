"""Return an exit reservation only after the runner and the assigned pilot both confirm drain."""

import runpy
from pathlib import Path

HERE = Path(__file__).resolve().parent
WINDOW = runpy.run_path(str(HERE / "seat_window.py"))
ORDER, Q, P = WINDOW["ORDER"], WINDOW["Q"], WINDOW["P"]
T, B, require = ORDER["T"], ORDER["B"], Q["require"]


def active(job, seat):
    return job.orders / ("active-" + seat)


def verify_owner(job):
    path = active(job, job.seat)
    require(Q["read"](path) == Q["encode"](job.ticket))
    return path


def custody(job):
    expected, spent = WINDOW["current"](job)
    record = WINDOW["phase"](job, spent)
    require(not Q["present"](job.path / "closed"))
    verify_owner(job)
    return expected, dict(ticket=job.ticket, spent=spent, evidence=Q["FILES"]["directory"](record.folder))


def closing(job):
    require(not Q["present"](job.path / "closed"))
    require(Q["present"](job.schedule.quiet))
    lease = T["load"](job.schedule.quiet)
    index = lease["index"]
    require(lease == Q["lease"](job.seat, job.run, job.ticket["clearance"], index, "exit"))
    WINDOW["previous"](job, index)
    require(T["load"](job.path / f"window-{index}")["lease"] == lease)
    return lease


def history(job, expected):
    board = P["Board"](job.root, job.seat, job.run)
    tail = B["validate"](B["Posts"](job.root).active, expected, job.run)
    for line in tail.decode().splitlines():
        post = P["POST"].fullmatch(line)
        if board.addressed(post) and board.stop.match(post[4]):
            raise ValueError("operator STOP")
    return tail


def receipt(job):
    expected, proof = custody(job)
    proof["lease"] = closing(job)
    record = WINDOW["phase"](job, proof["spent"])
    data = Q["FILES"]["regular"](record.path, P["LIMIT"])
    require(data.endswith(b"\n"))
    for line in data.decode().splitlines():
        P["observation"](line)
    tail = history(job, expected)
    prior = T["load"](job.path / "window-1")
    require(T["digest"](data[: prior["after"]]) == prior["phase"])
    require(T["digest"](tail[: prior["board"]]) == prior["posts"])
    return tail, proof


def finished(job):
    # Only a clean exit under a real exit reservation can produce a proof.
    # Lost custody or a crash leaves the gate closed for manual recovery.
    tail, proof = receipt(job)
    if job.seat == "1":
        require(ORDER["origin"]["launcher"](job) == proof["spent"]["launcher"])
    proof.update(after=len(tail), posts=T["digest"](tail))
    Q["create"](job.path / "drain", Q["encode"](proof))


def witnessed(job):
    tail, proof = receipt(job)
    drain = T["load"](job.path / "drain")
    boundary = drain.pop("after")
    require(T["digest"](tail[:boundary]) == drain.pop("posts") and proof == drain)
    mark = f"DRAINED {job.run} CLOSED programs left 0"
    posts = [P["POST"].fullmatch(line) for line in tail[boundary:].decode().splitlines()]
    (report,) = [post[0] for post in posts if post and post[2] == "Tester" + job.seat and post[4] == mark]
    return report


def handback(job, index, idle):
    with job.schedule.gate(), job.refresh_lock():
        job.confirm(ORDER["origin"]["operator"](job.seat))
        lease = closing(job)
        require(lease["index"] == index)
        idle(job)
        report = witnessed(job)
        owner = verify_owner(job)
        Q["create"](job.path / "closed", Q["encode"](dict(report=report, lease=lease)))
        job.schedule.release(lease)
        owner.unlink()
        Q["FILES"]["sync"](job.orders)
