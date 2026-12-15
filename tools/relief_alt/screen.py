"""Score four jobs on identical paths. No command can see the opposing order."""
from collections import Counter, defaultdict
from itertools import combinations, product

from tools.relief.model import (END, ORDER, PLANS, VARIANTS, UNIT, JOBS, arrivals, draw,
                                lane, play, ledger)
from tools.relief.oracle import POINTS, window
from tools.sim.data import SEATS, require
from tools.sim.experiment import estimate
from tools.sim.paired import contrast
from .duty import score


TASKS = (*JOBS, 'alt')
POLICIES = (*PLANS, 'save')
PAIRS = ('SV', 'SB', 'VB')


def withhold(human, initial, rival, draws, variant):
    streams, priority = draws
    orders = [None, None]
    orders[1-human] = rival
    times = arrivals(orders, variant, priority)
    lanes = {}
    for p in POINTS:
        visits = [t if target == p else None for t, target in zip(times, orders)]
        lanes[p] = lane(p, initial[p], streams[p], visits)
    events = sorted((e for changes, _ in lanes.values() for e in changes), key=lambda e: e[0])
    totals = {k: sum(rows[human][k] for _, rows in lanes.values()) for k in ('lost','broken','supply')}
    require(totals['supply'] == 9*UNIT.setup, 'unexpected charge')
    us = dict(target='-', arrived=None, active={p: 3-rows[human]['broken']
                                               for p, (_, rows) in lanes.items()}, **totals)
    them = ledger(1-human, lanes, rival, times[1-human])
    result = window(human, initial, events, END, 'event' if variant == 'event' else 'timer')
    home = sum(initial[p] == human for p in result['final'])
    return dict(result, us=us, them=them, changes=events, home_end=home,
                away_end=len(result['final'])-home)


def replay(human, allied, rival, draws, variant):
    initial = {p: int(p not in allied) for p in POINTS}
    base = play(human, allied, rival, draws, variant)
    plans = base['plans']
    passive = plans['save'] = withhold(human, initial, rival, draws, variant)
    prefix = [e for e in passive['changes'] if e[0] <= ORDER]
    for r in plans.values():
        require([e for e in r['changes'] if e[0] <= ORDER] == prefix, 'different prefix')
        r.update(score(human, initial, r['changes'], END, variant == 'event'))
        # W4 binary slots, not W4 mission logic.
        r.update(d1=r['both'], d1_tie=r['both_tie'], d2=r['d3'], d2_tie=r['d3_tie'])
    return base


def differences(samples, a, b):
    d = contrast(samples, a, b)
    d['both'], d['d3'] = d.pop('d1'), d.pop('d2')
    del d['reversals']
    return d


def compare(samples):
    extra = {p: [dict(r, d1=r['alt'], d1_tie=r['alt_tie']) for r in rows]
             for p, rows in samples.items()}
    deltas = {}
    for a, b in combinations(samples, 2):
        d = differences(samples, a, b)
        d['alt'] = contrast(extra, a, b)['d1']
        deltas[a+'-'+b] = d
    paid = [k for k in samples if k != 'save']
    wins = {}
    for job in TASKS:
        prefs = Counter(d[job]['preferred'] for d in deltas.values() if d['second'] != 'save')
        wins[job] = next((p for p in paid if prefs[p] == len(paid)-1), '?')
    scope = {}
    for job in TASKS:
        counts = Counter(sum(r[job] for r in group)
                         for group in zip(*(samples[p] for p in paid), strict=True))
        scope[job] = [counts[i] for i in range(len(paid)+1)]
    return dict(n=len(samples[paid[0]]), winners=wins, scope=scope, deltas=deltas,
                success={p: {j: sum(r[j] for r in rows) for j in TASKS}
                         for p, rows in samples.items()},
                ambiguous={p: {j: sum(r[j+'_tie'] for r in rows) for j in TASKS[1:]}
                           for p, rows in samples.items()})


def summary(rows):
    out = dict(status=Counter(r['alt_status'] for r in rows))
    for side in ('us', 'them'):
        out[side] = {k: estimate([r[side][k] for r in rows]) for k in ('lost','broken','supply')}
        out[side].update(active=estimate([sum(r[side]['active'].values()) for r in rows]),
                         arrivals=Counter(str(r[side]['arrived']) for r in rows),
                         targets=Counter(r[side]['target'] for r in rows))
    return out


def case(human, allied, rival, tapes, variant):
    rows = [replay(human, allied, rival, tape, variant) for tape in tapes]
    states = defaultdict(list)
    for row in rows:
        states['all'].append(row)
        states[row['visible'] or '-'].append(row)
        if row['clean_pair']:
            states['clean'].append(row)
            states['clean_'+row['visible']].append(row)
    groups, blocked = {}, {}
    for s, g in states.items():
        samples = {p: [r['plans'][p] for r in g] for p in POLICIES}
        groups[s] = compare(samples)
        if s.startswith('clean_'):
            blocked[s[6:]] = compare({p: v for p, v in samples.items() if v[0]['us']['target'] != 'B'})
    return dict(human=SEATS[human], allied=allied, rival=rival, groups=groups, no_bridge=blocked,
                ties=sum(r['tied'] for r in rows),
                opening=Counter(str(len(r['plans']['first']['inspections'][0])) for r in rows),
                ledger={p: summary([r['plans'][p] for r in rows]) for p in POLICIES})


def screen(seed, variant, n=500):
    require(variant in VARIANTS, 'bad variant')
    tapes = [draw(seed+i) for i in range(n)]
    return dict(seed=seed, variant=variant, tapes=n,
                cases=[case(h, allied, rival, tapes, variant)
                       for h, allied, rival in product((0, 1), ('S', 'SB'), 'SB')])
