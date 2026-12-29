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


def finished(job):
    # Only the pinned launcher's successful cleanup branch writes this proof. It is
    # not an admission or a release. A missing proof keeps the reservation blocked.
    _, proof = custody(job)
    if job.seat == "1":
        require(ORDER["origin"]["launcher"](job) == proof["spent"]["launcher"])
    Q["create"](job.path / "drain", Q["encode"](proof))


def witnessed(job, expected):
    tail = B["validate"](B["Posts"](job.root).active, expected, job.run)
    mark = f"DRAINED {job.run} CLOSED programs left 0"
    posts = [P["POST"].fullmatch(line) for line in tail.decode().splitlines()]
    matches = [post[0] for post in posts if post and post[2] == "Tester" + job.seat and post[4] == mark]
    (report,) = matches
    return report


def handback(job, index, idle):
    with job.schedule.gate():
        job.confirm(ORDER["origin"]["operator"](job.seat))
        WINDOW["previous"](job, index)
        lease = Q["lease"](job.seat, job.run, job.ticket["clearance"], index, "exit")
        require(T["load"](job.path / f"window-{index}")["lease"] == lease)
        require(Q["read"](job.schedule.quiet) == Q["encode"](lease))
        expected, proof = custody(job)
        require(T["load"](job.path / "drain") == proof)
        report = witnessed(job, expected)
        idle(job)
        owner = verify_owner(job)
        Q["create"](job.path / "closed", Q["encode"](dict(report=report, lease=lease)))
        owner.unlink()
        Q["FILES"]["sync"](job.orders)
        job.schedule.release(lease)
