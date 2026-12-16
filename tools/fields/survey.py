"""Veto a proposed ordinary layout using the actual two tall-view reopens.

No registration, terrain inference or binary editing. Caller must review the
receipt, evidence provenance and separate height survey before using a result.
"""
from io import BytesIO
import hashlib
from pathlib import Path

import numpy as np
from PIL import Image

from .deploy import BOURLON, D, PHASES, WAIST, plan, positions, scripts
from .intake import ROWS, collect, fetch, inspect, require

# W5 fixed-Xvfb method, tools/editor/bundle.py:68–105,138–152. Only these
# calibrated panes and exact colours. Don't threshold a blended pixel as clear.
PALETTE = ((181,230,29), (179,255,255), (213,162,213), (136,0,21),
           (94,72,0), (202,156,0), (18,92,40), (0,121,121))
REGION = dict(zip(ROWS[BOURLON], PALETTE, strict=True))
WAIST_REGION = dict(zip(ROWS[WAIST], PALETTE[:6], strict=True))
ZONE, CLEAR, SKIRT = (18,52,86), (0,255,0), (188,0,188)


def border(stem, moves):
    edge = (moves==SKIRT).all(axis=-1)
    if stem==BOURLON:
        require(edge[[0,-1]].all() and edge[:,[0,-1]].all(), 'wrong movement pane')
        return
    # W9 places the viewport outline over the outermost three pixels.
    require(stem==WAIST, 'unknown movement pane')
    border_ok = edge | (moves==0).all(axis=-1) | (moves==255).all(axis=-1)
    for ok, purple in ((border_ok,edge),(border_ok.T,edge.T)):
        require(ok[:3].all() and ok[-3:].all(), 'wrong viewport frame')
        require(purple[3:10,14:-14].all() and purple[-10:-3,14:-14].all(), 'missing skirt')


def panes(grid, regions, movement, *, stem):
    def read(data):
        with Image.open(BytesIO(data)) as im:
            require(im.format=='PNG' and im.size==(1600,1600) and im.mode=='RGB', 'need tall editor view')
            return np.array(im)
    top, paint, travel = map(read,(grid,regions,movement))
    for i,c in enumerate(PALETTE):
        y = 137+17*i
        hits=(paint[y-6:y+6,27:40]==c).all(axis=-1).sum()
        require(hits==0 if stem==WAIST and i>=6 else hits>40, 'wrong region legend')
    moves = travel[369:754,101:413]
    border(stem,moves)
    return top, paint[521:898,104:410], moves


def check_grid(top,role,xy,scale):
    x,y = xy
    col,row = round(1067+scale*x),round(828-scale*y)
    area = top[row-4:row+5,col-4:col+5].astype(int)
    require(area.shape==(9,9,3), 'out of view '+role)
    if role in ('S','N'):
        marked = (area[:,:,2]-area[:,:,0]>35) & (area[:,:,2]>135)
    else:
        marked = (area==(0,122,0)).all(axis=-1)
    require(marked.sum()>=2, 'control not visible near '+role)


def sample(pane,xy,c,r,what):
    x,y=xy
    h,w=pane.shape[:2]
    i,j=round((w-1)/2+x*w/27320),round((h-1)/2-y*h/33520)
    square=pane[j-r:j+r+1,i-r:i+r+1]
    require(square.shape==(2*r+1,2*r+1,3) and (square==c).all(), f'{what} at {xy}')


def approaches(stem):
    if stem==BOURLON:
        for key,x,y,a,b in plan('saddles')['exits']:
            yield key,(x,y),(a,b)
    else:
        require(stem==WAIST, 'unknown design')
        for key,start,end in D['exits']:
            yield {'south':'S','north':'N'}.get(key,key),tuple(start),tuple(end)


def placements(stem, anchors, parents, views, *, samples=None):
    top, paint, travel=views
    from .waist_extension import scale
    zoom=scale(top) if stem==WAIST else .03796
    require(stem in ROWS, 'unknown territory layout')
    legend = WAIST_REGION if stem==WAIST else REGION
    for role in 'CZ':
        if role in legend:
            require(not (paint==legend[role]).all(axis=-1).any(), 'unused sector '+role)
    def ground(role,xy,r=2,kind=CLEAR):
        sample(paint,xy,legend[role],r,'territory '+role)
        sample(travel,xy,kind,r,'movement '+role)
    def flag(name,xy):
        parent=parents.pop(name)
        require(tuple(parent)==tuple(k+75 for k in xy), 'flag offset '+name)
        return parent
    parents=parents.copy()
    marks=positions(stem)
    for role,xy in marks.items():
        require(list(xy)==anchors[role]['xy'], 'review saved placement '+role)
        check_grid(top,role,xy,zoom)
        ground(role,xy)
        if role in ('S','N'):
            x,y=xy
            require((x%960,y%1600) in PHASES, 'review command lattice '+role)
            for dx in (-960,960):
                ground(role,(x+dx,y))
        else:
            ground(role,flag(role,xy))
    magnets={tuple(row['xy']):name for name,row in anchors.items() if name.startswith('M')}
    require(len(magnets)==10 and len(anchors)==16, 'unexpected reserve count')
    for i,(role,start,exit_xy) in enumerate(approaches(stem)):
        require(start in magnets, 'unmatched magnet '+str(start))
        name=magnets.pop(start)
        require(name==f"M{i:03}", "reserve alias at "+str(start))
        ground(role,start,2,ZONE)
        ground(role,flag(name,start),2,ZONE)
        ground(role,exit_xy)
    require(not magnets and not parents, 'unmatched approach or flag')
    def offer(wing,xy):
        ground(wing,xy)
        if samples is not None:
            samples.append(xy)
    return scripts(stem,offer)


