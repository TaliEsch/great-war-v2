"""Small original fixtures; no launch or private inputs required."""
import unittest
from unittest.mock import patch
from PIL import Image
import numpy as np

import bundle
import survey
from verify import field


class Layers(unittest.TestCase):
    def test_axis_sign(self):
        a = np.zeros((377,306))
        a[86:96,145:155] = 1
        self.assertTrue(bundle.patch(a,-280,8600).all())
        self.assertFalse(bundle.patch(a,280,-8600).any())

    def test_independent_claims(self):
        docs = []
        for layer, names in bundle.ROLES.items():
            objects = [dict(name=k, type=k[:-4], xyz=[x,y,100], id=k) for k,(x,y) in names.items()]
            docs.append(dict(file=layer, sha256='fixture', objects=objects))
        for case, (blocked, _) in survey.CASES.items():
            data = survey.layers(docs,case)
            self.assertEqual(3, sum('objective' in n for n in data['nodes']))
            self.assertEqual(10, sum('spawn' in n for n in data['nodes']) + len(data['inactive']))
            self.assertTrue(all('offset' not in n for n in data['nodes']))
            for goal, *_ in field.CLAIMS:
                paths = sum(goal in (e['a'],e['b']) for e in data['edges'])
                self.assertEqual(paths, 0 if goal == blocked else 4)
        docs[0]['objects'][0]['xyz'][0] *= -1
        with self.assertRaisesRegex(ValueError, 'drift'):
            survey.layers(docs,'opening')

    def test_control_screen(self):
        im = Image.new('RGB',(1600,1600))
        for x,y in [(739,842),(1395,842)]:
            im.paste('blue',(x,y,x+2,y+2))
        for x,y in [(1056,502),(1079,813),(1067,1178)]:
            im.paste((0,122,0),(x,y,x+2,y+2))
        with patch('bundle.Image.open',return_value=im):
            bundle.alignment('synthetic')
            im.paste('black',(1060,1170,1080,1189))
            with self.assertRaisesRegex(ValueError, 'not visible'):
                bundle.alignment('synthetic')

    def test_cut_and_access(self):
        im = Image.new('RGB',(1600,1050))
        a = np.zeros((385,312,3), dtype='uint8')
        a[:] = (188,0,188)
        a[14:-14,14:-14] = (18,52,86)
        a[26:-26,26:-26] = (0,255,0)
        a[240:272,140:173] = (2,232,148)
        a[323:371,135:171] = (2,232,148)
        im.paste(Image.fromarray(a),(101,369))
        with patch('bundle.Image.open',return_value=im):
            z = field.encode(field.relief())
            bundle.movement('synthetic',z)
            im.paste((0,255,0),(230,738,285,740))
            with self.assertRaisesRegex(ValueError, 'cut'):
                bundle.movement('synthetic',z)
            im.paste((0,255,0),(116,460,125,475))
            with self.assertRaisesRegex(ValueError, 'magnet'):
                bundle.movement('synthetic',z)


if __name__ == '__main__':
    unittest.main()
