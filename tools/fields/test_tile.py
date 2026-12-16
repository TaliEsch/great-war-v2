from io import BytesIO
import unittest

from PIL import Image

from .tile import WAIST, BOURLON, briefing, positions, project, tile


class Diagram(unittest.TestCase):
    def test_art(self):
        for stem in (WAIST,BOURLON):
            title,desc=briefing(stem)
            self.assertTrue(title.startswith('V2 | '))
            self.assertIn('Optional layout: eight basic trenches.',desc)
            self.assertLess(len(desc),280)
            anchors=positions(stem)
            raw=tile(stem,anchors)
            self.assertEqual(raw,tile(stem,anchors))
            with Image.open(BytesIO(raw)) as im:
                self.assertEqual((im.format,im.size,im.mode),('JPEG',(600,429),'RGB'))
                self.assertFalse(im.info.get('progressive'))
                for key in 'ABXY':
                    x,y=project(anchors[key])
                    r,g,b=im.getpixel((x//2,y//2))
                    self.assertGreater(min(r,g,b),180)
            anchors['A']=anchors['B']
            with self.assertRaisesRegex(ValueError,'diagram differs'):
                tile(stem,anchors)
