"""Advance a single load or exit; never resume CPU work on elapsed time or lost custody."""

import runpy
import time
from pathlib import Path

ORDER = runpy.run_path(str(Path(__file__).resolve().with_name("seat_order.py")))
Q, B, T = ORDER["Q"], ORDER["B"], ORDER["T"]
P = B["P"]
require = ORDER["require"]


def current(job):
    order = Q["read"](job.path / "issued")
    expected = ORDER["header"](job, order)
    spent = T["load"](job.path / "spent")
    require(spent["order"] == ORDER["digest"](order))
    return expected, spent


def phase(job, spent):
    result = P["Record"](job.root, job.seat, job.run)
    require(list(result.ids) == spent["ids"])
    return result


def live(job):
    expected, spent = current(job)
    record = phase(job, spent)
    P["permit"](job.root, job.seat, job.run)
    active = B["Posts"](job.root)
    data = Q["FILES"]["regular"](record.path, P["LIMIT"])
    now = time.time()
    # The running supervisor checks every interval. A later window must not
    # impose the boot timeout on a game that has already been played for hours.
    lines = data.decode().splitlines()
    first, action = P["observation"](lines[0])
    require(action and action.startswith("LOAD_START " + job.run + " "))
    record.previous = data[: data.index(b"\n") + 1]
    record.start = record.last = first
    start, last = record.observations(data, now)
    P["level"](now - last)
    B["consume"](record.board, active.raw, start, expected)
    require(record.identity() == record.ids)
    return record.board.history, data


def previous(job, index):
    require(type(index) is int and 0 <= index <= Q["LAST"])
    if index:
        require(Q["present"](job.path / f"settled-{index - 1}"))
    require(not Q["present"](job.path / f"settled-{index}") and not Q["present"](job.path / "closed"))


def reserve(job, index, kind):
    require(index > 0)
    with job.schedule.gate():
        job.confirm(ORDER["origin"]["operator"](job.seat))
        previous(job, index)
        ticket = Q["lease"](job.seat, job.run, job.ticket["clearance"], index, kind)
        if Q["present"](job.path / f"window-{index}"):
            raise ValueError("window granted already")
        live(job)
        if not job.schedule.reserve(ticket):
            return False
        history, data = live(job)
        raw = dict(
            lease=ticket,
            after=len(data),
            board=len(history),
            phase=ORDER["digest"](data),
            posts=ORDER["digest"](history),
        )
        Q["create"](job.path / f"window-{index}", Q["encode"](raw))
        return True


def proof(job, index, ticket):
    history, data = live(job)
    if index:
        prior = T["load"](job.path / f"window-{index}")
        require(ticket == prior["lease"])
        position = prior["after"]
        require(ORDER["digest"](data[:position]) == prior["phase"])
        require(ORDER["digest"](history[: prior["board"]]) == prior["posts"])
        history = history[prior["board"] :]
        data = data[position:]
    mark = f"SETTLED {job.run} {index} "
    require(data and data.endswith(b"\n"))
    stamp, text = P["observation"](data.decode().splitlines()[-1])
    require(text and text.startswith(mark) and text[len(mark) :].strip())
    matches = []
    for line in history.decode().splitlines():
        post = P["POST"].fullmatch(line)
        if post and post[2] == "Tester" + job.seat and post[4] == text:
            matches.append(line)
    (entry,) = matches
    return dict(ticket=ticket, stamp=stamp, observed=entry)


def settled(job, index):
    with job.schedule.gate():
        job.confirm(ORDER["origin"]["operator"](job.seat))
        previous(job, index)
        ticket = Q["lease"](job.seat, job.run, job.ticket["clearance"], index, "load" if index else "start")
        require(Q["read"](job.schedule.quiet) == Q["encode"](ticket))
        evidence = proof(job, index, ticket)
        Q["create"](job.path / f"settled-{index}", Q["encode"](evidence))
        job.schedule.release(ticket)
