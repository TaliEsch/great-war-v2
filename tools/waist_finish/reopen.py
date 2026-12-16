"""W19 differential editor gates. Images are measures, not traversal proofs."""
import hashlib
import os
from pathlib import Path

import numpy as np

from .audit import WORK, bank, height, image, need, overview, same_movement, w
from .intake import private, sealed
from .paired import compare


def local(tag, recipe, edited):
    run = WORK/'runs'/tag
    private(run)
    script = Path(__file__).with_name(recipe+'.steps').read_text()
    need((run/'steps').read_text()==script, 'recipe changed')
    need('closing private session None' in (run/'console').read_text(), 'unfinished run')
    if edited:
        need((run/'source').read_text()=='sealed','wrong bind')
    for line in script.splitlines():
        if line.startswith('expect '):
            _, name, title = line.split(' ', 2)
            need(title in (run/(name+'.txt')).read_text(), line)
    return run


def extension(before, after):
    # Fixed full-width footprint, not an allowance for arbitrary changes at the edge.
    expected = before.copy()
    need((before[369,14:298]==(15,88,71)).all() and (before[370,14:298]==(0,255,0)).all(), 'unexpected lip')
    need((before[369:371,298]==[[76,57,112],[66,165,66]]).all(), 'unexpected corner')
    expected[369:371,14:299] = before[368,14:299]
    need((expected[368:371,14:298]==(18,52,86)).all() and
         (expected[368:371,298]==(78,34,122)).all(), 'blue reference')
    print('required delta', (before!=expected).any(2).sum())
    same_movement(after,expected)


def classify(a):
    r,g,b = a.astype(int).transpose(2,0,1)
    return (g>r+10)&(g>b+10), (b>g+5)&(b>r+7), (r>g+7)&(b>g+7)


def densest(mask, size):
    s = np.pad(mask.astype(int), ((1,0),(1,0))).cumsum(1).cumsum(0)
    return (s[size:,size:]+s[:-size,:-size]-s[size:,:-size]-s[:-size,size:]).max()


def magnified(before, after, names):
    for name in names:
        f,g = [image(run/(name+'.png')) for run in (before,after)]
        # Ground and Vehicle labels visually identified at corresponding
        # baseline before using those same UI pixels as post-edit anchors.
        label = (104,798,191,811)
        need(np.array_equal(w.panel(f,label), w.panel(g,label)), 'class selector changed')
        area = (536,390,1598,1000)
        prior = classify(w.panel(f,area))[0]
        green, blue, skirt = classify(w.panel(g,area))
        y = 700-area[1]
        print(name, 'green', prior.sum(), green.sum(), 'y700 green before/after, blue, skirt',
              prior[y].sum(), green[y].sum(), blue[y].sum(), skirt[y].sum(),
              'densest 5,20', densest(green,5),densest(green,20))
        need(prior[y].sum() >= 640 and green[y].sum() < 10, 'gap persists')
        need(densest(prior,20)==400 and densest(green,20)<100, 'substantial green patch')


def fit_residual(green, blue):
    # Measured exception windows for *this* view, not a traversal threshold.
    # Keep even single outliers outside the reported windows fatal.
    j,i = np.where(green)
    x,y = i+536,j+1428
    known = ((1063<=x)&(x<=1068)&(y<=1433) |
             (573<=x)&(x<=575)&(1435<=y)&(y<=1437) |
             (y==1441)&((x==611)|(x==646)|((1066<=x)&(x<=1072))|((1147<=x)&(x<=1149))) |
             (y==1442)&(1071<=x)&(x<=1072))
    need(known.all() and len(x)<=43, 'new residual in south')
    print('strict blue under former strip', *blue[10:13].sum(1))
    need(blue[10:13].sum(1).min()>=981, 'lost blue at south')


def fitted(before, after):
    for name in ('ground','vehicle'):
        f,g = [image(run/(name+'.png')) for run in (before,after)]
        label = (104,798,191,811)
        need(np.array_equal(w.panel(f,label), w.panel(g,label)), 'class selector changed')
        extension(w.panel(f,w.MOVE),w.panel(g,w.MOVE))
        # Independent approximate 11x11 windows, including likely glyphs.
        for p in (f,g):
            for x in (754,1067,1374):
                def count(i,j,k):
                    return classify(w.panel(p,(i-5,j-5,i+6,j+6)))[k].sum()
                hits = [count(x,1418,1), count(x+3,1415,1), count(x,1370,0), count(x,1360,0)]
                print(p.parent.name,name,x,'child/flag/patch/exit',*hits)
                need(min(hits)>105,'southern window drift')
        # Steady no-wheel top-down camera; inspect entire southern width.
        patch = (536,1428,1598,1450)
        old = classify(w.panel(f,patch))[0]
        new, blue, _ = classify(w.panel(g,patch))
        print(name,'green at south', old.sum(), new.sum(), 'affected cols',
              old.any(0).sum(),new.any(0).sum(), 'densest 3',densest(old,3),densest(new,3))
        need(old.any(0).sum()>950, 'baseline missing')
        fit_residual(new,blue)


def main():
    os.umask(0o077)
    w.MAPS = sealed()
    save = local('extend','extend',False)
    a,b,c = [w.panel(image(save/(s+'.png')),w.MOVE) for s in ['before','after','complete']]
    same_movement(a,w.panel(WORK/'runs/shared/movement.png',w.MOVE))
    extension(a,b)
    same_movement(c,b)
    for tag in ('ring','mesh','relief'):
        need((WORK/'runs'/tag/'source').read_text()=='sealed', 'wrong field')
    extension(w.panel(WORK/'runs/shared/movement.png',w.MOVE),
              w.panel(WORK/'runs/ring/movement.png',w.MOVE))
    height('relief')
    overview('mesh','ring',b)
    fitted(local('south','south',False),local('full','south',True))
    magnified(local('stripe','stripe',False),local('rim','stripe',True),['ground','vehicle'])
    magnified(local('corners','corners',False),local('tips','corners',True),['west','east','vWest','vEast'])
    for tag in ['comp.txt','paired.txt','skirmish.json','skirmish-sealed.json']:
        f = WORK/tag
        private(f,False)
        print(tag,hashlib.sha256(f.read_bytes()).hexdigest())
    need((WORK/'comp.txt').read_bytes()==(WORK/'paired.txt').read_bytes(), 'W2 changed')
    compare()
    bank(revised=True)


if __name__ == '__main__':
    main()
