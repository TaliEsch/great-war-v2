"""Stricter than the crossing screen: separate launches and whole paths."""

import sys

from tools.twwf.sim import best, group, overlap, ratio, write

from .control import directory, scenario, sums
from .models import Grid, Mesh, compile_grid
from .terrain import CASES, GOALS, SEATS, VARIANTS, WITHHELD, require

SIDES = tuple(SEATS)


def audit(model, case):
    trial = scenario(case)
    ids = trial.starts()
    rows = {}
    for g in GOALS:
        routes = model.solve(g, 2200, ids)
        require(set(routes) == set(ids), "entry")
        owner = next(s for s in SIDES if g in SEATS[s])
        other = SIDES[1 - SIDES.index(owner)]
        # opening attacks, then trades after own loss, or restoration; also
        # test follow-through after taking the OTHER enemy objective.
        tests = [("open", other, None)]
        if not case.get("fixed"):
            tests += [("lost-" + q, other, q) for q in SEATS[other]]
            tests += [("restore", owner, g), ("advance", other, SEATS[owner].replace(g, ""))]
        alternatives = {}
        for label, seat, loss in tests:
            available = group(trial.starts(loss), seat)
            cost, k = best(routes, available)
            path = routes[k][1]
            if k not in alternatives:
                alternatives[k] = model.solve(g, 2200, ids, trial.closure(path, g, full=True))
            alt = alternatives[k]
            r = dict(start=k, cost=round(cost), path=path, bypass=None)
            if set(available) & alt.keys():
                b, j = best(alt, available)
                q = alt[j][1]
                require(j != k and not overlap(path, q), "shared")
                r["bypass"] = dict(start=j, cost=round(b), multiple=ratio(b, cost, 5), path=q)
            rows.setdefault(label, {})[g] = r
    return rows


def run(out):
    search = compile_grid(out)
    for name in VARIANTS:
        cases = dict(CASES, withheld=WITHHELD) if name == "saddles" else CASES
        for label, case in cases.items():
            results = {"mesh": audit(Mesh(name, case), case)}
            for step in (40, 80):
                results[str(step)] = audit(Grid(name, case, step, search), case)
            write(out / (name + "-" + label + ".json"), results)
    sums(out)


if __name__ == "__main__":
    run(directory(sys.argv[1]))
