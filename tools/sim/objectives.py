"""Score one human's observed live history, not a settlement or a rival's complement."""

from dataclasses import dataclass

from .data import label, number, require

MAX_POINTS = 64
MAX_EVENTS = 2000
MIN_HOME = 2


HOLD = 60
INSPECT = 180
OURS, THEIRS, NEUTRAL = "us", "them", "neutral"


@dataclass(frozen=True, slots=True, kw_only=True)
class Observation:
    early: bool = False
    observed: bool = True
    challenged: bool | None = None
    order: str = "timer"


def replay(initial, events, end, teams, obs: Observation):
    home, away = teams
    require(isinstance(events, (tuple, list)) and len(events) <= MAX_EVENTS, "invalid events")
    held = home.copy()
    at = home.copy()
    minimum = home.copy()
    maximum = home.copy()
    starts = {}
    completions = []
    losses = []
    last = 0
    for t, p, owner in events:
        last = number(t, last, end)
        require(p in initial and owner in (OURS, THEIRS, NEUTRAL), "unknown point or live owner")
        if p not in home and p not in away:
            continue
        if (p in held) == (owner == OURS):  # duplicate or change between two non-human states
            continue
        if owner == OURS:
            held.add(p)
            if p in away:
                starts[p] = t
        else:
            held.remove(p)
            if p in home:
                losses.append(t)
            else:
                due = starts.pop(p) + HOLD
                completions.append((due, t))
        if t < INSPECT:
            minimum = held.copy()
            maximum = held.copy()
            at = held.copy()
        elif t == INSPECT:
            minimum.intersection_update(held)
            maximum.update(held)
            if obs.order == "event":
                at = held.copy()

    return held, at, minimum, maximum, starts, completions, losses


def score(initial, events, end, **kwargs):
    """Ordered (second, point, owner) callbacks. hq and neutral *starts* never count.

    challenged is independent evidence of home pressure, never inferred from loss.
    end is inclusive live observation, or an actual end callback (early=True).
    At equal times the explicit order puts all timers before or after changes
    and end. Also bound unknown order, including partial batches at inspection.
    """
    obs = Observation(**kwargs)
    require(obs.observed is True, "unobserved history; cannot score")
    require(obs.order in ("timer", "event") and type(obs.early) is bool, "unknown ordering or termination")
    require(obs.challenged is None or type(obs.challenged) is bool, "unknown challenge flag")
    number(end, 0, 300)
    require(isinstance(initial, dict) and 0 < len(initial) <= MAX_POINTS, "invalid start")
    for ref, owner in initial.items():
        label(ref)
        require(owner in (OURS, THEIRS, NEUTRAL, "hq"), "unknown initial owner")
    home = {p for p, side in initial.items() if side == OURS}
    away = {p for p, side in initial.items() if side == THEIRS}
    target = len(home)
    held, at, minimum, maximum, starts, completions, losses = replay(initial, events, end, (home, away), obs)
    # A live sample through t includes timers at t. An actual ending can cancel them.
    ended_holds = len(completions)
    completions.extend((start + HOLD, end if obs.early else float("inf")) for start in starts.values())
    certain = [due for due, loss in completions if due <= end and due < loss]
    possible = [due for due, loss in completions if due <= end and due <= loss]
    bank = min((possible if obs.order == "timer" else certain), default=None)
    d1 = None if not away else int(bank is not None)
    resets = sum(
        loss < due or (loss == due and obs.order == "event")
        for due, loss in completions[:ended_holds]
        if bank is None or loss < bank or (loss == bank and obs.order == "event")
    )

    def inspection(points):
        if target < MIN_HOME or not away:
            return "unavailable", None
        if end < INSPECT or (end == INSPECT and obs.early and obs.order == "event"):
            return ("early" if obs.early else "not_observed"), None
        count = len(points & home)
        if not count:
            return "displaced", 0
        if count == target:
            return "intact", 1
        if len(points) >= target:
            return "offset", 1
        return "short", 0

    reason, d2 = inspection(at)
    margin = 2 * len(held) - target - len(away)
    return dict(
        challenged=obs.challenged,
        control=int(margin > 0),
        draw=int(margin == 0),
        d1=d1,
        d2=d2,
        d1_status=(
            "unavailable" if not away else "banked" if bank is not None else "early" if obs.early else "incomplete"
        ),
        bank=bank,
        resets=resets,
        d1_tie=bool(possible) != bool(certain),
        d2_status=reason,
        d2_tie=(
            inspection(minimum)[1] != inspection(maximum)[1]
            or (obs.early and end == INSPECT and target >= MIN_HOME and bool(away))
        ),
        home_losses=len(losses),
        home_end=len(held & home),
        away_end=len(held & away),
        lost_home_before_check=any(t < INSPECT for t in losses),
    )
