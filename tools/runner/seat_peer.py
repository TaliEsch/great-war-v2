"""Positive peer attribution in either launch order. Read only the launcher name, never its arguments or environment."""

import os
import runpy
import subprocess
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
C = runpy.run_path(str(HERE / "seat_close.py"))
S = runpy.run_path(str(HERE / "second_watch.py"))
Q, P, T = C["Q"], C["P"], C["T"]
require = Q["require"]


def service(unit, name=None):
    result = subprocess.run(
        ["/usr/bin/systemctl", "--user", "show", "-p", "ActiveState,ControlGroup,MainPID,Description", unit],
        timeout=2,
        capture_output=True,
        text=True,
        check=True,
    )
    fields = result.stdout.splitlines()
    info = dict(item.split("=", 1) for item in fields)
    require(len(fields) == len(info) and info.keys() == {"ActiveState", "ControlGroup", "MainPID", "Description"})
    require(info["ActiveState"] == "active" and info["ControlGroup"].endswith("/" + unit))
    if name:
        require(info["Description"] == "Copy2-" + name)
    return int(info["MainPID"]), info["ControlGroup"]


def witness(job):
    if job.seat == "2":
        main, group = service("copy2-watch.service")
        require(main == os.getpid())
        T["ORIGIN"]["ancestry"](Path("/proc"), main, main, group)
        S["bound"](job.root, job.run)
        require(service("copy2-watch.service") == (main, group))
    C["finished"](job)


def scope_tick(proc, scope, start):
    folder = proc / str(scope)
    head, _, _, tick = S["process"](scope, proc)
    require(head in (f"{scope} (gamescope".encode(), f"{scope} (gamescope-wl".encode()) and tick >= start)
    require(os.readlink(folder / "exe") == "/usr/games/gamescope")
    # gw-second invokes the bare program name; the first seat uses the absolute path.
    with (folder / "cmdline").open("rb", buffering=0) as command:
        require(command.read(10) == b"gamescope\0")
    return tick


def second(root, run, launchers, scopes, proc=Path("/proc")):
    (scope,) = scopes
    require(launchers and scope not in launchers)
    main, group = service("copy2-game.service", run)
    watcher, watch_group = service("copy2-watch.service")
    walk = T["ORIGIN"]["ancestry"]
    watch = walk(proc, watcher, watcher, watch_group)
    leader = walk(proc, main, main, group)
    for pid in (*launchers, scope):
        require(walk(proc, pid, main, group) == leader)
    tick = scope_tick(proc, scope, leader[1])
    P["permit"](root, "2", run, watcher)
    record, since = S["bound"](root, run)
    # A second game can start before the first screenshot. Use the same
    # private display and freshness check as the watcher, without writing.
    path = Path.home() / "setup/gw-second.env"
    (x, wayland), info = S["private_screen"](path, S["SCREEN"] + rb"\n")
    require(since <= info.st_mtime_ns <= time.time_ns())
    screen = f"{info.st_dev}:{info.st_ino}:{info.st_ctime_ns} ".encode() + x + b" " + wayland
    key = record.folder / "operator.screen"
    if Q["present"](key):
        require(Q["read"](key) == screen)
    return dict(scope=scope, tick=tick, main=leader, watch=watch, screen=T["digest"](screen))


def sample(root, run, seat):
    pair, launchers, scopes = S["sample"](root)
    if seat == "2":
        require(pair is None and S["game_state"]() == "open")
        require(not Q["present"](P["endpoint"](root, "1")))
        return second(root, run, launchers, scopes)
    require(not launchers and S["game_state"]() == "closed")
    require(not Q["present"](P["endpoint"](root, "2")))
    if seat == "1":
        require(pair and scopes == (pair[0],))
        P["permit"](root, "1", run)
        return dict(
            scope=pair[0], tick=pair[1], anchor=pair[3:6], screen=[v.decode() for v in pair[-1]], markers=pair[6]
        )
    require(not seat and pair is None and not scopes and not Q["present"](P["endpoint"](root, "1")))
    return {}


def ticket(root, folder, seat):
    entry = folder / "orders" / ("active-" + seat)
    if not Q["present"](entry):
        return None
    raw = T["load"](entry)
    job = T["Ticket"](root, folder, seat, raw["run"], raw["clearance"])
    require(raw == job.ticket)
    if not Q["present"](job.path / "issued"):
        # A standby holds the pilot, not a live game. Never mistake a
        # partial publication, torn receipt or stale process for an idle seat.
        job.fresh()
        require(not Q["present"](job.path / "peer"))
        require(T["load"](job.path / "ready")["ticket"] == job.ticket)
        return None
    return job


def snapshot(root, folder, identity, allowed, *, closing=False):
    seat, run = identity
    peer = "1" if seat == "2" else "2"
    other = ticket(root, folder, peer)
    if not other:
        peer = ""
    else:
        require(other.run == allowed and other.data["pair"] == run)
        C["verify_owner"](other)
        require(not Q["present"](other.path / "drain"))
        if closing and not Q["present"](other.path / "spent"):
            # Only a handback under the exit lock can see an unspent peer as
            # idle. Authenticate its reciprocal receipt; leave its slot intact.
            C["ORDER"]["header"](other, Q["read"](other.path / "issued"))
            previous = T["load"](other.path / "peer")
            require(previous["run"] == run and previous["peer"] == seat)
            require(not Q["present"](other.path / "closed"))
            peer, allowed, other = "", "", None
        else:
            C["WINDOW"]["live"](other)
    first = sample(root, allowed, peer)
    require(first == sample(root, allowed, peer))
    return dict(peer=peer, run=allowed if other else "", identity=first)


def inspect_peer(job, *, closing=False):
    return Q["encode"](snapshot(job.root, job.schedule.folder, (job.seat, job.run), job.data["pair"], closing=closing))


def returned(job):
    before = T["load"](job.path / "peer")
    after = inspect_peer(job, closing=True)
    if before["peer"] and after != Q["encode"](before):
        closed = T["load"](job.orders / before["run"] / "closed")
        require(closed["lease"]["run"] == before["run"] and closed["lease"]["seat"] == before["peer"])
        require(after == Q["encode"](dict(peer="", run="", identity={})))
