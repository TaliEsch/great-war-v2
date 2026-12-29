"""Private post-switch commands. A queued request is not a grant. No emergency path calls this CLI."""

import os
import re
import runpy
import shutil
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PEER = runpy.run_path(str(ROOT / "seat_peer.py"))
C, Q, T = PEER["C"], PEER["Q"], PEER["T"]
W, ORDER = C["WINDOW"], C["ORDER"]
require = Q["require"]
MILLIDEGREES, AVAILABLE_KIB, MIN_BYTES = 85000, 9 * 1024**2, 150 * 1024**3
CONTROL_NICE = 19


def control_priority():
    # The exclusive transition must never be nested inside a CPU job's shared lease.
    os.setpriority(os.PRIO_PROCESS, 0, CONTROL_NICE)
    require(os.getpriority(os.PRIO_PROCESS, 0) == CONTROL_NICE)


def capacity(root):
    sensor = runpy.run_path(str(root / "thermal.py"))["sensor"]()
    value = int(sensor.read_text())
    (memory,) = re.findall(r"^MemAvailable: +([0-9]+) kB$", Path("/proc/meminfo").read_text(), re.M)
    require(0 < value < MILLIDEGREES and int(memory) >= AVAILABLE_KIB)
    require(shutil.disk_usage(root).free >= MIN_BYTES)


def check(job):
    raw = PEER["inspect_peer"](job)
    capacity(job.root)
    return raw


def lookup(root, folder, seat, run):
    job = PEER["ticket"](root, folder, seat)
    require(job and job.run == run)
    return job


def check_claim(root, seat, run, ids):
    job = lookup(root, Path.home() / "setup/gw-schedule", seat, run)
    expected, spent = W["current"](job)
    require(spent["ids"] == list(ids) and not Q["present"](job.path / "closed"))
    return expected


def preflight(root, folder, run):
    # Read-only Copy 1 clearance. The new clearance has not been issued yet;
    # a live Copy 2 must already name this exact prospective Copy 1 partner.
    with Q["Schedule"](folder).gate():
        require(not Q["present"](folder / "quiet.json"))
        other = PEER["ticket"](root, folder, "2")
        state = PEER["snapshot"](root, folder, "1", run, other.run if other else "")
        print(Q["encode"](state).decode().strip())


def inactive(home, root, folder, request, key):
    command, seat, run = request
    if command == "preflight":
        require(seat == "1" and not key)
        preflight(root, folder, run)
        return True
    (clearance,) = key
    job = T["Ticket"](root, folder, seat, run, clearance)
    if command == "issue":
        control_priority()
        return ORDER["issue"](home, job, check)
    require(command == "ready")
    with job.schedule.gate(), job.refresh_lock():
        job.check(time.time())
        job.ready(ORDER["origin"]["operator"](seat))
    return True


def active(job, command, params):
    if command == "spend":
        ORDER["spend"](job, params, check)
    elif command == "drain":
        require(not params)
        PEER["witness"](job)
    else:
        (raw,) = params
        require(re.fullmatch("0|[1-9][0-9]{0,2}", raw))
        number = int(raw)
        if command in ("load", "exit"):
            return W["reserve"](job, number, command)
        if command == "settled":
            W["settled"](job, number)
        else:
            require(command == "handback")
            C["handback"](job, number, PEER["returned"])
    return True


def dispatch(home, root, argv):
    command, seat, run, *params = argv
    require(seat in ("1", "2") and re.fullmatch(C["P"]["RUN"], run))
    folder = home / "setup/gw-schedule"
    if command in ("ready", "issue", "preflight"):
        return inactive(home, root, folder, argv[:3], params)
    return active(lookup(root, folder, seat, run), command, params)


def main():
    os.umask(0o077)
    home = Path.home()
    require(home / "Tali/AI/GreatWar" == ROOT and sys.flags.isolated and sys.dont_write_bytecode)
    try:
        result = dispatch(home, ROOT, sys.argv[1:])
    except Q["BusyError"]:
        # Contention before an ordinary request is not an operator failure.
        # In particular, never turn a refused launch or failed drain into success.
        if sys.argv[1] not in ("issue", "load", "exit", "handback", "settled", "ready"):
            raise
        result = False
    print("CONFIRMED" if result else "WAIT: no permission, check progress and request again")


if __name__ == "__main__":
    main()
