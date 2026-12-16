"""One contested point. All spatial, timing and behavioural assumptions are proxies."""

from dataclasses import dataclass
from hashlib import sha256
from math import ceil
from random import Random

from .data import fields, integer, label, number, parse, read, require
from .settlement import debrief, field_band, reverse

MAX_OBJECTIVES = 500
MAX_DELAY = 50
COUNTER_TIME = 35
LATE_TIME = 60
PLAN_COUNT = 2
CAPTURE_BALANCE = 3.5


STEP = 5
PLANS = ("early", "reserve")
PRESSURE = {"light": 2, "heavy": 3}


@dataclass(frozen=True)
class Layout:
    objective: str
    allied: int  # reserve latency, seconds
    central: int
    units: str = "scripted seconds"
    costs: tuple = ()
    projection_sha256: str = ""

    def delays(self, attacker):
        return (self.allied, self.central) if attacker == "allied" else (self.central, self.allied)


def layouts(path, objective, speed):
    if path is None:
        require(objective is None and speed is None, "objective and speed need a projection")
        return [Layout("even", 10, 10), Layout("offset", 30, 5)]
    label(objective)
    number(speed, 0.0001)
    raw = read(path)
    doc = parse(raw)
    fields(doc, "version units objectives")
    integer(doc["version"], 1, 1)
    label(doc["units"])
    items = doc["objectives"]
    require(isinstance(items, list) and 0 < len(items) <= MAX_OBJECTIVES, "expected 1..500 objectives")
    by_id = {}
    for obj in items:
        fields(obj, "id allied_cost central_cost")
        name = label(obj["id"])
        require(name not in by_id, "duplicate objective")
        costs = (obj["allied_cost"], obj["central_cost"])
        for cost in costs:
            if cost is not None:
                number(cost)
        by_id[name] = costs
    require(objective in by_id, "unknown objective")
    costs = by_id[objective]
    require(None not in costs, "unreachable objective; abstain")
    delays = [STEP * ceil(cost / speed / STEP) for cost in costs]
    require(max(delays) <= MAX_DELAY, "reserve might not arrive in time; abstain")
    return [Layout(objective, *delays, doc["units"], costs, sha256(raw).hexdigest())]


def retention(changes, end, hold):
    """Ordered live ownership transitions: True = new attacker, False = lost (incl neutral)."""
    start = None
    longest = resets = 0
    achieved = None
    last = -1
    for t, gained in changes:
        require(
            type(gained) is bool and gained == (start is None) and last <= t <= end and t >= 0,
            "invalid live ownership sequence",
        )
        last = t
        if gained:
            start = t
        else:
            longest = max(longest, t - start)
            if t - start >= hold and achieved is None:
                achieved = start + hold
            start = None
            resets += 1
    if start is not None:
        longest = max(longest, end - start)
        if end - start >= hold and achieved is None:
            achieved = start + hold
    return {
        "control": int(start is not None),
        "consolidation": int(achieved is not None),
        "longest": longest,
        "resets": resets,
        "completed_at": achieved,
    }


