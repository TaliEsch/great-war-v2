import unittest
import numpy as np
from tools.twwf.screen import GREEN, BLUE, rectangles, rim


class Evidence(unittest.TestCase):
    def setUp(self):
        self.base=np.full((385,312,3),GREEN,dtype='uint8')
        self.after=self.base.copy()
        self.boxes=[(120,115,150,158),(177,115,200,158)]
        self.colors=[(37,235,140),(168,15,237)]
        for (l,t,r,b),rgb in zip(self.boxes,self.colors):
            self.after[t:b,l:r]=rgb

    def compare(self):
        return rectangles(self.base,self.after,self.boxes,self.colors)

    def test_unknown(self):
        for x,y,rgb in [(161,191,(25,220,35)),(130,130,GREEN),(120,115,BLUE),
                        (130,130,self.colors[1]),(120,115,GREEN),(135,126,(19,245,70))]:
            with self.subTest(x=x,y=y,rgb=rgb):
                old=self.after[y,x].copy()
                self.after[y,x]=rgb
                with self.assertRaises(ValueError): self.compare()
                self.after[y,x]=old

    def test_border(self):
        self.after[115,121]=(19,245,70)
        solid,full=self.compare()
        self.assertEqual(full.sum()-solid.sum(),1)
        inside=full.copy()
        inside[:118]=inside[155:]=False
        for x in [120,150,177,200]: inside[:,x-3:x+3]=False
        rim(solid,inside,2)
        with self.assertRaises(ValueError): rim(solid,inside,4)
        inside[116,132]=True
        with self.assertRaises(ValueError): rim(solid,inside,2)

    def test_seams(self):
        from tools.fields.bourlon_sparse import clearances as check
        a=np.zeros((385,312),bool)
        self.assertEqual(check(a).shape, (838,683))
        for x,y in [(156,190),(177,190),(128,191),(81,151),(96,210),(207,190),(155,36)]:
            a[y,x]=True
            with self.subTest(x=x,y=y), self.assertRaises(ValueError): check(a)
            a[y,x]=False

    def test_root(self):
        from pathlib import Path
        import tempfile
        from unittest.mock import patch
        from tools.twwf import screen
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            for name in ('work','archive'):
                folder = root/name/'runs/tag'
                folder.mkdir(mode=0o700,parents=True)
                (root/name).chmod(0o700)
                image = folder/'view.png'
                image.touch(mode=0o600)
                args = [] if name=='work' else ['--root',str(root/name)]
                with (patch.object(screen,'ROOT',root),patch.object(screen,'overview') as view,
                      patch('sys.argv',['screen',*args,'tag/view'])):
                    screen.main()
                    view.assert_called_once_with(image)
                    image.unlink()
                    image.symlink_to(root)
                    with self.assertRaises(ValueError):
                        screen.main()
