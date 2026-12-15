"""Design geometry only. Coordinates in the unregistered W5 frame."""
import json
from itertools import combinations
from math import dist
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from maps.cambrai.bourlon import relief, LOW, HIGH, COLS, ROWS
from tools.maps.topology import require

ROOT = Path(__file__).resolve().parents[2]
SPEC = ROOT/'maps/bourlon/field.json'
D = json.loads(SPEC.read_text())
SIZE = COLS, ROWS
TITLE = 'V2_BOURLON_00'
SEATS = {'allied': 'AB', 'central': 'XY'}


def pixel(p):
    x, y = p
    return 341+round(x/40), 419-round(y/40)


def height(z, p):
    c, r = pixel(p)
    return round(LOW+int(z[r, c])*(HIGH-LOW)/255, 2)


def box(rect):
    a, b, c, d = rect
    return pixel((a, d)), pixel((c, b))


def masks(variant):
    wood = Image.new('L', SIZE)
    plug = Image.new('L', SIZE)
    for name, polygon in D['stands'].items():
        if name == D['gaps'][variant]:
            continue
        pts = list(map(pixel, polygon))
        ImageDraw.Draw(wood).polygon(pts, 1)
        if name.endswith('plug'):
            ImageDraw.Draw(plug).polygon(pts, 1)
    town = Image.new('L', SIZE)
    for rect in D['village']:
        ImageDraw.Draw(town).rectangle(box(rect), 1)
    return tuple(np.asarray(im, bool) for im in (wood, plug, town))


def clearance(p, rect):
    x, y = p
    a, b, c, d = rect
    return min(x-a, c-x, y-b, d-y)


def layout(d, z, blocked):
    require(d['prefix'] == TITLE and d['frame'] == D['frame'], 'frame')
    require(z.shape == (ROWS, COLS) and z.dtype == np.uint8 and height(z, (0, 0)) > 0, 'height')
    require(d['regions'] == D['regions'], 'region plan')
    require(set(d['claims']) == set('ABXY') and set(d['commands']) == set('SN'), 'roles')
    interior = [-11400,-14500,11400,14500]
    playable = [-12440,-15540,12440,15540]
    points, pads = {}, {}

    def pad(key, zone, p, radius):
        require(all(type(v) is int for v in p), 'coordinate')
        require(clearance(p, d['regions'][zone][1:]) >= radius and
                clearance(p, interior) >= radius, 'zone clearance '+key)
        x, y = p
        (l,t),(r,b) = box((x-radius,y-radius,x+radius,y+radius))
        require(not blocked[t:b+1,l:r+1].any(), 'obstruction '+key)
        require(LOW+int(z[t:b+1,l:r+1].min())*(HIGH-LOW)/255 > 0, 'wet pad')
        points[key], pads[key] = p, radius

    for k, (start, faction, x, y) in d['commands'].items():
        require([start, faction] == (['000','Faction1'] if k == 'S' else ['001','Faction2']), 'seat')
        require((x-20)%960 == (y-1220)%1600 == 0, 'grid hypothesis')
        pad(k, k, (x,y), 1600)
    for k, (label, x, y) in d['claims'].items():
        require(label == D['claims'][k][0], 'claim role')
        pad(k, k, (x,y), 800)
    for a,b in combinations(d['claims'], 2):
        require(max(abs(x-y) for x,y in zip(points[a],points[b])) > 5200, 'tracking spacing')
    require([e[0] for e in d['exits']] == list('SSSNNNABXY'), 'magnet roles')
    for i, (zone,x,y,u,v) in enumerate(d['exits']):
        flag = (x,y)
        for p in (flag,(x+75,y+75)):
            require(clearance(p, playable) >= 400 and clearance(p, interior) <= -400 and
                    clearance(p, d['regions'][zone][1:]) >= 400, 'band')
        require((x == u) != (y == v) and 1200 <= dist(flag,(u,v)) <= 1600, 'offset')
        (l,t),(r,b) = box((min(x,u)-400,min(y,v)-400,max(x,u)+400,max(y,v)+400))
        require(not blocked[t:b+1,l:r+1].any(), 'exit obstruction')
        require(LOW+int(z[t:b+1,l:r+1].min())*(HIGH-LOW)/255 > 0, 'wet exit')
        pad('e'+str(i), zone, (u,v), 400)
        points['m'+str(i)], pads['m'+str(i)] = flag, 400
    for a,b in combinations(points, 2):
        require(dist(points[a], points[b]) >= pads[a]+pads[b], 'spacing '+a+b)
    return {k: dict(xy=p, pixel=pixel(p), height=height(z,p), pad=pads[k])
            for k,p in points.items()}
