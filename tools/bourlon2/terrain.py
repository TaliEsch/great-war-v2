"""Expand the frozen differences without mutating W12."""
from copy import deepcopy
from functools import lru_cache
import json

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from tools.bourlon.field import (D, ROOT, SIZE, TITLE as OLD, LOW, HIGH, box,
                                  height, layout, masks, pixel, relief, require)
from tools.bourlon.paint import road_mask

OPTIONS = ROOT/'maps/bourlon2/options.json'
VARIANTS = json.loads(OPTIONS.read_text())
TITLE = 'V2_BOURLON_01'
Z = relief()
GOALS = {k:tuple(v[1:]) for k,v in D['claims'].items()}
RESERVES = dict(g22=(-5200,-5480),g62=(4640,-5480),g26=(-5200,5480),g66=(4640,5480))
CASES = dict(plain={}, costly=dict(factor=2), dense=dict(factor=3, porous=True),
             commands=dict(hq=1840), fixed=dict(fixed=True),
             west=dict(cut='west'), east=dict(cut='east'), crest=dict(cut='crest'),
             slowWest=dict(cut='west',factor=2), slowEast=dict(cut='east',factor=2),
             sealed=dict(cut='west',fixed=True,porous=True,factor=3),
             reverse=dict(cut='east',fixed=True,porous=True,factor=3))
WITHHELD = dict(buffer=640, hq=1840, factor=2, short=True)


def plan(name):
    d = deepcopy(D)
    d.pop('gaps')
    if name != 'lane':
        d['prefix'] = TITLE
    opt = VARIANTS[name]
    for key in opt['omit']:
        del d['stands'][key]
    d['stands'].update(deepcopy(opt.get('stands', {})))
    for i,y in enumerate(opt.get('sideY', []), 6):
        d['exits'][i][2] = d['exits'][i][4] = y
    return d


def origins(name):
    return {f'e{i}':tuple(row[-2:]) for i,row in enumerate(plan(name)['exits'])} | RESERVES


@lru_cache(None)
def layers(name):
    wood = Image.new('L', SIZE)
    for pts in plan(name)['stands'].values():
        ImageDraw.Draw(wood).polygon(list(map(pixel,pts)),1)
    _,plug,town = masks('lane')
    return np.asarray(wood,bool), plug if name == 'lane' else np.zeros_like(plug), town


def check(name):
    d = plan(name)
    wood,_,town = layers(name)
    require(d['prefix'] == (OLD if name == 'lane' else TITLE), 'prefix')
    points = layout(dict(d,prefix=OLD), Z, wood|town)
    require(not ((wood|town)&road_mask()).any(), 'road seam')
    seams = [(-2720,-320,-2200,800),(-200,-4400,200,4400),
             (-5640,-3600,-4760,3200),(4200,-3600,5080,3200)]
    if name != 'lane':
        seams.append((1880,-480,2840,680))
    for rect in seams:
        (a,b),(c,e) = box(rect)
        require(not (wood|town)[b:e+1,a:c+1].any(), f'blocked seam {rect}')
    dz = (HIGH-LOW)/255
    y,x = np.diff(Z.astype(int),axis=0),np.diff(Z.astype(int),axis=1)
    slope = float(np.hypot(x[:-1,:],y[:,:-1]).max()*dz/40)
    require(LOW+int(Z.min())*dz > 0 and slope < .18, 'relief')
    anchors = [(-7600,7800),(4640,-2880),(-5200,-2720),(0,0),(4640,2640)]
    stats = dict(levels=[int(Z.min()),int(Z.max())],max_gradient=slope,
                 anchors=[dict(xy=p,pixel=pixel(p),gray=int(Z[pixel(p)[1],pixel(p)[0]]),
                               z=height(Z,p)) for p in anchors])
    return points,stats


@lru_cache(None)
def dilation(name, buffer, porous):
    _,plug,town = layers(name)
    def expand(layer, width):
        return np.asarray(Image.fromarray(layer.astype('uint8')).filter(
            ImageFilter.MaxFilter(1+2*(width//40))),bool)
    hard = expand(town,buffer)
    return hard if porous else hard | expand(plug,240)


def surface(name, case):
    wood = layers(name)[0]
    cost = np.where(wood,case.get('factor',1),1).astype('uint8')
    cost[dilation(name, case.get('buffer',240), case.get('porous',False))] = 0
    def close(rect):
        (a,b),(c,e) = box(rect)
        cost[b:e+1,a:c+1] = 0
    if 'cut' in case:
        close(D['stress'][case['cut']])
    if 'hq' in case:
        r = case['hq']
        for _,_,x,y in D['commands'].values():
            close((x-r,y-r,x+r,y+r))
    # Pads uniquely labelled, so only an artificial last leg to that very
    # centre can enter one. Never remove an existing obstruction.
    for i,(x,y) in enumerate(GOALS.values(), 10):
        (a,b),(c,e) = box((x-800,y-800,x+800,y+800))
        pad = cost[b:e+1,a:c+1]
        pad[pad>0] = i
    return cost


def sweep(path, goal, full=False):
    """Square-dilate central crossing (or entire route for strict audit)."""
    im = Image.new('L',SIZE)
    for a,b in zip(path,path[1:]):
        ImageDraw.Draw(im).line([pixel(a),pixel(b)],1)
    y,x = np.nonzero(np.asarray(im))
    # Difference array avoids large slow maximum filters on each path.
    diff = np.zeros((SIZE[1]+1,SIZE[0]+1),np.int32)
    for i,j in zip(y,x):
        if full or abs(i-419) <= 40:
            diff[i-20,j-20] += 1
            diff[i+21,j-20] -= 1
            diff[i-20,j+21] -= 1
            diff[i+21,j+21] += 1
    mask = diff[:-1,:-1].cumsum(0,dtype=np.int32).cumsum(1,dtype=np.int32)>0
    if full:
        return mask
    u,v = pixel(GOALS[goal])
    yy,xx = np.ogrid[-30:31,-30:31]
    mask[v-30:v+31,u-30:u+31] &= xx**2+yy**2 > 900
    return mask
