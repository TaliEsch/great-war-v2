import unittest
import numpy as np
from tools.twwf.screen import extension, densest, fit_residual


class Changes(unittest.TestCase):
    def test_limits(self):
        a = np.zeros((385,312,3),np.uint8)
        a[368,14:298] = (18,52,86)
        a[369,14:298] = (15,88,71)
        a[370,14:298] = (0,255,0)
        a[368:371,298] = [(78,34,122),(76,57,112),(66,165,66)]
        b = a.copy()
        b[369:371] = a[368]
        extension(a,b)
        for y,x in [(370,14),(370,297),(370,298),(369,245),(240,155),(0,0)]:
            bad = b.copy()
            bad[y,x] = (0,255,0)
            with self.assertRaises(ValueError):
                extension(a,bad)

    def test_corners(self):
        a = np.zeros((60,80),bool)
        a[-20:,-20:] = True
        self.assertEqual(densest(a,20),400)
        self.assertEqual(densest(a.T[::-1],20),400)

    def test_residual_windows(self):
        g = np.zeros((22,1062),bool)
        b = g.copy()
        b[10:13,38:1021] = True
        g[7:10,37:40] = True
        fit_residual(g,b)
        g[7,40] = True
        with self.assertRaises(ValueError):
            fit_residual(g,b)
        g[7,40] = False
        b[10,50:55] = False
        with self.assertRaises(ValueError):
            fit_residual(g,b)
