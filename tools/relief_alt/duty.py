"""W8 ordered format. Keep a mark AND finish with a majority including away ground."""
from itertools import product

from tools.relief.oracle import POINTS, CHECKS, evaluate, held
from tools.sim.data import require


def duty(human, initial, events, *, observed=True, accessible=True):
    require(accessible is True, 'unverified access')
    evaluate(human, initial, events, observed=observed)  # schema, order and completeness
    owners = initial.copy()
    marks = None
    for t, key, value in events:
        if key in tuple(POINTS):
            owners[key] = value
            if marks is not None and value != human:
                marks.discard(key)
        elif key == 'check':
            ours = held(owners, human)
            if value == 1:
                marks = set(ours)
            else:
                if len(ours) < 2:
                    status = 'no majority'
                elif not any(initial[p] != human for p in ours):
                    status = 'home only'
                else:
                    status = 'complete'
                return dict(alt=int(status == 'complete'), status=status, at=t)
        else:
            status = 'unassessed' if key == 'end' else 'not observed'
            return dict(alt=None, status=status, at=t)
        if marks == set():
            return dict(alt=0, status='no foothold', at=t)
    raise ValueError('missing cutoff')


def score(human, initial, changes, end, event_first=False):
    """Preserve capture order but score every insertion of the two timers."""
    positions = [range(sum(t < due for t, _, _ in changes),
                       sum(t <= due for t, _, _ in changes)+1) for due in CHECKS]
    results = []
    for i, j in product(*positions):
        events = list(changes)
        events.insert(j, (240, 'check', 2))
        events.insert(i, (120, 'check', 1))
        events.append((end, 'window', None))
        results.append(duty(human, initial, events))
    verdict = results[-1 if event_first else 0]
    return dict(alt=verdict['alt'], alt_status=verdict['status'],
                alt_tie=len({r['alt'] for r in results}) > 1)
