import unittest

import numpy as np

from . import survey as s


class SavedPlacement(unittest.TestCase):
    def setUp(self):
        self.stem=s.BOURLON
        self.marks=s.positions(self.stem)
        self.xy={k:dict(xy=list(xy)) for k,xy in self.marks.items()}
        self.magnets=list(s.approaches(self.stem))
        for i,(role,start,end) in enumerate(self.magnets):
            self.xy[f'M{i:03}']=dict(xy=list(start))
        self.parents={k:[v+75 for v in a['xy']] for k,a in self.xy.items() if k not in ('S','N')}
        self.grid=np.zeros((1600,1600,3),np.uint8)
        for key,(x,y) in self.marks.items():
            i,j=round(1067+.03796*x),round(828-.03796*y)
            self.grid[j-1:j+2,i-1:i+2]=(0,0,255) if key in ('S','N') else (0,122,0)
        self.regions=np.zeros((377,306,3),np.uint8)
        self.moves=np.zeros((385,312,3),np.uint8)
        self.moves[:]=s.CLEAR
        # Independent synthetic map, with play bands and straight sector edges.
        for a in (self.regions,self.moves):
            h,w=a.shape[:2]
            x,y=np.meshgrid(np.linspace(-13660,13660,w),np.linspace(16760,-16760,h))
            if a is self.regions:
                for k,(_,l,b,r,t) in s.plan('saddles')['regions'].items():
                    a[(x>l)&(x<r)&(y>b)&(y<t)]=s.REGION[k]
            else:
                a[(abs(x)>11400)|(abs(y)>14500)]=s.ZONE
        self.views=self.grid,self.regions,self.moves

    def run_check(self):
        return s.placements(self.stem,self.xy,self.parents,self.views)

    def test_full_and_partial(self):
        self.assertEqual(len(self.run_check()),5)
        self.grid[:]=0
        with self.assertRaisesRegex(ValueError,'not visible'):
            self.run_check()

    def test_broken_pairs(self):
        self.parents['A'][1]+=5
        with self.assertRaisesRegex(ValueError,'offset A'):
            self.run_check()
        self.parents['A'][1]-=5
        self.xy['M008']['xy'][0]+=1
        with self.assertRaisesRegex(ValueError,'magnet'):
            self.run_check()

    def test_joins(self):
        # Western A pair's front turns at (-9100,-2780).
        for a,kind in [(self.regions,'territory'),(self.moves,'movement')]:
            h,w=a.shape[:2]
            col,row=round((w-1)/2-9100*w/27320),round((h-1)/2+2780*h/33520)
            before=a[row,col].copy()
            a[row,col]=0
            with self.assertRaisesRegex(ValueError,kind+' A'):
                self.run_check()
            a[row,col]=before

    def test_moved_marker(self):
        self.xy['S']['xy'][0]+=1
        with self.assertRaisesRegex(ValueError,'placement S'):
            self.run_check()

    def test_waist(self):
        rows=list(s.approaches(s.WAIST))
        self.assertEqual(''.join(r[0] for r in rows),'SSSNNNABXY')
        self.assertEqual(len(set(r[1] for r in rows)),10)
