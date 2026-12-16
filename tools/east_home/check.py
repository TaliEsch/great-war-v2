"""Private, read-only W21 baseline and bounds on every permissible overview edit."""
import json
from math import dist
import os
from pathlib import Path
import sys
from unittest.mock import patch

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent/'editor')]
from intake import WORK, field, private
import seam
import pockets
from bundle import movement, patch as sample
from crossing import CTRL, ROLES, TARGETS, TITLE
import survey
from verify import field as design, require

EAST = (8180, 420)
SITES = [(x, 1220) for x in (6740, 7700, 8660, 9620)]


def score(image, clear, side=1):
    home = (image == (seam.HOME if side else (18,92,40))).all(axis=2)
    command = pockets.STARTS[f'MARKER_PLAYER_START_{side:03}']
    rows = []
    for axis in pockets.AXES:
        ends = [pockets.add(command,axis,i) for i in (-1,1)]
        rows.append(pockets.fits(home, clear, *ends))
        for sign in (-1,1):
            out = tuple(i*sign for i in axis)
            opts = pockets.turns(home, clear, command, out)
            rows.extend((opts[out], np.sum(list(opts.values()),axis=0)))
    return np.array(rows, dtype=int)


def sites(image, clear):
    home = (image == seam.HOME).all(axis=2)
    return [tuple(all(sample(layer,x,y,r).all() for layer in (home,clear)) for r in (0,1))
            for x,y in SITES]


def bounds(before, clear):
    # All filters in fits() are conjunctions on the same coordinates. Once
    # movement is fixed, adding Home can only gain, never lose, each bit.
    # At a fixed top row, bracket the 6*8 possible spans by inclusion.
    require(pockets.STARTS['MARKER_PLAYER_START_001'] == EAST, 'east start')
    require(not before[171:176,222:269].any(), 'need five black rows')
    require(sites(before, clear) == [(False, False)]*4, 'baseline centres')
    for label, side in [('W',0),('E',1)]:
        print(label, 'HQ, straight -, all -, straight +, all +; by axis')
        print(score(before, clear, side).reshape(3,5,3).tolist())
        pockets.approach(pockets.STARTS[f'MARKER_PLAYER_START_{side:03}'],
                         list(ROLES['SHARED'].values())[2+5*side], label)
    for top in (174,173,172):
        for left,right in [(227,261), (222,268)]:
            after = before.copy()
            after[top:176,left:right+1] = seam.HOME
            print('Synthetic ONLY:',left,right,top,'site (centre,margin)',sites(after,clear))
            seam.compare(before,after,clear)
            print(score(after,clear).reshape(3,5,3).tolist())


def overlap(a, b, box):
    """Length within a rectangle of nearest-overview pixel footprints, not terrain."""
    left,top,right,bottom = box
    lo,hi = 0.,1.
    for x,y,low,high in zip(a, b, ((left-153)*27320/306, (187.5-bottom)*33520/377),
                            ((right-152)*27320/306, (188.5-top)*33520/377), strict=True):
        if x == y:
            if not low <= x <= high:
                return 0.
            continue
        start,end = sorted(((low-x)/(y-x), (high-x)/(y-x)))
        lo,hi = max(lo,start),min(hi,end)
    return max(0.,hi-lo)*dist(a,b)


def approach_risk(graph, report):
    xy = {n['id']: (n['x'],n['y']) if 'x' in n else
          (report['bindings'][n['id']]['x'],report['bindings'][n['id']]['y']) for n in graph['nodes']}
    for left,top,right in [(227,174,261), (223,173,265), (222,172,268)]:
        box = (left,top,right,175)
        touches = {}
        for edge in graph['edges']:
            a,b = edge['a'],edge['b']
            length = overlap(xy[a],xy[b],box)
            if length > 0:
                touches[a+' to '+b] = round(length,1)
        print('Synthetic overview intersection',box,touches)
    a,b = xy['E_Village'],xy['E_Village_N']
    print('Site distances to northern sketch', [round(pockets.distance(p,a,b),1) for p in SITES])


def routes(folder, out):
    paths = [folder/f'{TITLE}_{name}.sob' for name in ('ALLIED_CTRL','SHARED')]
    docs = [survey.read_sob(p) for p in paths]
    # survey.layers validates the 15 objects before binding the three
    # objectives and ten magnets. Use ordinary starts for that check. Keep
    # the graph and every exit assumption exactly as in the W5 screen.
    for case, (blocked, _) in survey.CASES.items():
        with patch.object(survey, 'ROLES', {CTRL: TARGETS, 'SHARED': ROLES['SHARED']}):
            graph = survey.layers(docs,case)
        report = survey.editor(paths, graph)
        require(report['gate']['status'] == 'incomplete', 'unexpected W2 gate')
        print(case, report['nodes'], report['edges'])
        if case in ('opening','shoulders'):
            approach_risk(graph, report)
        for target, sides in report['objectives'].items():
            for side, v in sides.items():
                cost = v['cost']
                require((cost is None) == (target == 'V2_QC_'+str(blocked).upper()), 'wrong disruption')
                if cost is not None:
                    multiple = round(v['bypass']['multiple'],3) if v.get('bypass') else None
                    print(target,side,round(cost),multiple,v['choice'],v['path'][0])
        for kind, value in [('layers',graph), ('w2',report)]:
            with (out/f'{case}.{kind}.json').open('x') as f:
                json.dump(value, f, indent=2)


def main():
    os.umask(0o077)
    field(WORK/'field', WORK/'inputs')
    out = WORK/'screen'
    out.mkdir()
    private(out)
    before = seam.territory(WORK/'original/regions.png')
    path = WORK/'original/movement.png'
    movement(path, design.encode(design.relief()), TARGETS)
    with Image.open(path) as im:
        require(im.size == (1600,1600), 'wrong movement view')
        clear = (np.asarray(im.convert('RGB').crop((101,369,413,754))) == (0,255,0)).all(axis=2)
    bounds(before, clear)
    routes(WORK/'field', out)


if __name__ == '__main__':
    main()
