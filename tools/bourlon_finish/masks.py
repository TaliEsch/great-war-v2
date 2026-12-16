"""Whole-frame editor overview checks. Coordinates relative to (101,369)."""
import numpy as np
from PIL import Image

GREEN = (0,255,0)
BLUE = (0,0,255)


def need(ok, why):
    if not ok:
        raise ValueError(why)


def overview(path):
    with Image.open(path) as im:
        need(im.mode=='RGB' and im.size==(1600,1600), 'expected private tall RGB')
        return np.asarray(im.crop((101,369,413,754)))


def delta(before, after):
    need(before.shape == after.shape == (385,312,3), 'wrong frame')
    return (before != after).any(axis=-1)


def runs(before, after):
    """Exploration: print separate non-touching spans and dominant colours."""
    changed=delta(before,after)
    print('changed', changed.sum())
    def spans(mask):
        p=np.pad(mask,(1,1))
        return np.flatnonzero(p[1:]!=p[:-1]).reshape(-1,2)
    for t,b in spans(changed.any(axis=1)):
        for l,r in spans(changed[t:b].any(axis=0)):
            region=after[t:b,l:r][changed[t:b,l:r]]
            colors,ns=np.unique(region,axis=0,return_counts=True)
            print((int(l),int(t),int(r),int(b)),len(region),'of',(b-t)*(r-l),
                  [(colors[k].tolist(),int(ns[k])) for k in ns.argsort()[::-1][:5]])


def rectangles(before, after, boxes, colors):
    """Full changed footprint + exact solid cores. No unknown fringe pixels.

    Like tools/editor/forest.py but with fixed calibrated half-open GUI boxes,
    no slack, including a veto on an isolated cursor mark anywhere in-frame.
    """
    changed=delta(before,after)
    need((before[changed]==GREEN).all(),'not originally clear')
    full=np.zeros_like(changed)
    solid=np.zeros_like(changed)
    for (l,t,r,b),rgb in zip(boxes,colors,strict=True):
        need(0<l<r<312 and 0<t<b<385 and min(r-l,b-t)>=8,'bad extent')
        need(not full[t-1:b+1,l-1:r+1].any(),'touching stands')
        region=after[t:b,l:r]
        exact=(region==rgb).all(axis=2)
        need(exact[1:-1,1:-1].all(),'hole in solid core')
        edge=region[~exact].astype(float)-GREEN
        direction=np.subtract(rgb,GREEN,dtype=float)
        need((direction!=0).any(),'clear as paint')
        weight=(edge @ direction)/(direction @ direction)
        need(((weight>0)&(weight<1)).all() and
             (abs(edge-weight[:,None]*direction)<=1).all(),'unexpected edge colour')
        full[t:b,l:r]=True
        solid[t:b,l:r]=exact
    need(np.array_equal(full,changed),'missing or excess change')
    return solid,full


def rim(solid, brush, margin):
    need(brush.dtype==solid.dtype==bool and brush.shape==solid.shape and
         margin>0 and brush.any(),'invalid masks')
    h,w=brush.shape
    padded=np.pad(solid,margin)
    for j in range(2*margin+1):
        for i in range(2*margin+1):
            need(padded[j:j+h,i:i+w][brush].all(),'insufficient inset')


if __name__=='__main__':
    import sys
    from pathlib import Path
    root=Path(__file__).resolve().parent/'private/work'
    base,*stages=[root/'runs'/(p+'.png') for p in sys.argv[1:]]
    a=overview(base)
    for s in stages:
        print(s.relative_to(root))
        runs(a,overview(s))
