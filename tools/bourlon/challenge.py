"""Post-freeze: stress combinations, displaced hubs, handover, interaction reach."""
from math import dist, sqrt
import sys

from tools.maps.topology import shortest, validate
from .field import D, SEATS, relief
from .screen import directory, graph, HELD, responses, run, write


def entry(adj, xy, origins, target, radius):
    # Stop at first disc intersection (uniform cost along each plain edge).
    # Omit ALL claim centres as possible transit vertices for this probe.
    costs = shortest(adj,origins,omit=set('ABXY'))[0]
    x,y = xy[target]
    best = float('inf')
    for k,cost in costs.items():
        a,b = xy[k]
        if dist((a,b),(x,y)) <= radius:
            best = min(best,cost)
        for n,w in adj[k].items():
            i,j = xy[n]
            u,v = (i-a)/w,(j-b)/w
            ahead = u*(x-a)+v*(y-b)
            delta = radius**2 - ((x-a)*v-(y-b)*u)**2
            if delta >= 0 and 0 <= ahead-sqrt(delta) <= w+1e-6:
                best = min(best,cost+ahead-sqrt(delta))
    return round(best) if best < float('inf') else None


def changes():
    _,xy,starts,_,_,adj = validate(graph(relief(),'lane'))
    out = {}
    for r in (1800,2200,2600):
        table, moves = {}, {}
        for seat,home in SEATS.items():
            moves[seat] = {}
            for col in (2,6):
                start = 'g'+str(col)+('2' if seat == 'allied' else '6')
                moves[seat][start] = {k:entry(adj,xy,[start],k,r) for k in 'ABXY'}
            other = next(s for s in SEATS if s != seat)
            for goal in home:
                key = 'e'+str(6+'ABXY'.index(goal))
                own = [k for k in starts[seat] if k != key]
                enemy = starts[other]+[key]
                table[goal] = dict(
                    opening=[entry(adj,xy,starts[s],goal,r) for s in (seat,other)],
                    lost=[entry(adj,xy,src,goal,r) for src in (own,enemy)],
                    trade=[entry(adj,xy,own,k,r) for k in SEATS[other]],
                    nextHome=[entry(adj,xy,enemy,k,r) for k in home if k != goal][0])
        out[r] = dict(exits=table,moves=moves,response=responses(moves))
    return out


def challenge(out):
    cases = {'held':HELD, 'sealed':dict(fixed=True,cut='west',porous=True,factor=3)}
    # One extra sensitivity, not a change to the frozen geometry or controls.
    cases['commands'] = dict(hq=1840,fixed=True)
    for shift in (-280,280):
        for cut in (None,'west','east'):
            cases[f'{shift}-{cut}'] = dict(shift=shift,cut=cut,factor=2 if cut else 1)
    run(out,['lane'],cases)
    write(out/'handover.json',changes())


if __name__ == '__main__':
    challenge(directory(sys.argv[1]))
