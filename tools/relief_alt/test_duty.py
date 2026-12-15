from itertools import product
import unittest

from tools.relief.oracle import POINTS, evaluate
from tools.relief_alt.duty import duty, score
from tools.relief_alt.traces import traces


class History(unittest.TestCase):
    def test_labels(self):
        for r in traces()['cases']:
            args = (r['human'], r['initial'], r['events'])
            with self.subTest(r['name']):
                if r['accessible']:
                    self.assertEqual(duty(*args), r['expect'])
                else:
                    with self.assertRaises(ValueError):
                        duty(*args, accessible=False)

    def test_discriminate(self):
        pair = [r for r in traces()['cases'] if r['name'] in ('one-link', 'blink')]
        self.assertEqual([evaluate(1, r['initial'], r['events'])['final'] for r in pair], ['SV']*2)
        self.assertEqual([duty(1, r['initial'], r['events'])['alt'] for r in pair], [1, 0])

    def test_masks(self):
        # Independent binary algebra, no callbacks or W8 computed score.
        for human, start, a, m, b in product((0, 1), (1, 5), range(8), range(8), range(8)):
            initial = {p: int(not (start >> i & 1)) for i, p in enumerate(POINTS)}
            events = []
            for t, mask in [(119, a), (150, m), (239, b)]:
                events.extend((t, p, human if mask >> i & 1 else 1-human) for i, p in enumerate(POINTS))
                if t == 119:
                    events.append((120, 'check', 1))
            events.extend([(240, 'check', 2), (240, 'window', None)])
            away = start if human else 7 ^ start
            expect = bool((a & m & b) and (b & away) and b.bit_count() >= 2)
            self.assertEqual(duty(human, initial, events)['alt'], expect)

    def test_interior_tie(self):
        initial = dict(S=0, V=1, B=1)
        changes = [(240, 'S', 1), (240, 'S', 0)]
        for order in (False, True):
            r = score(1, initial, changes, 270, order)
            self.assertEqual(r['alt'], 0)
            self.assertTrue(r['alt_tie'])

    def test_bad(self):
        initial = dict(S=0, V=1, B=1)
        for events in [[(120, 'check', 1)], [(250, 'window', None)],
                       [(0, 'S', None), (10, 'end', None)], [(10, 'S', 3), (10, 'end', None)]]:
            with self.assertRaises(ValueError):
                duty(1, initial, events)
        with self.assertRaises(ValueError):
            duty(1, initial, [(10, 'end', None)], observed=False)
