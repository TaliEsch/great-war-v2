"""Score explicit private observations only. No fitting tactical play to AR."""

from collections import Counter

from .battle import PRESSURE, STEP, Layout, battle, retention, tape
from .data import SEATS, fields, integer, label, number, require
from .experiment import JOBS, estimate, rate
from .settlement import automatic

PAIR_SIZE = 2
MAX_CHANGES = 600
CHANGE_FIELDS = 2
MAJORITY = 0.5
AUTO_LIMIT = 200
SHORT_LIMIT = 12
MIN_ATTACKS = 2


GRID = (1.0, 0.8, 1.2, 0.6, 1.4)
CLASSES = ("draw", "loss", "win")


def coarse(name):
    if name.startswith("Stalemate"):
        return "draw"
    if name.endswith("Loss"):
        return "loss"
    require(name.endswith("Victory"), "unknown AR result family")
    return "win"


def check_auto(r, row):
    fields(row, "id evidence pair split attacker setup corps supply fatigue will_before will_after attacker_result")
    require(row["setup"] == "base-corps-normal", "unsupported strategic setup")
    require(row["split"] in ("fit", "test") and row["attacker_result"] in CLASSES, "bad split/result")
    for key in ("corps", "supply", "fatigue", "will_before", "will_after"):
        fields(row[key], "allied central")
    for side in SEATS:
        integer(row["corps"][side], 1, 2)
        integer(row["supply"][side], 1)
        integer(row["fatigue"][side], 0, 1)
        for stage in ("will_before", "will_after"):
            integer(row[stage][side], 1, r.ceiling - 1)  # clipped changes are censored


def score_auto(r, rows, scale):
    scores, wrong, errors, details = [], [], {s: [] for s in SEATS}, []
    for row in rows:
        pred = automatic(r, row["attacker"], row["supply"], row["fatigue"], scale, row["corps"])
        dist = dict.fromkeys(CLASSES, 0.0)
        for k, p in pred["probability"].items():
            dist[coarse(k)] += p
        actual = row["attacker_result"]
        mode = max(dist, key=dist.get)
        wrong.append(actual != mode)
        scores.append(sum((p - (k == actual)) ** 2 for k, p in dist.items()))
        residual = {}
        for s in SEATS:
            residual[s] = pred["expected_delta"][s] - (row["will_after"][s] - row["will_before"][s])
            errors[s].append(abs(residual[s]))
        details.append(
            {
                "id": row["id"],
                "pair": row["pair"],
                "attacker": row["attacker"],
                "predicted": dist,
                "mode": mode,
                "observed": actual,
                "will_pred_minus_observed": residual,
            }
        )
    # Avoid treating matched sides as independent for precision estimates.
    pairs = {}
    for i, row in enumerate(rows):
        pairs.setdefault(row["pair"], []).append(i)

    def pair_mean(xs):
        values = [(xs[ix[0]] + xs[ix[1]]) / 2 for ix in pairs.values() if len(ix) == PAIR_SIZE]
        return estimate(values) if values else None

    return {
        "class_error": rate(wrong),
        "brier_sum": estimate(scores),
        "will_mae": {s: estimate(errors[s]) for s in SEATS},
        "details": details,
        "by_attacker": {
            s: rate([v for v, row in zip(wrong, rows, strict=False) if row["attacker"] == s])
            for s in SEATS
            if any(row["attacker"] == s for row in rows)
        },
        "pair_means": {
            "class_error": pair_mean(wrong),
            "brier_sum": pair_mean(scores),
            "will_mae": {s: pair_mean(errors[s]) for s in SEATS},
        },
    }


def check_short(row):
    fields(row, "id evidence split attacker setup pressure objective arrivals hold end changes")
    require(row["split"] == "test" and row["setup"] == "fresh-basic-point", "short runs are held-out only")
    fields(row["arrivals"], "attacker defender")
    label(row["objective"])
    require(row["pressure"] in PRESSURE, "unknown pressure")
    end = integer(row["end"], 30, 300)
    require(end % STEP == 0, "end off grid")
    integer(row["hold"], 1, end)
    for t in row["arrivals"].values():
        if t != "none":
            require(integer(t, STEP, end - STEP) % STEP == 0, "arrival off grid")
    changes = row["changes"]
    require(isinstance(changes, list) and len(changes) <= MAX_CHANGES, "invalid timeline")
    for entry in changes:
        require(isinstance(entry, list) and len(entry) == CHANGE_FIELDS, "expected [live_second, gained]")
        number(entry[0], 0, end)
    return retention(changes, end, row["hold"])