def tape(seed, end):
    rng = Random(seed)
    return [(rng.uniform(0.2, 1.8), rng.uniform(0.2, 1.8), rng.uniform(-1, 1)) for _ in range(end // STEP)]


class Group:
    """An opening cohort and two paid replacements. No access to the other policy."""

    def __init__(self, unit, initial, latency, fatigue):
        self.initial = initial
        self.latency = latency
        self.unit = unit
        self.break_at = min(unit.size, ceil((unit.morale + fatigue) / unit.penalty))
        self.opening = initial
        self.spent = 0.0
        self.fresh = 0
        self.late_spent = 0.0
        self.when = None
        self.why = "saved"

    def choose(self, t, plan, owns):
        if plan == "observed" or t == 0 or self.when is not None:
            return
        if plan == "early":
            self.why = "first_contact"
        elif self.opening == 0 or self.spent >= 0.70 * self.break_at:
            self.why = "depleted"
        elif t >= COUNTER_TIME and not owns:
            self.why = "contest"
        elif t >= LATE_TIME:
            self.why = "relief"
        else:
            return
        self.when = t

    def strength(self, t):
        if self.when is not None and self.when + self.latency == t:
            self.fresh = 2
        return self.opening * (1 - self.spent / self.unit.size) + self.fresh * (1 - self.late_spent / self.unit.size)

    def apply(self, amount, crowded):
        # Equal exposure per active company; stop a cohort at its morale boundary.
        if self.opening + self.fresh == 0:
            return
        count = self.opening + self.fresh
        share = amount / (min(3, count) if crowded else count)
        if self.opening:
            self.spent = min(self.break_at, self.spent + share)
            if self.spent == self.break_at:
                self.opening = 0
        if self.fresh:
            self.late_spent = min(self.break_at, self.late_spent + share)
            if self.late_spent == self.break_at:
                self.fresh = 0

    def stats(self):
        lost = self.spent * self.initial + self.late_spent * 2
        broken = self.initial - self.opening + 2 * (self.late_spent == self.break_at)
        return {
            "lost": lost,
            "broken": broken,
            "replacement": self.unit.replace * lost,
            "order": self.when,
            "reason": self.why,
            "supply": self.initial * self.unit.setup + (2 * self.unit.price if self.when is not None else 0),
        }


@dataclass(frozen=True, slots=True)
class Engagement:
    layout: Layout
    pressure: str
    plans: tuple
    draws: list
    hold: int
    tired: bool = False
    crowded: bool = False
    arrivals: dict | None = None


def battle(r, attacker, *args, **kwargs):
    scenario = Engagement(*args, **kwargs)
    defender = reverse(attacker)
    end = STEP * len(scenario.draws)
    integer(scenario.hold, 1, end)
    require(scenario.pressure in PRESSURE, "unknown pressure")
    plans = scenario.plans
    if scenario.arrivals is None:
        require(len(plans) == PLAN_COUNT and all(p in PLANS for p in plans), "unknown plan")
    delay_a, delay_d = scenario.layout.delays(attacker)
    a = Group(r.units[attacker], 3, delay_a, r.fatigue if scenario.tired else 0)
    d = Group(r.units[defender], PRESSURE[scenario.pressure], delay_d, 0)
    if scenario.arrivals is not None:  # condition on observed arrivals, never infer AI policy
        plans = ("observed", "observed")
        for group, role in ((a, "attacker"), (d, "defender")):
            group.when = scenario.arrivals[role]
            group.latency = 0
            group.why = "observed_arrival"
    # Aggregate per-tick rates, not per-unit events. Both act on the pre-tick state.
    rate_a = 0.04 * STEP / a.unit.period * a.unit.damage / d.unit.hp * a.unit.size
    rate_d = 0.04 * STEP / d.unit.period * d.unit.damage / a.unit.hp * d.unit.size
    owns = False
    balance = 0.0
    changes = []
    for i, (qa, qd, noise) in enumerate(scenario.draws):
        t = i * STEP
        a.choose(t, plans[0], owns)
        d.choose(t, plans[1], not owns)
        x, y = a.strength(t), d.strength(t)
        if x + y == 0:
            continue
        # Pressure saturates in the single zone. Excess presence remains exposed.
        x, y = min(3.0, x), min(3.0, y)
        a.apply(rate_d * y * qd, scenario.crowded)
        d.apply(rate_a * x * qa, scenario.crowded)
        gap = x - y + noise * min(x, y)
        balance = max(0.0, balance + (-gap if owns else gap))
        if balance >= CAPTURE_BALANCE:
            owns = not owns
            changes.append((t + STEP, owns))
            balance = 0.0
    aa, dd = a.stats(), d.stats()
    a_score = r.scores[0] + dd["broken"] * d.unit.points + ((len(changes) + 1) // 2) * r.point
    d_score = r.scores[1] + aa["broken"] * a.unit.points + (len(changes) // 2) * r.point
    name, da, deg = debrief(r, a_score, d_score)
    return dict(
        retention(changes, end, scenario.hold),
        changes=changes,
        attacker=aa,
        defender=dd,
        score=(a_score, d_score),
        field=field_band(a_score, d_score),
        client=name,
        delta={attacker: da, defender: deg},
    )
