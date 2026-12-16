"""Four artificial contests, one paid commitment each. python3 -B -m tools.sim.paired -h"""

import argparse
import json
import sys
import time
from collections import Counter
from dataclasses import dataclass
from itertools import combinations, product
from xml.etree.ElementTree import ParseError

from .battle import STEP, Group, tape
from .data import SEATS, integer, load, require, synthetic
from .experiment import estimate, paired, rate
from .objectives import OURS, THEIRS, score
from .settlement import reverse

DECISION_LIMIT = 60
FIRST_TICK = 5
CAPTURE_BALANCE = 3.5
MIN_FIXED = 20
AGREEMENT_COUNT = 2


INITIAL = {"H": OURS, "J": OURS, "X": THEIRS, "Y": THEIRS}
POINTS = tuple(INITIAL)
END = 240
OPEN = (2, 2, 2, 2)
PRESSURE = {"spread": OPEN, "concentrated": (3, 1, 2, 2)}
PLANS = ("H", "X", "wait")
JOBS = ("control", "d1", "d2")
AFTER = ("back", "switch", "home")
LAYOUTS = ("even", "offset")


def respond(plan, owners):
    """First observed gain only. Break a simultaneous gain in point order."""
    require(plan in AFTER and any(owners[2:]), "expected a live gain")
    first = 2 if owners[2] else 3
    if plan == "home":
        return 1 if owners[0] and not owners[1] else 0
    return first if plan == "back" else 5 - first


def choose(plan, owners):
    """One decision, with a public snapshot at the prescribed order time."""
    require(plan in PLANS, "unknown plan")
    if plan == "wait":
        return next((i for i in (0, 1) if not owners[i]), 2)
    return POINTS.index(plan)


@dataclass(frozen=True, slots=True)
class Deployment:
    initial: tuple
    budget: float
    layout: str
    extra: int


class Pool:
    def __init__(self, unit, side, human, *args, **kwargs):
        deployment = Deployment(*args, **kwargs)
        require(unit.stock >= sum(deployment.initial) + 2, "insufficient companies")
        require(sum(deployment.initial) * unit.setup + 2 * unit.price <= deployment.budget, "insufficient supply")
        self.groups = [Group(unit, n, 0, 0) for n in deployment.initial]
        self.delays = []
        for owner in INITIAL.values():
            local = (owner == OURS) == human
            delay = (5 if local else 30) if deployment.layout == "offset" and side == "allied" else 10
            self.delays.append(delay + deployment.extra)
        self.order = None

    def send(self, i, t):
        require(self.order is None, "reserve already spent")
        group = self.groups[i]
        group.when, group.latency = t, self.delays[i]
        self.order = dict(point=POINTS[i], ordered=t, arrived=t + group.latency)

    def ledger(self):
        rows = [g.stats() for g in self.groups]
        return dict(self.order, **{k: sum(row[k] for row in rows) for k in ("lost", "broken", "supply")})


@dataclass(frozen=True, slots=True)
class Match:
    pressure: str
    layout: str
    plan: str
    rival: str
    draws: list
    supply: dict
    extra: int
    crowded: bool
    order: str


