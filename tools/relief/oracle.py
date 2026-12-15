"""Ordered, complete ownership histories; independent explicit pair witnesses."""
from itertools import combinations, product

from tools.sim.data import fields, integer, number, require

POINTS = 'SVB'
CHECKS = (120, 240)


def held(owners, human):
    return ''.join(p for p in POINTS if owners[p] == human)


def evaluate(human, initial, events, *, observed=True):
    """Explicit callback order. A check marker samples even if a verdict already stuck."""
    require(observed is True, 'incomplete observation')
    integer(human, 0, 1)
    fields(initial, 'S V B')
    require({integer(i, 0, 1) for i in initial.values()} == {0, 1}, 'invalid binding')
    require(isinstance(events, (list, tuple)) and 0 < len(events) <= 2000, 'bad events')
    owners = initial.copy()
    checks, lost, witnesses = [], set(), []
    verdict = at = stop = None
    t = 0
    for event in events:
        require(isinstance(event, (list, tuple)) and len(event) == 3, 'invalid row')
        sec, key, value = event
        t = number(sec, t, 3600)
        if key in tuple(POINTS):
            integer(value, 0, 2)  # 2 is observed neutral, never unknown
            if stop is not None:
                require(stop == 'end', 'change after observation window')
                continue  # settlement gift
            owners[key] = value
            if len(checks) == 1 and value != human:
                lost.add(key)
                if verdict is None and lost.issuperset(checks[0]):
                    verdict, at = 'no continuous link', t
        elif key == 'check':
            require(stop is None and integer(value, 1, 2) == len(checks)+1
                    and t == CHECKS[len(checks)], 'wrong inspection')
            checks.append(held(owners, human))
            if len(checks) == 1:
                if len(checks[0]) < 2:
                    verdict, at = 'fewer than two', t
            elif verdict is None:
                for first in combinations(checks[0], 2):
                    for last in combinations(checks[1], 2):
                        if first != last and (set(first) & set(last)) - lost:
                            witnesses.append(''.join(first) + '>' + ''.join(last))
                verdict, at = ('complete' if witnesses else 'no new pair'), t
        else:
            require(key in ('end', 'window') and value is None and stop is None, 'bad cutoff')
            require(len(checks) == 2 or t < CHECKS[len(checks)] or
                    (key == 'end' and t == CHECKS[len(checks)]), 'missing inspection')
            stop = key
            if verdict is None:
                verdict, at = ('unassessed' if stop == 'end' else 'not observed'), t
    require(stop is not None, 'no cutoff')
    both = 0 if any(len(c) < 2 for c in checks) else (1 if len(checks) == 2 else None)
    return dict(control=int(len(held(owners, human)) >= 2), final=held(owners, human),
                inspections=checks, both=both, witnesses=witnesses, status=verdict, at=at,
                d3=None if verdict in ('unassessed', 'not observed') else int(bool(witnesses)))


def window(human, initial, changes, end, order='timer'):
    """Full window. Preserve capture order; try every insertion of both timers at ties."""
    require(order in ('timer', 'event') and end >= CHECKS[-1], 'need both checks')
    positions = [range(sum(t < due for t, _, _ in changes),
                       sum(t <= due for t, _, _ in changes)+1) for due in CHECKS]
    outcomes = []
    for i, j in product(*positions):
        events = list(changes)
        events.insert(j, (240, 'check', 2))
        events.insert(i, (120, 'check', 1))
        events.append((end, 'window', None))
        outcomes.append(evaluate(human, initial, events))
    result = outcomes[0 if order == 'timer' else -1]
    for job in ('both', 'd3'):
        result[job+'_tie'] = len({r[job] for r in outcomes}) > 1
    return result
