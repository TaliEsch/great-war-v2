import unittest

from tools.relief.oracle import evaluate, window
from tools.relief.traces import exhaustive, traces


class Oracle(unittest.TestCase):
    def setUp(self):
        self.start = dict(S=0, V=0, B=1)

    def test_lead_control(self):
        for h in (0, 1):
            self.assertEqual(exhaustive(h), 67)

    def test_replay(self):
        rows = {r['name']: r['expect'] for r in traces()['cases']}
        self.assertEqual([r['d3'] for r in rows.values()], [0,1,0,1,0,1,1,0,None,None,1])
        self.assertEqual(rows['blink']['at'], 131)
        self.assertEqual(rows['blink']['both'], 1)
        self.assertEqual(rows['early-gift']['final'], 'SV')
        self.assertEqual(rows['early-gift']['status'], 'unassessed')
        self.assertEqual(rows['via-village']['witnesses'], ['SV>VB'])
        self.assertEqual(rows['too-late']['status'], 'no new pair')
        self.assertEqual(rows['between']['final'], 'SV')
        self.assertEqual(rows['timer-first']['status'], 'fewer than two')

    def test_partial_order(self):
        # Neither batch endpoint succeeds; an intervening timer can.
        changes = [(240, 'B', 0), (240, 'B', 1)]
        for order in ('timer', 'event'):
            r = window(0, self.start, changes, 270, order)
            self.assertEqual((r['d3'], r['d3_tie'], r['both_tie']), (0, True, False))
        changes = [(120, 'V', 1), (140, 'B', 0)]
        self.assertEqual(window(0, self.start, changes, 270)['d3'], 1)
        self.assertEqual(window(0, self.start, changes, 270, 'event')['d3'], 0)

    def test_window_vs_end(self):
        for mode, text in [('end', 'unassessed'), ('window', 'not observed')]:
            self.assertEqual(evaluate(0, self.start, [(110, mode, None)])['status'], text)
        r = evaluate(1, self.start, [(120, 'check', 1), (130, 'end', None)])
        self.assertEqual((r['d3'], r['both'], r['at']), (0,0,120))

    def test_abstain(self):
        end = [(60, 'end', None)]
        for start in (dict(S=1,V=1,B=1), dict(S=0,V=1), dict(S=0,V=1,B=2)):
            with self.assertRaises(ValueError):
                evaluate(0, start, end)
        for events in ([], [(61,'S',1)]+end, [(1,'B',None)]+end, [(1,'?',0)]+end,
                       [(120,'window',None)], [(240,'end',None)], [(120,'check',2)]+end,
                       [(1,'window',None),(2,'B',0)], [(float('nan'),'end',None)]):
            with self.assertRaises(ValueError):
                evaluate(0, self.start, events)
        with self.assertRaises(ValueError):
            evaluate(0, self.start, end, observed=False)
