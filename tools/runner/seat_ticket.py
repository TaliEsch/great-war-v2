"""A final clearance binds the same job, tester, evidence directory, arguments and pin throughout."""

import json
import re
import runpy
from pathlib import Path

ORIGIN = runpy.run_path(str(Path(__file__).resolve().with_name("seat_origin.py")))
Q = ORIGIN["Q"]
require = Q["require"]
digest = Q["FILES"]["digest"]
LIFETIME = 300
MAX_MINUTES = 120


def load(path):
    raw = Q["read"](path)
    data = json.loads(raw)
    require(Q["encode"](data) == raw and isinstance(data, dict))
    return data


def argument_list(seat, run, minutes, extra):
    require(type(minutes) is int and 0 <= minutes <= MAX_MINUTES)
    require(isinstance(extra, list) and all(isinstance(field, str) for field in extra))
    if seat == "2":
        require(not extra)
        return [str(minutes)]
    path, pin, mode, name = extra
    require(seat == "1" and re.fullmatch(r"/[a-zA-Z0-9_./-]+\.zip", path))
    require(str(Path(path)) == path and ".." not in Path(path).parts)
    require(re.fullmatch(r"[a-f0-9]{64}", pin))
    if mode:
        require(mode in ("--carryover-load", "--carryover-capture", "--capture-fixture", "--save-fixture"))
        require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9-]{0,47}", name))
        if mode == "--carryover-capture":
            require(re.fullmatch(run.rstrip("abcdefghijklmnopqrstuvwxyz") + r"-[A-Z0-9][A-Z0-9-]{0,31}", name))
    else:
        require(not name)
    return [str(minutes), *extra]


class Ticket:
    def __init__(self, root, folder, seat, run, clearance):
        self.ticket = Q["lease"](seat, run, clearance, 0, "start")
        self.seat, self.run = seat, run
        self.schedule = Q["Schedule"](folder)
        self.orders = folder / "orders"
        self.path = self.orders / run
        self.root = root
        self.evidence = root / ("play-evidence" if seat == "1" else "tester2") / run
        Q["check_dir"](self.orders)
        Q["check_dir"](self.path)
        self.data = load(self.path / "clearance.json")
        require(digest(Q["encode"](self.data)) == clearance)
        require(self.data.keys() == {"seat", "run", "minutes", "extra", "pair", "proof", "approved"})
        require(self.data["seat"] == seat and self.data["run"] == run)
        require(re.fullmatch("[0-9a-f]{64}", self.data["proof"]))
        pair = self.data["pair"]
        require(not pair or (pair != run and re.fullmatch(r"P[1-9][0-9]*[a-z]?", pair)))
        require(isinstance(pair, str))
        self.arguments = argument_list(seat, run, self.data["minutes"], self.data["extra"])

    def check(self, now):
        stamp = self.data["approved"]
        require(type(stamp) is int and 0 <= now - stamp < LIFETIME)
        require(Q["read"](self.path / "clearance.json") == Q["encode"](self.data))
        require(digest(Q["read"](self.path / "proof")) == self.data["proof"])
        Q["check_dir"](self.evidence)
        other = self.root / ("play-evidence" if self.seat == "2" else "tester2") / self.run
        require(not Q["present"](other))

    def fresh(self):
        require(not any(Q["present"](self.path / key) for key in ("issued", "spent", "closed")))
        for name in ("runner.log", "operator.started", "phase.log", "operator.screen"):
            require(not Q["present"](self.evidence / name))

    def standby(self, operator):
        return dict(ticket=self.ticket, operator=list(operator), evidence=Q["FILES"]["directory"](self.evidence))

    def refresh_lock(self):
        return Q["locked"](self.schedule.folder.parent / f"tester{self.seat}.refresh.lock")

    def ready(self, operator):
        # Reserve the pilot before publishing readiness. A crash in between
        # blocks both replacement and authorization, even before the GO.
        self.fresh()
        Q["create"](self.orders / ("active-" + self.seat), Q["encode"](self.ticket))
        Q["create"](self.path / "ready", Q["encode"](self.standby(operator)))

    def confirm(self, operator):
        require(Q["read"](self.path / "ready") == Q["encode"](self.standby(operator)))
