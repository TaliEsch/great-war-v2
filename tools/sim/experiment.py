"""Paired screening; estimates and uncertainty describe draws, not engine error."""

from collections import Counter, defaultdict
from dataclasses import dataclass
from itertools import product
from math import sqrt
from statistics import fmean

from .battle import PLANS, PRESSURE, STEP, battle, tape
from .data import SEATS, integer, require
from .settlement import campaign, reverse

MIN_DISCORDANT = 20
EVEN_RATE = 0.5
MAX_TICKS = 2_000_000


JOBS = ("control", "consolidation")
MATCHUPS = tuple(product(PLANS, repeat=2))


def rate(xs):
    """Wilson score interval, no continuity correction."""
    n = len(xs)
    p = sum(xs) / n
    z = 1.96
    denom = 1 + z * z / n
    center = (p + z * z / (2 * n)) / denom
    half = z * sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / denom
    lo = 0.0 if p == 0 else max(0.0, center - half)
    hi = 1.0 if p == 1 else min(1.0, center + half)
    return {"n": n, "rate": p, "ci95": (lo, hi)}


def estimate(xs):
    n = len(xs)
    mean = fmean(xs)
    se = sqrt(sum((x - mean) ** 2 for x in xs) / (n * (n - 1))) if n > 1 else None
    return {"n": n, "mean": mean, "se": se}


def paired(ds):
    """For each seed: +1 early alone succeeds; -1 reserve alone succeeds."""
    out = estimate(ds)
    plus, minus = ds.count(1), ds.count(-1)
    out.update(only_early=plus, only_reserve=minus, preference="unclear")
    if plus + minus >= MIN_DISCORDANT:
        lo, hi = rate([1] * plus + [0] * minus)["ci95"]
        if lo > EVEN_RATE:
            out["preference"] = "early"
        elif hi < EVEN_RATE:
            out["preference"] = "reserve"
    return out


def summarize(r, rows, attacker, before, round_to):
    counts = {k: Counter(v[k] for v in rows) for k in ("field", "client")}
    out = {job: rate([v[job] for v in rows]) for job in JOBS}
    # A band is a diagnostic, not a verified game outcome. Keep unclassified in the denominator.
    out["attacker_field_band_rate"] = rate([v["field"].startswith("attacker_") for v in rows])
    out.update(
        counts,
        mean_resets=fmean(v["resets"] for v in rows),
        mean_longest=fmean(v["longest"] for v in rows),
        gain_rate=rate([bool(v["changes"]) for v in rows]),
        example=rows[0],
        held_not_end=sum(v["consolidation"] > v["control"] for v in rows),
        end_not_held=sum(v["control"] > v["consolidation"] for v in rows),
    )
    # Human perspective for the XML ratio only: the attacker. Do not reverse that award.
    paths = [campaign(r, before, v["delta"], round_to, attacker) for v in rows]
    out["will_winners"] = Counter(p["winner"] or "none" for p in paths)
    for role, seat in [("attacker", attacker), ("defender", reverse(attacker))]:
        side = {k: estimate([v[role][k] for v in rows]) for k in ("lost", "replacement", "order", "supply", "broken")}
        side.update(
            reasons=Counter(v[role]["reason"] for v in rows),
            delta=estimate([v["delta"][seat] for v in rows]),
            after=estimate([p["after_battle"][seat] for p in paths]),
        )
        nxt = [p["next"][seat] for p in paths if p["next"] is not None]
        side["advanced"] = estimate(nxt) if nxt else None
        out[role] = side
    denom = out["defender"]["lost"]["mean"]
    out["attacker_over_defender_loss"] = out["attacker"]["lost"]["mean"] / denom if denom else None
    return out


def contrasts(samples):
    results = []
    for role, rival in product(("attacker", "defender"), PLANS):
        is_a = role == "attacker"
        early, reserve = (samples[(plan, rival) if is_a else (rival, plan)] for plan in PLANS)
        row = {"role": role, "fixed_rival": rival}
        for job in JOBS:
            row[job] = paired([(e[job] - s[job]) * (1 if is_a else -1) for e, s in zip(early, reserve, strict=False)])
        row["lost_difference"] = estimate(
            [e[role]["lost"] - s[role]["lost"] for e, s in zip(early, reserve, strict=False)]
        )
        prefs = {row[j]["preference"] for j in JOBS}
        row["changed_preference"] = prefs == set(PLANS)
        results.append(row)
    return results


@dataclass(frozen=True, slots=True)
class Experiment:
    trials: int
    seed: int
    end: int
    hold: int
    tired: bool
    crowded: bool
    before: dict
    round_to: int


def compare(r, layouts, *args, **kwargs):
    trial = Experiment(*args, **kwargs)
    integer(trial.trials, 1, 2000)
    integer(trial.end, 120, 300)
    integer(trial.hold, 1, trial.end)
    require(trial.end % STEP == 0, "horizon must be a multiple of five")
    total = trial.trials * len(layouts) * len(PRESSURE) * len(SEATS) * len(MATCHUPS)
    require(total * trial.end // STEP <= MAX_TICKS, "over two million ticks; lower trials")
    cases = []
    diversity = defaultdict(Counter)
    by_layout, by_pressure = defaultdict(set), defaultdict(set)
    for layout, pressure, attacker in product(layouts, PRESSURE, SEATS):
        samples = {m: [] for m in MATCHUPS}
        for i in range(trial.trials):
            draws = tape(trial.seed + i, trial.end)
            for m in MATCHUPS:
                samples[m].append(
                    battle(r, attacker, layout, pressure, m, draws, trial.hold, trial.tired, trial.crowded)
                )
        cells = [
            {"plans": m, **summarize(r, rows, attacker, trial.before, trial.round_to)} for m, rows in samples.items()
        ]
        diffs = contrasts(samples)
        for diff in diffs:
            for job in JOBS:
                key = "/".join((attacker, diff["role"], diff["fixed_rival"], job))
                pref = diff[job]["preference"]
                diversity[key][pref] += 1
                by_layout[(key, layout.objective)].add(pref)
                by_pressure[(key, pressure)].add(pref)
        cases.append(
            {
                "attacker": attacker,
                "pressure": pressure,
                "layout": vars(layout),
                "matchups": cells,
                "paired_early_minus_reserve": diffs,
            }
        )
    return {
        "battles": total,
        "independent_tapes": trial.trials,
        "cases": cases,
        "preference_counts": diversity,
        "pressure_reversals": sorted(k for k, v in by_layout.items() if set(PLANS) <= v),
        "layout_reversals": sorted(k for k, v in by_pressure.items() if set(PLANS) <= v),
        "situation_reversals": sorted(k for k, v in diversity.items() if all(v[p] for p in PLANS)),
        "job_reversals": sum(d["changed_preference"] for c in cases for d in c["paired_early_minus_reserve"]),
    }
