import unittest
from PIL import Image
import numpy as np
from . import check, frame


class Geometry(unittest.TestCase):
    def test_distinct_overlays(self):
        for rgb, name in [((99,194,126),"west"), ((251,253,146),"station"),
                          ((198,171,90),"bridge"), ((235,78,97),frame.VILLAGE),
                          ((109,238,236),frame.HOME), ((0,0,0),frame.CLEAR)]:
            self.assertEqual(frame.colour(rgb), name)

    def test_projected_overlap(self):
        box = (153,188,153,188)
        for a,b,total in [((-200,0),(200,0),27320/306), ((50,100),(50,-100),33520/377),
                          ((10,10),(20,10),10), ((-10,5),(-10,100),0), ((0,200),(90,200),0)]:
            self.assertAlmostEqual(check.overlap(a,b,box),total)
            self.assertAlmostEqual(check.overlap(b,a,box),total)

    def test_margin_and_movement(self):
        mask = np.zeros((377,306,3),dtype=np.uint8)
        clear = np.ones((385,312),dtype=bool)
        mask[174:177,227:262] = frame.HOME
        self.assertEqual(check.sites(mask,clear),[(True,False)]*4)
        mask[173,227:262] = frame.HOME
        self.assertEqual(check.sites(mask,clear),[(True,True)]*4)
        check.sample(clear,8660,1220,0)[:] = False
        self.assertEqual(check.sites(mask,clear),[(True,True)]*2+[(False,False),(True,True)])

    def test_no_unrelated_deltas(self):
        panel = Image.new('RGB',(306,377))
        for x,y in [(0,0),(305,376),(230,174)]:
            other = panel.copy()
            other.putpixel((x,y),frame.HOME)
            with self.assertRaisesRegex(ValueError,'delta'):
                frame.same(other,panel)

    def test_unregistered(self):
        im = Image.new('RGB',(1600,1600))
        ref = im.crop(frame.PANEL)
        with self.assertRaisesRegex(ValueError,'not selected'):
            frame.fit(im,ref,True)
        with self.assertRaisesRegex(ValueError,'silhouette'):
            frame.fit(im,ref)
        im.paste('green',(585,810,1546,850))
        with self.assertRaisesRegex(ValueError,'anchor'):
            frame.fit(im,ref)
