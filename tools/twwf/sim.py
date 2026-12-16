"""Report one-loss choices and route witnesses in the same convention for both models."""

import json
import re
from collections.abc import Callable
from dataclasses import dataclass
from itertools import pairwise
from math import dist

import numpy as np
from PIL import Image, ImageDraw

from tools.maps.topology import analyse, require

SEAT_COUNT = 2
GOAL_COUNT = 4
COST_TOLERANCE = 1e-5
NEUTRAL_BAND = 400


ALLOWANCES = (7000, 9000, 12000)
REFERENCE = 2200


@dataclass(frozen=True)
class Scenario:
    """Two ordered pairs of objectives, launch ownership and route-closure policy."""

    seats: dict
    exits: dict
    transfers: dict
    reserves: dict
    closure: Callable
    allow_blocked: bool = False

    def __post_init__(self):
        """Reject unknown owners, ambiguous objectives and invalid switch points."""
        require(
            len(self.seats) == SEAT_COUNT
            and all(isinstance(pair, str) and re.fullmatch("[A-Za-z]{2}", pair) for pair in self.seats.values()),
            "need two pairs",
        )
        require(len(set(self.goals)) == GOAL_COUNT and not self.reserves.keys() & self.exits.keys(), "duplicate roles")
        require(
            set(self.exits.values()) == self.seats.keys() and set(self.reserves.values()) <= self.seats.keys(),
            "launch owner",
        )
        require(
            all(k in self.exits and goal in set(self.seats[self.exits[k]]) for k, goal in self.transfers.items()),
            "invalid transfer",
        )

    @property
    def goals(self):
        """All goal IDs in seat and wing order."""
        return "".join(self.seats.values())

    def starts(self, lost=None):
        """Switch only the exits attached to the lost objective."""
        require(lost is None or lost in set(self.goals), "unknown loss")
        owners = self.exits.copy()
        for key, goal in self.transfers.items():
            if goal == lost:
                (owners[key],) = self.seats.keys() - {owners[key]}
        return owners


@dataclass(frozen=True, slots=True, kw_only=True)
class Sweep:
    """Raster transform and crossing mask dimensions for a route closure."""

    size: tuple[int, int]
    pixel: Callable
    band: tuple[int, int]
    radius: int
    clear: int


def sweep(path, goal, full=False, **kwargs):
    """Block a crossing band except at goal, or the entire path for strict audits."""
    grid = Sweep(**kwargs)
    width, height = grid.size
    require(0 <= grid.band[0] <= grid.band[1] < height and min(grid.radius, grid.clear) >= 0, "invalid sweep")
    im = Image.new("L", grid.size)
    draw = ImageDraw.Draw(im)
    for a, b in pairwise(path):
        draw.line([grid.pixel(a), grid.pixel(b)], 1)
    y, x = np.nonzero(np.asarray(im))
    # Square dilation by difference array, clipped at the edge of the field.
    diff = np.zeros((height + 1, width + 1), np.int32)
    for i, j in zip(y, x, strict=False):
        if full or grid.band[0] <= i <= grid.band[1]:
            t, b = max(0, i - grid.radius), min(height, i + grid.radius + 1)
            left, r = max(0, j - grid.radius), min(width, j + grid.radius + 1)
            diff[t, left] += 1
            diff[b, left] -= 1
            diff[t, r] -= 1
            diff[b, r] += 1
    mask = diff[:-1, :-1].cumsum(0, dtype=np.int32).cumsum(1, dtype=np.int32) > 0
    if not full:
        u, v = grid.pixel(goal)
        require(0 <= u < width and 0 <= v < height, "off-field objective")
        yy, xx = np.ogrid[-v : height - v, -u : width - u]
        mask &= xx**2 + yy**2 > grid.clear**2
    return mask


def write(path, data):
    """Write each new result once, refusing nonfinite scores."""
    with path.open("x") as f:
        json.dump(data, f, indent=2, allow_nan=False)
        f.write("\n")