def play(units, human, *args, **kwargs):
    """One shared tape in time-major, H/J/X/Y order. Both act on the pre-step state."""
    matchup = Match(*args, **kwargs)
    require(
        matchup.rival in ("H", "X") and matchup.layout in LAYOUTS and matchup.pressure in PRESSURE,
        "unsupported situation",
    )
    enemy = reverse(human)
    u, v = units[human], units[enemy]
    ours = Pool(u, human, True, OPEN, matchup.supply[human], matchup.layout, matchup.extra)
    theirs = Pool(v, enemy, False, PRESSURE[matchup.pressure], matchup.supply[enemy], matchup.layout, matchup.extra)
    rate_us = 0.04 * STEP / u.period * u.damage / v.hp * u.size
    rate_them = 0.04 * STEP / v.period * v.damage / u.hp * v.size
    owns = [True, True, False, False]
    balances = [0.0] * len(POINTS)
    changes = []
    zones = list(enumerate(zip(ours.groups, theirs.groups, strict=False)))
    require(len(matchup.draws) == END // STEP * len(zones), "incomplete tape")
    stream = iter(matchup.draws)
    for t in range(0, END, STEP):
        if matchup.plan in AFTER:
            if ours.order is None and (any(owns[2:]) or t == DECISION_LIMIT):
                ours.send(respond(matchup.plan, owns) if any(owns[2:]) else 2, t)
                ours.order["snapshot"] = tuple(owns)
        elif t == (35 if matchup.plan == "wait" else 5):
            ours.send(choose(matchup.plan, owns), t)
        if t == FIRST_TICK:
            theirs.send(choose(matchup.rival, owns), t)
        for i, (a, b) in zones:
            qa, qb, noise = next(stream)
            x, y = a.strength(t), b.strength(t)
            if x + y == 0:
                continue
            x, y = min(3.0, x), min(3.0, y)
            a.apply(rate_them * y * qb, matchup.crowded)
            b.apply(rate_us * x * qa, matchup.crowded)
            gap = x - y + noise * min(x, y)
            balances[i] = max(0.0, balances[i] + (-gap if owns[i] else gap))
            if balances[i] >= CAPTURE_BALANCE:
                owns[i] = not owns[i]
                changes.append((t + STEP, POINTS[i], OURS if owns[i] else THEIRS))
                balances[i] = 0.0
    return dict(
        score(INITIAL, changes, END, order=matchup.order, challenged=True),
        changes=changes,
        us=ours.ledger(),
        them=theirs.ledger(),
    )


def summarize(rows):
    out = {key: rate([r[key] for r in rows]) for key in (*JOBS, "draw", "lost_home_before_check")}
    for key in ("home_end", "away_end", "resets"):
        out[key] = estimate([r[key] for r in rows])
    for key in ("d1_tie", "d2_tie"):
        out[key] = sum(r[key] for r in rows)
    out["inspection"] = Counter(r["d2_status"] for r in rows)
    out["destinations"] = Counter(r["us"]["point"] for r in rows)
    for side in ("us", "them"):
        out[side] = {key: estimate([r[side][key] for r in rows]) for key in ("lost", "broken", "supply")}
    denom = out["them"]["lost"]["mean"]
    out["loss_ratio"] = out["us"]["lost"]["mean"] / denom if denom else None
    out["first_tape"] = rows[0]
    return out


def contrast(samples, a, b, jobs=JOBS):
    pairs = list(zip(samples[a], samples[b], strict=True))
    out = {"first": a, "second": b}
    for job in jobs:
        diffs = [x[job] - y[job] for x, y in pairs]
        stat = paired(diffs)
        winner = {"early": a, "reserve": b, "unclear": "unclear"}[stat.pop("preference")]
        stat["only_first"] = stat.pop("only_early")
        stat["only_second"] = stat.pop("only_reserve")
        stat["raw"] = winner
        # Put every timer ambiguity against the apparent winner. Never select
        # a rank from a tiny number of unambiguous discordant outcomes.
        if winner != "unclear" and job in ("d1", "d2"):
            key = job + "_tie"
            oriented = pairs if winner == a else [(y, x) for x, y in pairs]
            worst = [(0 if x[key] else x[job]) - (1 if y[key] else y[job]) for x, y in oriented]
            fixed = sum(d != 0 and not x[key] and not y[key] for d, (x, y) in zip(diffs, pairs, strict=False))
            if fixed < MIN_FIXED or paired(worst)["preference"] != "early":
                winner = "unclear"
        stat["preferred"] = winner
        out[job] = stat
    out["reversals"] = [
        f"{j}/{k}" for j, k in combinations(jobs, 2) if {out[j]["preferred"], out[k]["preferred"]} == {a, b}
    ]
    out["own_loss"] = estimate([x["us"]["lost"] - y["us"]["lost"] for x, y in pairs])
    for key in ("home_end", "away_end"):
        out[key] = estimate([x[key] - y[key] for x, y in pairs])
    return out


@dataclass(frozen=True, slots=True)
class Sensitivity:
    extra: int = 0
    crowded: bool = False
    order: str = "timer"


def screen(units, seed, trials, supply, *args, **kwargs):
    options = Sensitivity(*args, **kwargs)
    integer(trials, 1, 500)
    integer(seed, 0, 2**63 - 1)
    require(options.extra in (0, 20), "unsupported journey increment")
    for side in SEATS:
        integer(supply[side], 1)
    tapes = [tape(seed + i, END * len(POINTS)) for i in range(trials)]
    cases = []
    counts = {j: Counter() for j in JOBS}
    pair_flips, winner_flips = Counter(), Counter()
    for human, pressure, layout, rival in product(SEATS, PRESSURE, LAYOUTS, ("H", "X")):
        samples = {
            p: [
                play(
                    units,
                    human,
                    pressure,
                    layout,
                    p,
                    rival,
                    draws,
                    supply,
                    options.extra,
                    options.crowded,
                    options.order,
                )
                for draws in tapes
            ]
            for p in PLANS
        }
        diffs = [contrast(samples, a, b) for a, b in combinations(PLANS, 2)]
        for d in diffs:
            pair_flips.update(d["reversals"])
        winners = {}
        for j in JOBS:
            prefs = [d[j]["preferred"] for d in diffs]
            winners[j] = next((p for p in PLANS if prefs.count(p) == AGREEMENT_COUNT), "unclear")
            counts[j][winners[j]] += 1
        for j, k in combinations(JOBS, 2):
            if winners[j] != winners[k] and "unclear" not in (winners[j], winners[k]):
                winner_flips[f"{j}/{k}"] += 1
        cases.append(
            dict(
                human=human,
                pressure=pressure,
                layout=layout,
                rival=rival,
                policies={p: summarize(rows) for p, rows in samples.items()},
                contrasts=diffs,
                winners=winners,
            )
        )
    return dict(
        tapes=trials,
        battles=trials * len(cases) * len(PLANS),
        cases=cases,
        winner_counts=counts,
        pair_reversals=pair_flips,
        winner_reversals=winner_flips,
    )


def main():
    start = time.perf_counter()
    parser = argparse.ArgumentParser(description="Synthetic field only; no map verdict.")
    src = parser.add_mutually_exclusive_group(required=True)
    src.add_argument("--src", help="trusted private copy of ModTools/src")
    src.add_argument("--synthetic", action="store_true")
    parser.add_argument("--build")
    parser.add_argument("--allied", choices=("british", "french"))
    parser.add_argument("--seed", type=int, default=271828)
    parser.add_argument("--trials", type=int, default=300)
    parser.add_argument("--supply", type=int, nargs=2, default=(80, 80), metavar=("ALLIED", "CENTRAL"))
    parser.add_argument("--extra", type=int, choices=(0, 20), default=0, help="extra journey seconds")
    parser.add_argument("--crowded", action="store_true")
    parser.add_argument("--order", choices=("timer", "event"), default="timer")
    args = parser.parse_args()
    if args.synthetic:
        require(args.allied is None and args.build is None, "no build or roster in synthetic mode")
        r = synthetic()
    else:
        require(args.src and args.build, "provide --src and --build")
        args.allied = args.allied or "british"
        r = load(args.src, args.build, args.allied)
    result = screen(
        r.units,
        args.seed,
        args.trials,
        dict(zip(SEATS, args.supply, strict=False)),
        args.extra,
        args.crowded,
        args.order,
    )
    print(
        json.dumps(
            dict(
                status="uncalibrated_proxy",
                build=r.version,
                fingerprint=r.fingerprint,
                options=vars(args),
                result=result,
                elapsed_s=time.perf_counter() - start,
            ),
            allow_nan=False,
        )
    )


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, TypeError, KeyError, ParseError, OverflowError, RecursionError) as exc:
        sys.exit(f"abstain: {exc}")
