"""Post-freeze raster distance control; never an editor movement or score layer."""
from heapq import heappop, heappush
from math import inf, sqrt
import sys

import numpy as np

from .field import D, SEATS, require
from .screen import directory, responses, surface, write


def distances(walk, targets, step):
    # Border is closed. Run outward from all legal cells of one interaction disc.
    n = walk.shape[1]
    open_tile = walk.ravel().tolist()
    costs = [inf]*len(open_tile)
    queue = []
    for k in np.flatnonzero(walk & targets).tolist():
        costs[k] = 0
        heappush(queue,(0,k))
    orthogonal = (n,-n,1,-1)
    diagonal = [(a+b,a,b) for a in (n,-n) for b in (1,-1)]
    while queue:
        cost,i = heappop(queue)
        if cost > costs[i]:
            continue
        short = cost+step
        for offset in orthogonal:
            j = i+offset
            if open_tile[j] and short < costs[j]:
                costs[j] = short
                heappush(queue,(short,j))
        long = cost+step*sqrt(2)
        for offset,a,b in diagonal:
            j = i+offset
            if open_tile[j] and open_tile[i+a] and open_tile[i+b] and long < costs[j]:
                costs[j] = long
                heappush(queue,(long,j))
    return np.asarray(costs).reshape(walk.shape)


def measure(step):
    # Same playable interior. A full closed guard cell outside the tested grid.
    x = np.arange(-(11400//step),11400//step+1)*step
    y = np.arange(-(14500//step),14500//step+1)*step
    xx,yy = np.meshgrid(x,y)
    blocked = surface('lane',False)[1]
    walk = ~blocked[419-yy//40,341+xx//40]
    for _,a,b in D['claims'].values():
        walk &= (abs(xx-a)>800)|(abs(yy-b)>800)
    origins = {'e'+str(i):(a,b) for i,(_,_,_,a,b) in enumerate(D['exits'])}
    origins.update(g22=(-5200,-5480),g62=(4640,-5480),g26=(-5200,5480),g66=(4640,5480))
    cells = {k:(int(abs(y-b).argmin()),int(abs(x-a).argmin())) for k,(a,b) in origins.items()}
    require(all(walk[cell] for cell in cells.values()),'blocked origin')
    costs = {k:{} for k in cells}
    for goal,(_,a,b) in D['claims'].items():
        disc = (xx-a)**2+(yy-b)**2 <= 2200**2
        layer = distances(np.pad(walk,1),np.pad(disc,1),step)[1:-1,1:-1]
        for k,cell in cells.items():
            costs[k][goal] = round(float(layer[cell]))
    moves,exits = {},{}
    for seat,home in SEATS.items():
        own = [k for k in cells if k.startswith('e') and (origins[k][1]<0)==(seat=='allied')]
        other = [k for k in cells if k.startswith('e') and k not in own]
        moves[seat] = {k:costs[k] for k in cells if k.startswith('g') and
                       (origins[k][1]<0)==(seat=='allied')}
        for g in home:
            i = 'e'+str(6+'ABXY'.index(g))
            def arrival(ids):
                return min(costs[k][g] for k in ids)
            exits[g] = dict(opening=[arrival(own),arrival(other)],
                            lost=[arrival(set(own)-{i}),arrival(other+[i])])
    return dict(step=step,snapped={k:[int(xx[c]),int(yy[c])] for k,c in cells.items()},
                costs=costs,exits=exits,moves=moves,response=responses(moves))


if __name__ == '__main__':
    out = directory(sys.argv[1])
    for step in (80,40):
        result = measure(step)
        write(out/f'contact-{step}.json',result)
        print(step,result['moves'],result['exits'])
