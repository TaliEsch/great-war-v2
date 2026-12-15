"""Inert; no work tree, editor, prefix or game needed."""
import unittest

import numpy as np

from .paint import colors, preview
from .seed import CTRL, D, ROLES, SHARED, STARTS, lattice, zone


class TestField(unittest.TestCase):
    def test_lattice(self):
        self.assertEqual([zone(pt) for pt in STARTS], ['south','north'])
        self.assertTrue(all(lattice(*pt) for pt in STARTS))
        self.assertFalse(lattice(20,420))
        self.assertFalse(lattice(0,0))
        self.assertFalse(lattice(21,1220))

    def test_zones(self):
        self.assertEqual([zone(pt) for pt in ROLES[CTRL].values()],
                         ['south','north','A','B','X','Y'])
        self.assertEqual(len(ROLES[SHARED]),10)
        for (region, target, exit_), pt in zip(D['exits'], ROLES[SHARED].values(), strict=True):
            self.assertEqual(tuple(target), pt)
            self.assertEqual(zone(exit_),region)
            self.assertEqual(zone(pt),region)
            self.assertEqual(zone([a+75 for a in pt]),region)

    def test_paint(self):
        field = np.asarray(colors())
        self.assertEqual(field.shape,(838,683,3))
        self.assertGreater(field[700:800,250:450].mean(),field[300:355,300:380].mean()+40)
        self.assertEqual(preview().size,(1024,1024))
