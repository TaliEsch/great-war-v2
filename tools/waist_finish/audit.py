"""Run in an ignored, physical clone. Verify before indexing, never activate."""
import hashlib
import json
import os
from pathlib import Path
import sys

import numpy as np
from PIL import Image

from tools.woodland.editor import competition, dossier as w
from tools.woodland.terrain import D, decode, encode, pixel, surface, zone
from tools.editor.verify import pixels
from .intake import WORK, field, need, private, verify

MAPS = WORK/'field'
ORIG = WORK/'original'


def image(path, size=(1600,1600)):
    private(path, False)
    with Image.open(path) as im:
        need(im.size == size, 'unexpected screen size')
    print(path.relative_to(WORK), hashlib.sha256(path.read_bytes()).hexdigest())
    return path


def height(tag):
    run = w.screen(tag, 'heightcheck')
    image(run/'heights.png', (1600,1050))
    out = image(run/'out.png', (683,838))
    expected = image(ORIG/'dry.png',(683,838))
    actual = pixels(out)
    need(np.array_equal(actual,pixels(expected)), 'dry export changed')
    need(out.read_bytes()==expected.read_bytes(), 'dry PNG encoding changed')
    native = encode(surface())
    source = WORK/'inputs/BW.png'
    if not source.exists():
        with source.open('xb') as f:
            Image.fromarray(native).convert('RGB').save(f,'PNG')
    w.relief(out)
    # Independent cross-check: derive indices from world landmarks, not W9's list.
    z = decode(native)
    for name, point in D['landmarks'].items():
        c,r = pixel(*point)
        print(name, point, c,r, round(z[r,c],3), round(actual[r,c]*432./255,3))
    print('wrong range MAE', abs((z-43)*255/389-actual).mean())


def same_movement(move, saved):
    delta = (move != saved).any(axis=-1)
    print('movement delta inc frame', delta.sum(), '/', delta.size)
    need(not delta[3:-3,3:-3].any(), 'movement changed')
    for im in (move,saved):
        need({tuple(rgb) for rgb in im[delta]} <= {(0,0,0),(255,255,255),(188,0,188)}, 'movement in frame')


def grid_alignment(path):
    # Wheel input doesn't always settle at the same zoom. Measure independently
    # of flag positions, using the field silhouette through the central mesh.
    saved = ORIG/'grid.png'
    w.alignment(saved)
    def width(p):
        a = w.panel(p,(540,810,1590,850))
        spans = []
        for row in a:
            x, = np.where(row[:,1] > 34)
            spans.append(x[-1]-x[0]+1)
        need(max(spans)-min(spans) <= 6,'unstable field margins')
        return np.median(spans)
    old,new = width(saved),width(path)
    scale = .03796*new/old
    print('width before/after, scale', old,new,scale)
    need(.97 < new/old < 1.03, 'unexpected zoom')
    for key, (x,y) in w.ROLES[w.CTRL].items():
        i,j = round(1067+scale*x), round(828-scale*y)
        a = w.panel(path,(i-4,j-4,i+5,j+5)).astype(int)
        if key.startswith('MARKER_'):
            mask = (a[:,:,2]-a[:,:,0] > 35) & (a[:,:,2] > 135)
        else:
            mask = (a == [0,122,0]).all(axis=-1)
        print(i,j,key,mask.sum())
        need(mask.sum()>=2,key)


def overview(grid, final, reference=None):
    grid_alignment(image(w.screen(grid,'grid')/'grid.png'))
    w.inventory(w.CTRL,w.CTRL,0)
    w.inventory(w.SHARED,w.SHARED,6)
    run = w.screen(final,'finalcheck')
    move = w.panel(image(run/'movement.png'),w.MOVE)
    regions = w.panel(image(run/'regions.png'),w.TERRITORY)
    if reference is None:
        reference = w.panel(ORIG/'movement.png',w.MOVE)
    same_movement(move, reference)
    w.same_regions(regions, w.panel(ORIG/'regions.png', w.TERRITORY))
    w.movement(move)
    w.verify_regions(regions)
    for i, color in enumerate(w.LEGEND):
        y = 137+17*i
        swatch = w.panel(run/'regions.png',(27,y-6,40,y+6))
        n = (swatch == color).all(axis=-1).sum()
        mask = (regions == color).all(axis=-1)
        rows,cols = np.where(mask)
        print(w.ORDER[i],n,'x',cols.min(),cols.max(),'y',rows.min(),rows.max())
        need(n > 40 and not mask[176:201].any(),'legend or centre')
    for key, pt, exit_ in D['exits']:
        need(zone(pt)==zone([v+75 for v in pt])==key, 'wrong reserve assignment')
        blue = (move==(18,52,86)).all(axis=-1)
        green = (move==(0,255,0)).all(axis=-1)
        print(key, pt, *(w.patch(blue,pt[0]+d,pt[1]+d).sum() for d in (0,75)),
              exit_,*(w.patch(green,*exit_,radius=r).sum() for r in (2,3)))


def bank(revised=False):
    result = w.manifest()
    result.update(deployable=False,status='Reopened W9 SHARED; southern lip under investigation, no game checks')
    records = verify(ORIG)
    output = WORK/'waist.json'
    if revised:
        from .intake import COMPANIONS
        result['status'] = 'Native southern reserve extension; reopened in editor only, engine checks outstanding'
        output = WORK/'extension.json'
        for item in records:
            key = Path(item['target']).name
            if key in COMPANIONS:
                item['bytes'],item['sha256'] = COMPANIONS[key]
    rows = []
    for item in result['files']:
        src = Path(item['source'])
        private(src,False)
        with src.open('rb') as f:
            need(hashlib.file_digest(f,'sha256').hexdigest()==item['sha256'],src)
        rows.append({k:v for k,v in item.items() if k!='source'})
    need(len(rows)==8 and sorted(rows,key=lambda x:x['target'])==records[:8],'field drift')
    with Image.open(result['files'][-1]['source']) as im:
        need(im.mode=='RGBA' and im.size==(1024,1024) and np.array_equal(np.asarray(im),np.asarray(w.preview())), 'preview')
    record = json.dumps(result,indent=2)+'\n'
    if output.exists():
        private(output,False)
        need(output.read_text()==record,'manifest changed')
    else:
        with output.open('x') as f:
            f.write(record)


if __name__ == '__main__':
    os.umask(0o077)
    field(MAPS, WORK/'inputs')
    w.MAPS = competition.MAPS = MAPS
    if sys.argv[1:] == ['competition']:
        sys.argv.pop()
        competition.main()
    else:
        height(sys.argv[1])
        if len(sys.argv)>2:
            overview(*sys.argv[2:])
            bank()
