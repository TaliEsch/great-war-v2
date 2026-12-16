import unittest
import numpy as np
from pockets import fits, turns, distance, AXES


class Pocket(unittest.TestCase):
    def setUp(self):
        self.home = np.ones((377,306),dtype=bool)
        self.clear = np.ones((385,312),dtype=bool)

    def test_end_choices(self):
        for axis in AXES:
            choices = turns(self.home,self.clear,(8180,420),axis)
            self.assertEqual(len(choices),5)
            self.assertIn(axis,choices)
            self.assertTrue(np.all(list(choices.values())))

    def test_seam_and_midpoint(self):
        def test():
            return fits(self.home,self.clear,(-940,1220),(980,1220))
        self.home[174,159] = False
        self.assertEqual(test(),(True,True,False))
        self.clear[178,156] = False
        self.assertEqual(test(),(False,False,False))

    def test_clamped_path(self):
        self.assertEqual(distance((1,2),(0,0),(2,0)),2)
        self.assertEqual(distance((5,4),(0,0),(2,0)),5)
