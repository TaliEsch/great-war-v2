"""Small JSON replay contract, all examples synthetic. Times in game seconds."""
from itertools import product

from .oracle import POINTS, evaluate


def traces():
    a, b = [120, 'check', 1], [240, 'check', 2]
    end = [250, 'end', None]
    gain, bridge = [119.875, 'V', 0], [239.875, 'B', 0]
    cases = {
        'hold-only': [gain, a, b, end],
        'all-first': [gain, [119.875, 'B', 0], a, [135, 'S', 1], b, end],
        'blink': [gain, a, [130, 'S', 2], [130, 'S', 0], [131, 'V', 1],
                  [132, 'V', 0], bridge, b, end],
        'via-village': [gain, a, [130, 'S', 1], [130, 'S', 0], bridge, bridge, b, end],
        'timer-first': [a, [120, 'V', 0], bridge, b, end],
        'event-first': [[120, 'V', 0], a, bridge, b, end],
        'between': [gain, a, [240, 'B', 0], b, [240, 'B', 1], end],
        'too-late': [gain, a, b, [240, 'B', 0], end],
        'early-gift': [gain, a, [239.875, 'end', None], [240, 'B', 0]],
        'end-first': [gain, a, bridge, [240, 'end', None]],
        'end-last': [gain, a, bridge, b, [240, 'end', None]],
    }
    rows = []
    for i, (name, events) in enumerate(cases.items()):
        human = i % 2
        initial = dict(S=human, V=1-human, B=1-human)
        ordered = [[t, k, 1-v if human and k in tuple(POINTS) and v < 2 else v]
                   for t, k, v in events]
        rows.append(dict(name=name, human=human, initial=initial, events=ordered,
                         expect=evaluate(human, initial, ordered)))
    return dict(schema=1, source='synthetic', cases=rows)


def exhaustive(human):
    """As in lead trial: initial S, then assign all three points at each step."""
    initial = dict(S=human, V=1-human, B=1-human)
    wins = 0
    for masks in product(range(8), repeat=3):
        events = []
        for mask, t in zip(masks, (0, 120, 239.875)):
            events.extend((t, p, human if mask & (1 << i) else 1-human)
                          for i, p in enumerate(POINTS))
            if t == 0:
                events.append((120, 'check', 1))
        events.extend([(240, 'check', 2), (240, 'window', None)])
        wins += evaluate(human, initial, events)['d3']
    return wins