def review(stem,files,views,*,objects=None,samples=None):
    result=inspect(stem,files)
    require(not result['review'], str(result['review']))
    from skirmish import parse_sob  # local reader loaded by intake.inspect
    objs={}
    for name,data in files.items():
        if name.endswith('.sob'):
            _,doc=parse_sob(Path(name),data)
            objs.update((row['id'],row) for row in doc['objects'])
        elif name.endswith('.tga'):
            with Image.open(BytesIO(data)) as im:
                require(im.size==(1024,1024) and im.mode=='RGBA' and im.format=='TGA','preview')
                im.load()
    anchors=result['anchors']
    parents={}
    for key,row in anchors.items():
        p=objs[row['anchor']]['parent']
        if p is not None:
            parents[key]=objs[p]['xyz'][:2]
    if objects is not None:
        objects.extend(objs.values())
    return placements(stem,anchors,parents,views,samples=samples)


def survey(stem,root,receipt,views):
    # Paths and expected hashes must come from the reviewed handoff, never
    # discovered from sibling working trees. Use private local copies only.
    size,sha=receipt
    files=collect(stem,root,root/'receipt.json',size,sha)
    images=[]
    for tag in ('grid','regions','movement'):
        size,sha=views[tag]
        images.append(fetch(root,root/(tag+'.png'),size,sha))
    layout=review(stem,files,panes(*images,stem=stem))
    return {name:hashlib.sha256(data).hexdigest() for name,data in layout.items()}


# W18 seal.py:54-73, two independently read class names from ss/ss2.
LABELS = {'movement':'843bec013e73620c565b59216c47f663a4a56ce8ebb443a141589f4425ec1402',
          'vehicle':'05e2a7c5209a10a130f64b1a0f8d6ad8e253d63bcf0cde3288ff13095ea622ce'}


def sparse_bourlon(raw, regions, moves):
    """One specific sparse layout; do not apply these checks to a wood variant."""
    for tag,digest in LABELS.items():
        with Image.open(BytesIO(raw[tag])) as im:
            require(im.format=='PNG' and im.size==(1600,1600) and im.mode=='RGB','wrong view '+tag)
            label = im.crop((100,794,206,817)).tobytes()
            require(hashlib.sha256(label).hexdigest()==digest,'wrong movement label '+tag)
            require(np.array_equal(moves,np.asarray(im.crop((101,369,413,754)))), 'class mismatch '+tag)
    sparse_ground(regions,moves)


def sparse_ground(regions,moves):
    for colour in REGION.values():
        painted = (regions==colour).all(axis=-1)
        require(not painted[185:192].any() and not painted[85:290,152:154].any(),'paint across gap')
    zone = (moves==ZONE).all(axis=-1)
    for band in zone,zone.T:
        require(band[16:-16,17:23].all() and band[16:-16,-23:-17].all(),'broken reserve ring')
    require(not zone[29:-29,29:-29].any(),'reserve zone beyond rim')
    for i,(_,_,end) in enumerate(approaches(BOURLON)):
        sample(moves,end,CLEAR,5,'arrival shoulder e'+str(i))


def surveyed(stem,files,raw):
    views=panes(raw['grid'],raw['regions'],raw['movement'],stem=stem)
    if stem==BOURLON:
        require('vehicle' in raw,'need second movement class')
        sparse_bourlon(raw,*views[1:])
    samples=[]
    objects=[]
    layout=review(stem,files,views,objects=objects,samples=samples)
    return layout,objects,samples


def verified(stem,root,receipt,views):
    """For reviewed final reopens only. Return the bytes actually surveyed."""
    from .relief import check
    expected={'grid','regions','movement','height'}
    if stem==WAIST:
        expected.update(('ground','vehicle'))
    if stem==BOURLON:
        expected.add('vehicle')
    require(set(views)==expected, 'incomplete field evidence')
    files=collect(stem,root,root/'receipt.json',*receipt)
    raw={k:fetch(root,root/(k+'.png'),*v) for k,v in views.items()}
    layout,objects,samples=surveyed(stem,files,raw)
    heights=check(stem,raw['height'],objects,samples)
    if stem==WAIST:
        from .waist_extension import compare
        require(compare(files,raw)==heights,"W19 relief mismatch")
    return files,layout,heights
