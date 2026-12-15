"""Finite corridor experiment. No point here asserts game access."""
from math import ceil, dist
from functools import lru_cache
from itertools import product
import json
import re
import sys

import numpy as np
from PIL import Image, ImageFilter

from tools.maps.topology import analyse, validate, shortest, require
from .field import D, ROOT, SEATS, height, layout, masks, relief

# Reversible planar fan per cell. Shared diagonals actually meet at the hub.
XS = [-10400,-7600,-5200,-2440,0,2320,4640,7520,10400]
YS = [-13600,-8560,-5480,-2800,0,2800,5480,8560,13600]
CASES = dict(plain={}, costly=dict(factor=2), porous=dict(porous=True),
             dense=dict(porous=True, factor=3), inset=dict(inset=520),
             fixed=dict(fixed=True), west=dict(cut='west'), crest=dict(cut='crest'),
             east=dict(cut='east'), slowWest=dict(cut='west',factor=2),
             slowEast=dict(cut='east',factor=2))
HELD = dict(cut='crest', fixed=True, factor=2)
PAIRS = [['A','X'],['B','Y']]


def mesh(inset, shift):
    xy, links, starts = {}, [], {}
    claims = {(-5200,-2800):'A',(4640,-2800):'B',(-5200,2800):'X',(4640,2800):'Y'}
    exits = {(u,v):'e'+str(i) for i,(_,x,y,u,v) in enumerate(D['exits'])}
    grid = {}
    for j,y in enumerate(YS):
        for i,x in enumerate(XS):
            p = (x,y)
            k = grid[i,j] = claims.get(p, exits.get(p, f'g{i}{j}'))
            if k in D['claims']:
                p = tuple(D['claims'][k][1:])
            if k.startswith('e'):
                n = int(k[1:])
                starts[k] = 'allied' if n in (0,1,2,6,7) else 'central'
                p = (x,y-int(np.sign(y))*inset) if n < 6 else (x-int(np.sign(x))*inset,y)
            xy[k] = p
            if i:
                links.append((grid[i-1,j],k))
            if j:
                links.append((grid[i,j-1],k))
            if i and j:
                hub = f'h{i}{j}'
                corners = [grid[a,b] for a,b in product((i-1,i),(j-1,j))]
                xy[hub] = tuple(round(sum(q)/4)+shift*sign for q,sign in
                                zip(zip(*(xy[n] for n in corners)),(1,-1)))
                links.extend((n,hub) for n in corners)
    require(len(starts) == 10 and len(xy) == len(set(xy.values())), 'mesh')
    return xy, links, starts


@lru_cache(None)
def samples(a,b):
    count = ceil(dist(a,b)/20)
    x,y = np.linspace(a,b,count+1).T
    return x,y,419-np.rint(y/40).astype(int),341+np.rint(x/40).astype(int)


@lru_cache(None)
def surface(variant, porous):
    wood, plug, town = masks(variant)
    hard = town if porous else town | plug
    blocked = np.asarray(Image.fromarray(hard.astype('uint8')).filter(ImageFilter.MaxFilter(13)), bool)
    return wood,blocked


def graph(z, variant, *, cut=None, inset=0, fixed=False, factor=1, porous=False, shift=0, hq=0):
    wood, blocked = surface(variant, porous)
    xy, links, starts = mesh(inset,shift)
    edges, used = [], set()
    for a,b in links:
        x,y,r,c = samples(xy[a],xy[b])
        if blocked[r,c].any():
            continue
        if hq and any(((abs(x-u)<=hq)&(abs(y-v)<=hq)).any()
                      for _,_,u,v in D['commands'].values()):
            continue
        if cut:
            l,t,u,v = D['stress'][cut]
            if ((x>=l)&(x<=u)&(y>=t)&(y<=v)).any():
                continue
        cost = dist(xy[a],xy[b])*(1+(factor-1)*float(wood[r,c].mean()))
        edges.append(dict(a=a,b=b,cost=round(cost,5)))
        used.update((a,b))
    require(set(starts)|set('ABXY') <= used, 'lost exit or goal')
    nodes = []
    for k,p in xy.items():
        if k not in used:
            continue
        n = dict(id=k,x=p[0],y=p[1],height=height(z,p))
        if k in D['claims']:
            n['objective'] = k
        if k in starts and (not fixed or int(k[1:]) < 6):
            n['spawn'] = starts[k]
        nodes.append(n)
    return dict(version=1,name='Bourlon '+variant, scope='partial', units='design units',
                sources=['maps/bourlon/field.json','tools/bourlon/screen.py'],
                provenance=dict(geometry='W12 design mesh, north +Y, proposed inboard exits',
                                height='W5 shifted original raster, nearest 40, -570..540'),
                notes=f'Synthetic infantry corridors only. cut={cut}, inset={inset}, fixed={fixed}, '
                      f'wood={factor}, porous={porous}, hub shift={shift}, HQ exclusion={hq}. Unknown live access, no combat layers.',
                nodes=nodes,edges=edges)


