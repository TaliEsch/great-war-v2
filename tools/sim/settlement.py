"""Three separate ledgers: field diagnostic, client Will sensitivity, server AR proxy."""

from collections import Counter
from dataclasses import dataclass
from math import floor

from .data import SEATS, integer, number, require

UNRESOLVED_GAP = 41
GREAT_GAP = 101
MAJOR_GAP = 81
STANDARD_GAP = 61


def reverse(seat):
    require(seat in SEATS, "invalid seat")
    return SEATS[1] if seat == SEATS[0] else SEATS[0]


@dataclass(frozen=True, slots=True)
class Advance:
    round_to: int
    human: str
    ai_attack: bool = False


def campaign(r, before, delta, *args, **kwargs):
    """Normal Will only. AI attacks skip the pre-advance full check."""
    turn = Advance(*args, **kwargs)
    integer(turn.round_to, 2, r.stop)
    ai = reverse(turn.human)
    for side in SEATS:
        number(before[side], 1, r.ceiling)

    def check(now, previous):
        if sum(now.values()) <= 0:
            return ai if previous[ai] >= previous[turn.human] else turn.human
        for s in SEATS:
            if now[s] <= 0:
                return reverse(s)
        return None

    post = {s: min(r.ceiling, before[s] + delta[s]) for s in SEATS}
    winner = None if turn.ai_attack else check(post, before)
    if winner:
        return {"after_battle": post, "next": None, "winner": winner}
    previous = before
    nxt = post.copy()
    if turn.round_to == r.stop:
        if sum(post.values()) > 0:
            previous, nxt = post, dict.fromkeys(SEATS, 0)
    elif turn.round_to >= r.drain_start:
        previous, nxt = post, {s: post[s] - r.drain for s in SEATS}
    return {"after_battle": post, "next": nxt, "winner": check(nxt, previous)}


def field_band(a, d):
    """Score gap only; no final override handling. Preserve unhandled equality."""
    gap = floor(abs(a - d) / ((a + d) / 2 or 1) * 100)
    if gap == UNRESOLVED_GAP:
        return "unresolved_41"
    if gap < UNRESOLVED_GAP:
        return "stalemate"
    return ("attacker" if a > d else "defender") + (
        "_great"
        if gap >= GREAT_GAP
        else "_major"
        if gap >= MAJOR_GAP
        else "_standard"
        if gap >= STANDARD_GAP
        else "_minor"
    )


def debrief(r, human_score, enemy_score):
    require(human_score >= 0 and enemy_score > 0, "undefined client score ratio")
    for upper, name, own, other in r.tiers:
        if human_score / enemy_score < upper:
            return name, own, other
    raise ValueError("outside client tiers")


@dataclass(frozen=True, slots=True)
class Commitment:
    supply: float
    fatigue: int
    attacking: bool
    waves: int = 1


def power(r, side, *args, **kwargs):
    """One full base corps per wave. Total SupplyValue is a scale, NOT an inferred actual supply."""
    force = Commitment(*args, **kwargs)
    c = r.corps[side]
    integer(force.waves, 1, 2)
    require(
        c.count <= r.pop and force.waves * c.count <= r.total_pop and force.waves * c.support <= r.support_cap,
        "roster exceeds AR cap",
    )
    number(force.supply, 1, 10000)
    integer(force.fatigue, 0, 1)
    setup = min(r.setup, force.supply * r.setup_fraction)
    budget = min(1.0, (force.supply - setup) / (force.waves * c.supply))
    fresh = 1 + force.fatigue * r.fatigue / r.divisor * r.discount
    require(budget > 0 and fresh > 0, "no effective strength")
    return force.waves * (c.attack if force.attacking else c.defense) * budget * fresh


@dataclass(frozen=True, slots=True)
class Resolution:
    scale: float = 1.0
    corps: dict | None = None


def automatic(r, attacker, supply, fatigue, *args, **kwargs):
    """Enumerate the hypothesised two-die kernel. No tactical inputs or rewards."""
    options = Resolution(*args, **kwargs)
    defender = reverse(attacker)
    corps = options.corps
    if corps is None:
        corps = dict.fromkeys(SEATS, 1)
    a = power(r, attacker, supply[attacker], fatigue[attacker], True, corps[attacker])
    d = power(r, defender, supply[defender], fatigue[defender], False, corps[defender])
    ratio = a / max(1, d) * number(options.scale, 0.5, 2.0)
    pivot, row = min(r.matrix, key=lambda x: abs(x[0] - ratio))
    # Uniform independent dice; half-index split symmetrically to avoid a rounding bias.
    weights = Counter()
    for x in range(r.dice):
        for y in range(r.dice):
            weights[row[(x + y) // 2]] += 1
            weights[row[(x + y + 1) // 2]] += 1
    dist = {name: n / (2 * r.dice**2) for name, n in weights.items()}
    will = dict.fromkeys(SEATS, 0.0)
    lost = dict.fromkeys(SEATS, 0.0)
    for name, p in dist.items():
        for side, outcome in ((attacker, name), (defender, r.results[name][2])):
            delta, fraction, _ = r.results[outcome]
            will[side] += p * delta
            lost[side] += p * fraction * r.corps[side].count * corps[side]
    return {
        "attacker": attacker,
        "ratio": ratio,
        "row": pivot,
        "probability": dist,
        "attacker_mode": max(dist, key=dist.get),
        "expected_delta": will,
        "expected_lost_company_equivalents": lost,
    }


@dataclass(frozen=True, slots=True)
class CampaignStep:
    before: dict
    round_to: int
    human: str
    corps: dict | None = None


def auto_step(r, attacker, supply, fatigue, *args, **kwargs):
    turn = CampaignStep(*args, **kwargs)
    report = automatic(r, attacker, supply, fatigue, corps=turn.corps)
    # Keep discrete outcomes until AFTER victory checks.
    campaigns = {}
    for name in report["probability"]:
        own, _, opposite = r.results[name]
        delta = {attacker: own, reverse(attacker): r.results[opposite][0]}
        campaigns[name] = campaign(r, turn.before, delta, turn.round_to, turn.human, ai_attack=attacker != turn.human)
    return dict(report, campaign_by_attacker_result=campaigns)
