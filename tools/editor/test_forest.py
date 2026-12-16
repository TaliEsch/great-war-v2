"""Only use temporary originals and artificial colour chips here."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import forest


class Forest(unittest.TestCase):
    def test_scratch(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder).resolve()
            src = root/'map.ted'
            src.write_bytes(b'terrain')
            sha = forest.digest(src.read_bytes())
            rows = [dict(source=str(src), sha256=sha)]
            with patch.object(forest,'visual_files',return_value=rows), patch.object(forest,'PRIVATE',root), patch.object(forest,'TED',sha):
                copy = forest.scratch(True)/src.name
                self.assertFalse(src.samefile(copy))
                self.assertEqual(copy.read_bytes(),src.read_bytes())
                with self.assertRaises(FileExistsError):
                    forest.scratch(True)
                forest.scratch()
                copy.write_bytes(b'changed')
                with self.assertRaisesRegex(ValueError,'unreviewed source'):
                    forest.scratch()
                copy.unlink()
                copy.hardlink_to(src)
                with self.assertRaisesRegex(ValueError,'unreviewed source'):
                    forest.scratch()

    def test_separate_patches(self):
        import numpy as np
        base = np.zeros((14,28,3),dtype=np.uint8)
        changed = base.copy()
        boxes = [(3,3,11,11),(16,3,24,11)]
        color = (0,0,255)
        def masks():
            return forest.paired(base,changed,color,boxes)
        changed[3:11,3:11] = color
        with self.assertRaisesRegex(ValueError,'incomplete'):
            masks()
        changed[4:11,16:24] = color
        self.assertEqual(masks().sum(),120)
        changed[5,20] = 0
        with self.assertRaisesRegex(ValueError,'incomplete'):
            masks()
        changed[5,20] = (0,255,0)
        with self.assertRaisesRegex(ValueError,'colour'):
            masks()
        changed[5,20] = color
        changed[7,9:18] = color
        with self.assertRaisesRegex(ValueError,'outside'):
            masks()

    def test_no_holes_in_outer_rim(self):
        import numpy as np
        outer = np.zeros((20,20), dtype=bool)
        outer[3:17,3:17] = True
        inset = np.zeros_like(outer)
        inset[6:14,6:14] = True
        forest.border(outer, inset, 3)
        for x,y in [(3,3), (10,10), (16,5)]:
            bad = outer.copy()
            bad[y,x] = False
            with self.assertRaisesRegex(ValueError,'outer movement'):
                forest.border(bad, inset, 3)
        with self.assertRaisesRegex(ValueError,'outer movement'):
            forest.border(outer, inset, 4)

    def test_uncredited_fringe(self):
        import numpy as np
        clear = np.zeros((14,28,3),dtype=np.uint8)
        clear[:,:,1] = 255
        painted = clear.copy()
        boxes = [(3,3,11,11),(16,3,24,11)]
        for l,t,r,b in boxes:
            painted[t:b,l:r] = (0,0,255)
        def mask():
            return forest.movement(clear,painted,boxes)
        painted[3,4] = (0,140,115)
        self.assertEqual(mask().sum(),127)
        painted[3,4] = (5,140,110)
        with self.assertRaisesRegex(ValueError,'blend'):
            mask()
        painted[3,4] = (0,0,255)
        painted[6,6] = (0,225,30)
        with self.assertRaisesRegex(ValueError,'incomplete'):
            mask()
        painted[6,6] = (0,0,255)
        painted[8,13] = (0,225,30)
        with self.assertRaisesRegex(ValueError,'outside'):
            mask()
        painted[8,13] = (0,255,0)
        clear[5,5] = (0,200,0)
        with self.assertRaisesRegex(ValueError,'clear ground'):
            mask()

    def test_save_as(self):
        from crossing import TITLE
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root/(TITLE+'.ted')).write_bytes(b'terrain')
            for layer in ('SHARED','ALLIED_CTRL','FOREST'):
                for suffix in ('sob','cpd','gpd'):
                    p = root/f'{TITLE}_{layer}.{suffix}'
                    p.write_bytes(p.name.encode())
            self.assertEqual(len(forest.exclusive_layer(root)),3)
            extra = root/'another'
            extra.touch()
            with self.assertRaisesRegex(ValueError,'outputs'):
                forest.exclusive_layer(root)
            extra.unlink()
            obj = root/(TITLE+'_FOREST.sob')
            obj.write_bytes(obj.read_bytes()+b'new object')
            with self.assertRaisesRegex(ValueError,'XML'):
                forest.exclusive_layer(root)
