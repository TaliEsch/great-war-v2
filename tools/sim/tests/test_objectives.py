"""W4 invented fixtures only. These are never live observations."""
from pathlib import Path
import unittest
from unittest.mock import patch

from tools.sim.calibration import calibrate, check_short, score_short
from tools.sim.data import document, synthetic
from tools.sim.objectives import score


FIX = document(Path(__file__).with_name('ownership.json'))
POINTS = FIX['initial']


class Trace(unittest.TestCase):
    def test_replays(self):
        for case in FIX['cases']:
            for order, key in [('timer','expect'), ('event','event_first')]:
                with self.subTest(id=case['id'], order=order):
                    row = score(POINTS, case['events'], case.get('end', 240),
                                early=case.get('early', False), order=order)
                    want = case.get(key, case['expect'])
                    self.assertEqual({k: row[k] for k in want}, want)

    def test_overlap_tie_and_requirements(self):
        self.assertIsNone(score({'J':'us'}, [], 240)['d1'])
        self.assertIsNone(score({'J':'us','X':'them'}, [], 240)['d2'])
        self.assertEqual(score(POINTS, [], 179)['d2_status'], 'not_observed')
        events = [[60,'H','them'],[180,'J','them'],[180,'X','us']]
        self.assertTrue(score(POINTS, events, 240)['d2_tie']) # mixed callback order matters
        with self.assertRaises(ValueError):
            score(POINTS, [], 240, observed=False)
        for seq in [[[30,'H',None]], [[50,'H','them'],[49,'H','us']], [[241,'H','us']], [[5,'Z','them']]]:
            with self.assertRaises(ValueError):
                score(POINTS, seq, 240)


class HeldOut(unittest.TestCase):
    # A hand-labelled score sentinel independent of the predictor. No game origin or AR fit.
    row = dict(id='invented', evidence='arithmetic-only', split='test', attacker='central',
               setup='fresh-basic-point', pressure='light', objective='X', end=120, hold=60,
               arrivals={'attacker':'none','defender':35}, changes=[[10, True],[75, False]])

    def test_sentinel_and_abstentions(self):
        with self.assertRaises(ValueError):
            calibrate(synthetic(), FIX, 0, 100)
        with patch('tools.sim.calibration.battle', return_value=dict(control=1, consolidation=0, longest=30)):
            result = score_short(synthetic(), [self.row], 10, 100)
        self.assertEqual(result['longest_seconds_mae']['mean'], 35)
        for job in ['control', 'consolidation']:
            self.assertEqual(result['class_error'][job]['rate'], 1)
        for bad in [dict(split='fit'), dict(changes=None), dict(changes=[[40,None]]),
                    dict(arrivals={'attacker':None, 'defender':35}), dict(arrivals={'attacker':6,'defender':35})]:
            with self.assertRaises(ValueError):
                check_short(dict(self.row, **bad))
