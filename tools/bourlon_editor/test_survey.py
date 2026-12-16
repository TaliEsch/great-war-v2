"""Inert checks on matching schema and W14 inboard links, not editor results."""
import unittest
import numpy as np
from survey import survey, KIT, WORK, ROLES, GOALS, starts
from bundle import objects, ET, nearest


class Anchors(unittest.TestCase):
    def test_sample(self):
        for layer,wanted in ROLES.items():
            doc = ET.parse(WORK/f'reference/PUB_20x25_MAP_01_00_{layer}.sob')
            selected = [k for k,v in objects(doc) if k in wanted]
            self.assertEqual(selected, list(wanted))

    def test_markers(self):
        for k in 'SN':
            self.assertEqual(nearest(KIT['points'][k]['xy'])[0][0],0)
        for k,xy in GOALS.items():
            self.assertEqual(list(xy), KIT['points'][k]['xy'])

    def test_clear(self):
        model = survey(np.zeros((838,683),bool),1)
        self.assertEqual(len(starts({})),10)
        for k in starts({}):
            self.assertEqual(list(model.xy[k]),KIT['points'][k]['xy'])
        for g in GOALS:
            self.assertEqual(len(model.solve(g,0,starts({}))),10)
            self.assertEqual(sum(v=='central' for v in starts({},g).values()),6 if g in 'AB' else 4)

    def test_pad(self):
        with self.assertRaisesRegex(ValueError,'claim not clear'):
            survey(np.ones((838,683),bool),0)
