import unittest
from clearance import layout, setback, distances, WORK


class Setbacks(unittest.TestCase):
    def test_runs(self):
        basic, depth = [set(layout(s)) for s in (False,True)]
        self.assertEqual((len(basic), len(depth)), (12,32))
        self.assertTrue(basic < depth)
        self.assertIn(((-4300,8420),(-5260,10020)), basic)
        self.assertIn(((7220,5220),(8180,3620)), depth-basic)

    def test_distance(self):
        a,b = (0,0),(12,16)
        for p,d in [((2,11),5), ((-3,-4),5), ((12,17),1), (b,0)]:
            self.assertAlmostEqual(setback(p,a,b),d)
            self.assertAlmostEqual(setback(p,b,a),d)

    def test_sites(self):
        root = WORK/'original/maps'
        for point, role in [((8180,420),'command'), ((-280,8600),'claim'),
                            ((-11920,-9220),'reserve'), ((-4860,-5250),'lane'),
                            ((5420,5300),'route'), ((0,-6200),'cut')]:
            self.assertEqual(distances(root,point)[role],0)