def responses(moves, seats):
    """Classify each reserve's options after exactly one home loss."""
    result = {}
    for seat, home in seats.items():
        (other,) = seats.keys() - {seat}
        away = seats[other]
        result[seat] = {limit: {} for limit in ALLOWANCES}
        for start, costs in moves[seat].items():
            trade = min(costs[g] for g in away)
            for goal in home:
                for limit, action in zip(ALLOWANCES, choices(costs[goal], trade), strict=True):
                    result[seat][limit][start + "-" + goal] = action
    return result


def group(owners, s):
    """Select the spawn IDs belonging to one seat."""
    return [k for k, v in owners.items() if v == s]


def best(routes, ids):
    """Return the cheapest route cost and its deterministic witness ID."""
    return min((routes[k][0], k) for k in ids if k in routes)


def overlap(a, b):
    """Measure common undirected path length in world units."""
    edges = {frozenset((p, q)) for p, q in pairwise(a)}
    return round(sum(dist(p, q) for p, q in pairwise(b) if frozenset((p, q)) in edges))


def ratio(value, baseline, places):
    """Equal instant arrivals tie; a positive detour from zero has no finite multiple."""
    require(value >= 0 and baseline >= 0, "negative route cost")
    if baseline == 0:
        require(value == 0, "undefined bypass from zero cost")
        return 1.0
    return round(value / baseline, places)


@dataclass(frozen=True, slots=True)
class Attack:
    """Target, capture radius and eligible starting points for one bypass search."""

    g: str
    radius: int
    ids: list


def alternative(model, case, routes, *args, **kwargs):
    """Block the crossing and retain any alternate route and cost."""
    attack = Attack(*args, **kwargs)
    cost, key = best(routes, attack.ids)
    path = routes[key][1]
    result = dict(start=key, cost=round(cost), path=path, bypass=None)
    alt = model.solve(attack.g, attack.radius, attack.ids, case.closure(path, attack.g))
    if alt:
        v, k = best(alt, attack.ids)
        q = alt[k][1]
        result["bypass"] = dict(start=k, cost=round(v), multiple=ratio(v, cost, 5), shared=overlap(path, q), path=q)
    return result


def choices(restore, trade):
    """Classify available responses at each inclusive travel allowance."""
    return [
        "both" if max(restore, trade) <= a else "trade" if trade <= a else "restore" if restore <= a else "neither"
        for a in ALLOWANCES
    ]


@dataclass(frozen=True, slots=True)
class Race:
    """Reverse-route witnesses to compare against the forward graph."""

    g: str
    radius: int
    routes: dict


def w2(out, model, case, *args, **kwargs):
    """Cross-check each reverse race with the independent W2 forward graph."""
    # Each graph contains one and only one virtual terminal. Repeat with each
    # tag transfer, comparing the W2 forward solution to the reverse search.
    race = Race(*args, **kwargs)
    owners = case.starts()
    data = model.graph(race.g, race.radius, owners)
    reports = {}
    for loss in [None] + (list(case.goals) if case.transfers else []):
        state = case.starts(loss)
        data["nodes"] = [dict(n, spawn=state[n["id"]]) if n["id"] in state else n for n in data["nodes"]]
        if loss is None:
            write(out / (race.g + ".json"), data)
        report = analyse(data)
        require(report["gate"]["status"] == "incomplete", "survey")
        for s, r in report["objectives"][race.g].items():
            require(
                r["reachable"] and abs(r["cost"] - best(race.routes, group(state, s))[0]) < COST_TOLERANCE, "W2 race"
            )
            for k, v in r["spawn_costs"].items():
                require(v is not None and abs(v - race.routes[k][0]) < COST_TOLERANCE, "W2 exit")
        reports[loss or "opening"] = report
    write(out / (race.g + "-w2.json"), reports)


