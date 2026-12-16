"""Matched decisions before and after a gain. No map, AI or engine observations."""

import argparse
import json
from collections import Counter
from dataclasses import dataclass
from itertools import combinations, product

from .battle import tape
from .data import SEATS, load, require
from .experiment import estimate, rate
from .objectives import OURS
from .paired import AFTER, END, JOBS, LAYOUTS, PLANS, POINTS, PRESSURE, contrast, play

DECISION_LIMIT = 60
BOTH_GAINS = 2
AGREEMENT_COUNT = 2


SCORES = ("gain", *JOBS)
CHECKS = {
    "base": {},
    "second": {"seed": 314159},
    "slow": {"extra": 20},
    "crowded": {"crowded": True},
    "event": {"order": "event"},
}


def observe(rows, triggered):
    """Include a tape only by information shared before dispatch, never by outcome."""
    for row in rows:
        row["gain"] = int(any(p in POINTS[2:] and owner == OURS for _, p, owner in row["changes"]))
        require(row["gain"] >= row["d1"], "bank without gain")
    if not triggered:
        return "opening"

    def prefix(row):
        us = row["us"]
        return (us["ordered"], us["snapshot"], [e for e in row["changes"] if e[0] <= us["ordered"]])

    t, owners, events = prefix(rows[0])
    require(all(prefix(r) == (t, owners, events) for r in rows), "unmatched prefix")
    gains = [(sec, p) for sec, p, team in events if team == OURS and p in POINTS[2:]]
    if not gains:
        require(t == DECISION_LIMIT and all(r["us"]["point"] == "X" and r == rows[0] for r in rows), "fallback")
        return "absent"
    require(t == gains[0][0] and t <= DECISION_LIMIT and sum(owners[2:]) == len(gains), "late decision")
    return ("intact" if all(owners[:2]) else "missing") + ("_both" if len(gains) == BOTH_GAINS else "_one")


@dataclass(frozen=True, slots=True)
class Contest:
    human: str
    pressure: str
    layout: str
    rival: str
    plans: tuple
    extra: int
    crowded: bool
    order: str


def compare(units, tapes, *args, **kwargs):
    case = Contest(*args, **kwargs)
    samples = {p: [] for p in case.plans}
    triggers = Counter()
    supply = dict.fromkeys(SEATS, 80)
    for draws in tapes:
        rows = [
            play(
                units,
                case.human,
                case.pressure,
                case.layout,
                p,
                case.rival,
                draws,
                supply,
                case.extra,
                case.crowded,
                case.order,
            )
            for p in case.plans
        ]
        kind = observe(rows, case.plans == AFTER)
        triggers[kind] += 1
        if kind != "absent":
            for p, row in zip(case.plans, rows, strict=True):
                samples[p].append(row)
    n = len(samples[case.plans[0]])
    stats, diffs = {}, []
    if n:
        for p, rows in samples.items():
            losses = {k: estimate([r[k]["lost"] for r in rows]) for k in ("us", "them")}
            other = losses["them"]["mean"]
            stats[p] = dict(
                scores={j: rate([r[j] for r in rows]) for j in SCORES},
                losses=losses,
                loss_ratio=losses["us"]["mean"] / other if other else None,
                destinations=Counter(r["us"]["point"] for r in rows),
            )
        diffs = [contrast(samples, a, b, SCORES) for a, b in combinations(case.plans, 2)]
    winners = {}
    for j in SCORES:
        prefs = [d[j]["preferred"] for d in diffs]
        winners[j] = next((p for p in case.plans if prefs.count(p) == AGREEMENT_COUNT), "unclear")
    return dict(n=n, triggers=triggers, winners=winners, stats=stats, contrasts=diffs)


@dataclass(frozen=True, slots=True)
class Screening:
    seed: int = 271828
    extra: int = 0
    crowded: bool = False
    order: str = "timer"
    trials: int = 300


def run(units, *args, **kwargs):
    options = Screening(*args, **kwargs)
    tapes = [tape(options.seed + i, END * len(POINTS)) for i in range(options.trials)]
    out = {}
    for stage, plans in [("opening", PLANS), ("response", AFTER)]:
        cases = {}
        for case in product(SEATS, PRESSURE, LAYOUTS, ("H", "X")):
            cases["/".join(case)] = compare(units, tapes, *case, plans, options.extra, options.crowded, options.order)
        out[stage] = dict(
            cases=cases,
            trials=options.trials,
            histories=len(cases) * options.trials * len(plans),
            winners={j: Counter(c["winners"][j] for c in cases.values()) for j in SCORES},
            reversals=Counter(k for c in cases.values() for d in c["contrasts"] for k in d["reversals"]),
        )
    return out


def stable(runs):
    """Keep case labels: do not vote across sensitivities or opposite seats."""
    require(set(runs) == set(CHECKS), "missing sensitivity")
    out = {}
    for case in runs["base"]["response"]["cases"]:
        rows = [r["response"]["cases"][case]["contrasts"] for r in runs.values()]
        if not all(rows):
            continue
        for pair in zip(*rows, strict=True):
            prefs = {d["d1"]["preferred"] for d in pair}
            if len(prefs) == 1 and "unclear" not in prefs:
                key = pair[0]["first"] + "/" + pair[0]["second"]
                out.setdefault(key, {}).setdefault(prefs.pop(), []).append(case)
    return out


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--src", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--allied", choices=("british", "french"), required=True)
    args = parser.parse_args()
    roster = load(args.src, args.build, args.allied)
    runs = {k: run(roster.units, **opts) for k, opts in CHECKS.items()}
    print(
        json.dumps(
            dict(
                status="uncalibrated_proxy",
                fingerprint=roster.fingerprint,
                build=roster.version,
                allied=args.allied,
                runs=runs,
                stable_d1=stable(runs),
            ),
            allow_nan=False,
        )
    )
