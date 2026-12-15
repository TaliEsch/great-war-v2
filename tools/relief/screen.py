"""Paired estimates across all tapes and again by visible state."""
from collections import Counter, defaultdict
from itertools import combinations, product

from tools.sim.data import SEATS, integer, require
from tools.sim.experiment import estimate, rate
from tools.sim.paired import contrast

from .model import JOBS, PLANS, VARIANTS, draw, play


def compare(rows):
    # Adapt scalar fields only: W4's d1/d2 slots are paired *binary* contrasts,
    # not its duty evaluator. Supply own loss and home/away counts separately.
    samples = {p: [dict(r['plans'][p], d1=r['plans'][p]['both'], d2=r['plans'][p]['d3'],
                        d1_tie=r['plans'][p]['both_tie'], d2_tie=r['plans'][p]['d3_tie'])
                   for r in rows] for p in PLANS}
    diffs = []
    for a, b in combinations(PLANS, 2):
        d = contrast(samples, a, b)
        d['both'], d['d3'] = d.pop('d1'), d.pop('d2')
        d['reversals'] = [s.replace('d1','both').replace('d2','d3') for s in d['reversals']]
        diffs.append(d)
    winners = {}
    for job in JOBS:
        prefs = [d[job]['preferred'] for d in diffs]
        winners[job] = next((p for p in PLANS if prefs.count(p) == 2), 'unclear')
    # Outcomes possible under zero, one, two or all three legal commitments.
    # Descriptive only: never condition decisions or contrasts on this count.
    scope = {job: Counter(sum(r['plans'][p][job] for p in PLANS) for r in rows) for job in JOBS}
    return dict(n=len(rows), winners=winners, contrasts=diffs,
                scope={job: [counts[i] for i in range(4)] for job, counts in scope.items()},
                successes={p: {job: sum(r[job] for r in group) for job in JOBS}
                           for p, group in samples.items()})


def summarize(rows):
    result = {job: rate([r[job] for r in rows]) for job in JOBS}
    for side in ('us', 'them'):
        result[side] = {k: estimate([r[side][k] for r in rows])
                        for k in ('lost', 'broken', 'supply', 'arrived')}
        result[side]['targets'] = Counter(r[side]['target'] for r in rows)
        result[side]['active_end'] = estimate([sum(r[side]['active'].values()) for r in rows])
    denom = result['them']['lost']['mean']
    result.update(loss_ratio=result['us']['lost']['mean']/denom if denom else None,
                  flips=estimate([len(r['changes']) for r in rows]),
                  both_ties=sum(r['both_tie'] for r in rows), d3_ties=sum(r['d3_tie'] for r in rows),
                  statuses=Counter(r['status'] for r in rows), first_tape=rows[0])
    return result


def screen(seed=271828, trials=500, variant='base'):
    integer(seed, 0, 2**63-1)
    integer(trials, 1, 500)
    require(variant in VARIANTS, 'unsupported variant')
    tapes = [draw(seed+i) for i in range(trials)]
    cases = []
    for human, allied, rival in product((0, 1), ('S', 'SB'), ('S', 'B')):
        rows = [play(human, allied, rival, t, variant) for t in tapes]
        states = defaultdict(list)
        clean = [r for r in rows if r['clean_pair']]
        for row in rows:
            states[row['visible'] or '-'].append(row)
        clear_states = defaultdict(list)
        for r in clean:
            clear_states[r['visible']].append(r)
        cases.append(dict(human=SEATS[human], allied=allied, rival=rival,
                          all=compare(rows), clean=compare(clean) if clean else None,
                          clean_visible={s: compare(g) for s, g in sorted(clear_states.items())},
                          tied=sum(r['tied'] for r in rows),
                          first_count=Counter(str(len(r['plans']['first']['inspections'][0])) for r in rows),
                          visible={s: compare(group) for s, group in sorted(states.items())},
                          plans={p: summarize([r['plans'][p] for r in rows]) for p in PLANS}))
    return dict(seed=seed, variant=variant, tapes=trials, histories=trials*len(cases)*len(PLANS),
                cases=cases)