def verdict(home,away):
    return home >= 1 and home+away >= 2


def probe(g):
    literal = analyse(g)
    paired = analyse(dict(g,pairs=PAIRS))
    nodes,xy,starts,goals,_,adj = validate(g)
    summary = dict(literal=literal['movement_symmetry'], paired=paired['movement_symmetry'],
                   costs={}, attacks={}, moves={}, transfer={}, single={})
    for seat,home in SEATS.items():
        away = 'XY' if seat == 'allied' else 'AB'
        rows = {k:v[seat] for k,v in literal['objectives'].items()}
        require(all(r['reachable'] and None not in r['spawn_costs'].values() for r in rows.values()),
                'lost approach')
        summary['costs'][seat] = [round(rows[k]['cost']) for k in 'ABXY']
        summary['attacks'][seat] = {k:dict(choice=rows[k]['choice'],path=rows[k]['path'],
            bypass=round(rows[k]['bypass']['multiple'],3) if rows[k]['bypass'] else None)
            for k in away}
        summary['transfer'][seat] = round(shortest(adj,[home[0]])[0][home[1]])
        # All single-node failures, all four destinations (except the failed goal).
        failures, worst = [], (1,'','')
        for i in nodes:
            costs = shortest(adj,starts[seat],omit={i})[0]
            for k in goals:
                if k == i:
                    continue
                if k not in costs:
                    failures.append([i,k])
                else:
                    worst = max(worst,(costs[k]/rows[k]['cost'],i,k))
        summary['single'][seat] = dict(failures=failures,worst=worst)
        # Station one reserve behind a wing. Restore named home vs replace it
        # elsewhere, holding the other home. Same allowance both directions.
        moves = summary['moves'][seat] = {}
        for col in (2,6):
            start = 'g'+str(col)+('2' if seat == 'allied' else '6')
            costs = shortest(adj,[start])[0]
            moves[start] = {k:round(costs[k]) for k in 'ABXY'}
    summary['response'] = responses(summary['moves'])
    return literal,paired,summary


def responses(moves):
    # No loss -> hold qualifies, both lost -> exchanging alone never qualifies.
    # With exactly one home lost, compare two possible orders by travel only.
    out = {}
    for seat,home in SEATS.items():
        away = 'XY' if seat == 'allied' else 'AB'
        out[seat] = {}
        for allowance in (7000,9000,12000):
            cases = {}
            for start, costs in moves[seat].items():
                other = min(away, key=costs.get)
                for k in home:
                    recover = costs[k] <= allowance and verdict(2,0)
                    replace = costs[other] <= allowance and verdict(1,1)
                    cases[start+'-'+k] = ('both' if recover and replace else 'restore' if recover
                                           else 'trade' if replace else 'neither')
            out[seat][allowance] = cases
    return out


def directory(tag):
    root = ROOT/'tools/bourlon/.private'
    require(root.resolve() == root and root.is_dir() and root.stat().st_mode & 0o777 == 0o700,
            'need real private 0700 root')
    require(re.fullmatch('[a-z][a-z0-9-]{0,25}',tag), 'tag')
    path = root/tag
    path.mkdir(mode=0o700)
    return path


def write(path,data):
    with path.open('x') as f:
        json.dump(data,f,indent=2,allow_nan=False)
        f.write('\n')


def run(out, variants, cases):
    z = relief()
    results = {}
    for variant in variants:
        wood,_,town = masks(variant)
        layout(D,z,wood|town)
        for name,params in cases.items():
            stem = variant+'-'+name
            g = graph(z,variant,**params)
            literal,paired,s = probe(g)
            write(out/(stem+'.json'),g)
            write(out/(stem+'-w2.json'),literal)
            write(out/(stem+'-roles.json'),paired)
            results[stem] = s
            print(stem,round(s['literal'],3),round(s['paired'],3),*s['costs'].values(),
                  [r['bypass'] for a in s['attacks'].values() for r in a.values()],
                  *s['transfer'].values(),sum(len(v['failures']) for v in s['single'].values()))
    write(out/'results.json',results)


if __name__ == '__main__':
    run(directory(sys.argv[1]),D['gaps'],CASES)
