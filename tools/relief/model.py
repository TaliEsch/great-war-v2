"""Three separate W1 contests coupled by a single dispatch per side and optional queue."""
from dataclasses import replace
from random import Random

from tools.sim.battle import Layout, STEP, battle, tape
from tools.sim.data import SEATS, Unit, integer, require, synthetic

from .oracle import POINTS, held, window

# docs/tests/paired-objectives.md:21–35. Only W1 group/ownership outputs used.
UNIT = Unit(75, 4, 4, 3, 120, 2, .3, 10, 5, 20, 20)
RULES = replace(synthetic(), units=dict.fromkeys(SEATS, UNIT))
CONTACT, ORDER, END = 60, 120, 270
BUDGET = 65
PLANS = ('first', 'second', 'third')
VARIANTS = ('base', 'slow', 'deck', 'event')
JOBS = ('control', 'both', 'd3')


def draw(seed):
    stream = tape(seed, (END-CONTACT)*len(POINTS))
    return ({p: stream[i::3] for i, p in enumerate(POINTS)},
            Random(seed + (1 << 64)).randrange(2))


def choose(visible):
    """Permutation of all legal orders decided only by current ownership."""
    ranks = sorted(POINTS, key=lambda p: p not in visible)
    return dict(zip(PLANS, ranks, strict=True))


def arrivals(orders, variant, priority):
    return [ORDER + (70 if variant == 'slow' else 10) +
            (60 if variant == 'deck' and orders == ['B', 'B'] and i != priority else 0)
            for i in (0, 1)]


def lane(p, defender, draws, arrivals_by_team):
    """One W1 time series with both arrivals exogenous; no job or other-lane inputs."""
    teams = {'attacker': 1-defender, 'defender': defender}
    times = {k: None if arrivals_by_team[i] is None else arrivals_by_team[i]-CONTACT
             for k, i in teams.items()}
    r = battle(RULES, SEATS[1-defender], Layout(p, 0, 0), 'heavy', ('observed',)*2,
               draws, hold=1, arrivals=times)
    changes = [(CONTACT+t, p, 1-defender if gained else defender) for t, gained in r['changes']]
    return changes, {i: r[k] for k, i in teams.items()}


def ledger(team, lanes, target, arrival):
    rows = {p: r[1][team] for p, r in lanes.items()}
    active = {p: 3 + 2*(target == p) - row['broken'] for p, row in rows.items()}
    totals = {k: sum(row[k] for row in rows.values()) for k in ('lost', 'broken', 'supply')}
    require(all(row['order'] == (arrival-CONTACT if p == target else None) for p, row in rows.items()) and
            totals['supply'] == 9*UNIT.setup + 2*UNIT.price <= BUDGET and UNIT.stock >= 11,
            'not exactly one affordable dispatch')
    return dict(target=target, ordered=ORDER, arrived=arrival, active=active, **totals)


def play(human, allied, rival, draws, variant='base'):
    """All three matched counterfactuals. Lane paths cached only within this world."""
    integer(human, 0, 1)
    require(allied in ('S','SB') and rival in ('S','B') and variant in VARIANTS, 'bad scenario')
    streams, priority = draws
    require(set(streams) == set(POINTS) and all(len(s)*STEP == END-CONTACT for s in streams.values()),
            'incomplete tape')
    integer(priority, 0, 1)
    initial = {p: int(p not in allied) for p in POINTS}
    cache = {}

    def resolve(orders, times):
        lanes = {}
        for p in POINTS:
            visits = tuple(t if p == q else None for t, q in zip(times, orders, strict=True))
            if (p, visits) not in cache:
                cache[p, visits] = lane(p, initial[p], streams[p], visits)
            lanes[p] = cache[p, visits]
        events = sorted((e for changes, _ in lanes.values() for e in changes), key=lambda e: e[0])
        return lanes, events

    # A single public prefix, not conditional on any counterfactual succeeding.
    orders = [None, None]
    orders[1-human] = rival
    _, baseline = resolve(orders, arrivals(orders, variant, priority))
    owners = initial.copy()
    prefix = [e for e in baseline if e[0] <= ORDER]
    for _, p, owner in prefix:
        owners[p] = owner
    visible = held(owners, human)
    tied = bool(prefix and prefix[-1][0] == ORDER)
    state = dict(visible=visible, tied=tied, clean_pair=len(visible)==2 and not tied)
    plans = {}
    for name, target in choose(visible).items():
        orders[human] = target
        times = arrivals(orders, variant, priority)
        lanes, events = resolve(orders, times)
        require(prefix == [e for e in events if e[0] <= ORDER], 'future affected decision')
        score = window(human, initial, events, END, 'event' if variant == 'event' else 'timer')
        home = sum(initial[p] == human for p in score['final'])
        plans[name] = dict(score, changes=events, home_end=home, away_end=len(score['final'])-home,
                           us=ledger(human, lanes, target, times[human]),
                           them=ledger(1-human, lanes, rival, times[1-human]))
    return dict(**state, plans=plans)