def probe(model, case, radius, out=None):
    """Score an opening and every single loss; keep route witnesses, not win odds."""
    owners = case.starts()
    # A closed notional staging spot is a negative result, never snap it.
    require(
        not model.blocked or (case.allow_blocked and set(model.blocked) <= set(case.reserves)),
        f"blocked approach {model.blocked}",
    )
    ids = list(owners) + [k for k in case.reserves if k not in model.blocked]
    routes = {g: model.solve(g, radius, ids) for g in case.goals}
    for g, r in routes.items():
        require(set(r) == set(ids), f"missing approach {g}: {set(ids) - set(r)}")
        if out:
            w2(out, model, case, g, radius, r)
    costs = {k: {g: round(r[k][0]) for g, r in routes.items()} for k in ids}
    seats = case.seats
    sides = tuple(seats)
    moves, loss, attacks, races, ranking = {}, {}, {}, {}, {}
    for i, s in enumerate(sides):
        other = sides[1 - i]
        home, away = seats[s], seats[other]
        moves[s] = {k: costs[k] for k in case.reserves if k in costs and case.reserves[k] == s}

        def nearest(ids, g):
            """Round the cheapest reachable cost once, after selecting the start."""
            return round(best(routes[g], ids)[0])

        for g in home:
            switched = case.starts(g)
            own, enemy = group(switched, s), group(switched, other)
            races[g] = [nearest(group(owners, side), g) for side in (s, other)]
            trade = {q: nearest(own, q) for q in away}
            restore = nearest(own, g)
            loss[g] = dict(
                race=[restore, nearest(enemy, g)],
                trade=trade,
                nextHome=nearest(enemy, home.replace(g, "")),
                choices=choices(restore, min(trade.values())),
            )
        for g in away:
            attacks[g] = alternative(model, case, routes[g], g, radius, group(owners, s))
        delta = attacks[away[1]]["cost"] - attacks[away[0]]["cost"]
        ranking[s] = dict(delta=delta, wing="-" if abs(delta) <= NEUTRAL_BAND else "W" if delta > 0 else "E")
    # After transfer, repeat the original owner's ATTACK alternatives, not an
    # attack from the captured exit on the same bank.
    if case.transfers and radius == REFERENCE:
        for i, s in enumerate(sides):
            for lost in seats[s]:
                own = group(case.starts(lost), s)
                loss[lost]["attacks"] = {
                    g: alternative(model, case, routes[g], g, radius, own) for g in seats[sides[1 - i]]
                }
    first, second = seats.values()
    role = {
        g: [ratio(min(a, b), max(a, b), 4) for a, b in zip(races[g], races[q], strict=False)]
        for g, q in zip(first, second, strict=False)
    }
    shared = {a + b: overlap(attacks[a]["path"], attacks[b]["path"]) for a in second for b in first}
    result = dict(
        origins=model.xy,
        costs=costs,
        opening=races,
        lost=loss,
        attacks=attacks,
        ranking=ranking,
        role=role,
        shared=shared,
        response=responses(moves, seats),
    )
    if model.blocked:
        result["unavailableReserve"] = model.blocked
        print("No staging here:", model.blocked)
    return result


def line(label, r):
    """Print comparable opening costs and bypass multiples."""
    a = r["attacks"].values()
    print(
        label,
        "".join(t["wing"] for t in r["ranking"].values()),
        *(t["cost"] for t in a),
        [round(t["bypass"]["multiple"], 3) if t["bypass"] else None for t in a],
        flush=True,
    )


def compare(out, case, models, radii):
    """Score identical radii across supplied models, cross-checking the reference mesh."""
    result = {}
    for key, model in models:
        for radius in radii:
            tag = key + "-" + str(radius)
            require(tag not in result, "duplicate model or radius")
            proof = out if key == "mesh" and radius == REFERENCE else None
            result[tag] = probe(model, case, radius, proof)
            if radius == REFERENCE:
                line(out.name + "-" + key, result[tag])
    write(out / "results.json", result)