def score_short(r, rows, seed, trials):
    wrong = {key: [] for key in JOBS}
    seconds, details = [], []
    for row in rows:
        observed = check_short(row)
        layout = Layout(row["objective"], 0, 0)
        arrivals = {k: None if v == "none" else v for k, v in row["arrivals"].items()}
        samples = [
            battle(
                r,
                row["attacker"],
                layout,
                row["pressure"],
                None,
                tape(seed + i, row["end"]),
                row["hold"],
                arrivals=arrivals,
            )
            for i in range(trials)
        ]
        pred = {key: rate([s[key] for s in samples]) for key in JOBS}
        for key in JOBS:
            wrong[key].append((pred[key]["rate"] > MAJORITY) != observed[key])
        pred["longest"] = estimate([s["longest"] for s in samples])
        seconds.append(abs(pred["longest"]["mean"] - observed["longest"]))
        details.append({"id": row["id"], "attacker": row["attacker"], "observed": observed, "predicted": pred})
    return {
        "class_error": {k: rate(w) for k, w in wrong.items()},
        "longest_seconds_mae": estimate(seconds),
        "details": details,
    }


def calibrate(r, doc, seed, trials, allied="british"):
    require(r.fingerprint != "fixture", "synthetic data cannot calibrate")
    fields(doc, "schema build fingerprint allied origin auto short")
    integer(doc["schema"], 1, 1)
    auto, short = doc["auto"], doc["short"]
    require(
        isinstance(auto, list) and isinstance(short, list) and len(auto) <= AUTO_LIMIT and len(short) <= SHORT_LIMIT,
        "expected <=200 AR, <=12 short observations",
    )
    require(auto or short, "no ground truth; calibration pending")
    require(
        doc["origin"] == "private-live-ui"
        and doc["build"] == r.version
        and doc["allied"] == allied
        and doc["fingerprint"] == r.fingerprint,
        "require private-live-ui observations for this roster, build and digest",
    )
    integer(trials, 100, 1000)
    for field in ("id", "evidence"):
        require(
            len({label(v[field]) for v in auto + short}) == len(auto + short),
            "one row per independent start; repeated id or evidence",
        )
    for row in auto + short:
        require(row["attacker"] in SEATS, "unknown attacker")
    pairs = {}
    for row in auto:
        check_auto(r, row)
        key = label(row["pair"])
        sides = pairs.setdefault(key, {})
        require(row["attacker"] not in sides, "duplicate attacker within pair")
        if sides:
            other = next(iter(sides.values()))
            require(other["split"] == row["split"], "pair leaked between fit and test")
            require(other["corps"] == row["corps"], "mismatched rosters within pair")
        sides[row["attacker"]] = row
    fit = [v for v in auto if v["split"] == "fit"]
    test = [v for v in auto if v["split"] == "test"]
    counts = {k: Counter(v["attacker"] for v in rows) for k, rows in [("fit", fit), ("test", test), ("short", short)]}
    missing = [
        f"{k}: need two independent {s} attacks" for k in ("fit", "test") for s in SEATS if counts[k][s] < MIN_ATTACKS
    ]
    missing.extend(f"incomplete pair {k}" for k, v in pairs.items() if len(v) != PAIR_SIZE)
    out = {"counts": counts, "insufficient": missing, "scope": "diagnostics only; no map verdict"}
    if test:
        out["auto_raw_test"] = score_auto(r, test, 1.0)
    if not missing:
        scores = {s: score_auto(r, fit, s)["brier_sum"]["mean"] for s in GRID}
        scale = min(scores, key=scores.get)
        out.update(fit_scores=scores, relative_scale=scale, auto_test=score_auto(r, test, scale))
        if len(set(scores.values())) == 1:
            missing.append("no fit sensitivity to scale")
    if short:
        out["short_test"] = score_short(r, short, seed, trials)
    else:
        missing.append("no short private runs")
    return out
