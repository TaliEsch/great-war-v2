"""Report one-loss choices and route witnesses in the same convention for both models."""
from math import dist
import sys

from tools.maps.topology import analyse, require
import json
from tools.bourlon2.control import directory, sums
from tools.bourlon2.terrain import SEATS, CASES, WITHHELD, GOALS, RESERVES, VARIANTS, check, sweep
from tools.bourlon2.models import Mesh, Grid, compile_grid

SIDES = tuple(SEATS)
ALLOWANCES = (7000,9000,12000)
RADII = [0,1800,2200,2600]


def write(path,data):
    with path.open('x') as f:
        json.dump(data,f,indent=2,allow_nan=False)
        f.write('\n')


def responses(moves):
    """Classify each reserve's options after exactly one home loss."""
    result = {}
    for seat, home in SEATS.items():
        away = SEATS[SIDES[1-SIDES.index(seat)]]
        result[seat] = {limit:{} for limit in ALLOWANCES}
        for start, costs in moves[seat].items():
            trade = min(costs[g] for g in away)
            for goal in home:
                for limit, action in zip(ALLOWANCES, choices(costs[goal], trade), strict=True):
                    result[seat][limit][start+'-'+goal] = action
    return result


def starts(case,lost=None):
    out = {}
    for i in range(10):
        if (case.get('fixed') and i>=6) or (case.get('short') and i in (1,4)):
            continue
        seat = int(i in (3,4,5,8,9))
        if i>=6 and lost=='ABXY'[i-6]:
            seat = 1-seat
        out[f'e{i}'] = SIDES[seat]
    return out


def group(owners,s):
    return [k for k,v in owners.items() if v==s]


def best(routes,ids):
    return min((routes[k][0],k) for k in ids if k in routes)


def overlap(a,b):
    edges = {frozenset((p,q)) for p,q in zip(a,a[1:])}
    return round(sum(dist(p,q) for p,q in zip(b,b[1:]) if frozenset((p,q)) in edges))


def alternative(model, routes, g, radius, ids):
    cost,key = best(routes,ids)
    path = routes[key][1]
    result = dict(start=key,cost=round(cost),path=path,bypass=None)
    alt = model.solve(g,radius,ids,sweep(path,g))
    if alt:
        v,k = best(alt,ids)
        q = alt[k][1]
        result['bypass'] = dict(start=k,cost=round(v),multiple=round(v/cost,5),
                                shared=overlap(path,q),path=q)
    return result


def choices(restore,trade):
    return ['both' if max(restore,trade)<=a else 'trade' if trade<=a else
            'restore' if restore<=a else 'neither' for a in ALLOWANCES]


def w2(out,model,case,g,radius,routes):
    # Each graph contains one and only one virtual terminal. Repeat with each
    # tag transfer, comparing the W2 forward solution to the reverse search.
    owners = starts(case)
    data = model.graph(g,radius,owners)
    reports = {}
    for loss in [None]+([] if case.get('fixed') else list(GOALS)):
        state = starts(case,loss)
        data['nodes'] = [dict(n,spawn=state[n['id']]) if n['id'] in state else n for n in data['nodes']]
        if loss is None:
            write(out/(g+'.json'),data)
        report = analyse(data)
        require(report['gate']['status']=='incomplete','survey')
        for s,r in report['objectives'][g].items():
            require(r['reachable'] and abs(r['cost']-best(routes,group(state,s))[0])<1e-5,'W2 race')
            for k,v in r['spawn_costs'].items():
                require(v is not None and abs(v-routes[k][0])<1e-5,'W2 exit')
        reports[loss or 'opening'] = report
    write(out/(g+'-w2.json'),reports)


def probe(model,case,radius,out=None):
    owners = starts(case)
    # A closed notional staging spot is a negative result, never snap it.
    require(not model.blocked or case==WITHHELD and set(model.blocked)<=set(RESERVES),
            f'blocked approach {model.blocked}')
    ids = list(owners)+[k for k in RESERVES if k not in model.blocked]
    routes = {g:model.solve(g,radius,ids) for g in GOALS}
    for g,r in routes.items():
        require(set(r)==set(ids),f'missing approach {g}: {set(ids)-set(r)}')
        if out:
            w2(out,model,case,g,radius,r)
    costs = {k:{g:round(r[k][0]) for g,r in routes.items()} for k in ids}
    moves, loss, attacks, races, ranking = {},{},{},{},{}
    for i,s in enumerate(SIDES):
        other = SIDES[1-i]
        home,away = SEATS[s],SEATS[other]
        moves[s] = {k:costs[k] for k in RESERVES if k in costs and (k[-1]=='2')==(i==0)}
        def nearest(ids,g):
            return round(best(routes[g],ids)[0])
        for g in home:
            switched = starts(case,g)
            own,enemy = group(switched,s),group(switched,other)
            races[g] = [nearest(group(owners,side),g) for side in (s,other)]
            trade = {q:nearest(own,q) for q in away}
            restore = nearest(own,g)
            loss[g] = dict(race=[restore,nearest(enemy,g)],trade=trade,
                           nextHome=nearest(enemy,home.replace(g,'')),
                           choices=choices(restore,min(trade.values())))
        for g in away:
            attacks[g] = alternative(model,routes[g],g,radius,group(owners,s))
        delta = attacks[away[1]]['cost']-attacks[away[0]]['cost']
        ranking[s] = dict(delta=delta,wing='-' if abs(delta)<=400 else 'W' if delta>0 else 'E')
    # After transfer, repeat the original owner's ATTACK alternatives, not an
    # attack from the captured exit on the same bank.
    if not case.get('fixed') and radius==2200:
        for i,s in enumerate(SIDES):
            for lost in SEATS[s]:
                own = group(starts(case,lost),s)
                loss[lost]['attacks'] = {g:alternative(model,routes[g],g,radius,own)
                                         for g in SEATS[SIDES[1-i]]}
    role = {g:[round(min(a,b)/max(a,b),4) for a,b in zip(races[g],races[q])]
            for g,q in [('A','X'),('B','Y')]}
    shared = {a+b:overlap(attacks[a]['path'],attacks[b]['path']) for a in 'XY' for b in 'AB'}
    result = dict(origins=model.xy,costs=costs,opening=races,lost=loss,attacks=attacks,
                ranking=ranking,role=role,shared=shared,response=responses(moves))
    if model.blocked:
        result['unavailableReserve'] = model.blocked
        print('No staging here:',model.blocked)
    return result


def line(label,r):
    a = [r['attacks'][k] for k in 'XYAB']
    print(label, ''.join(t['wing'] for t in r['ranking'].values()),
          *(t['cost'] for t in a),
          [round(t['bypass']['multiple'],3) if t['bypass'] else None for t in a],flush=True)


def run(out,variants,cases):
    require(set(variants) <= VARIANTS.keys() and set(cases) <= CASES.keys() | {'withheld'}, 'scenario selection')
    search = compile_grid(out)
    for name in variants:
        check(name)
        for label,case in cases.items():
            p = out/(name+'-'+label)
            p.mkdir(mode=0o700)
            result = {}
            for key,model in [('mesh',Mesh(name,case)),('40',Grid(name,case,40,search)),
                              ('80',Grid(name,case,80,search))]:
                for radius in RADII if label in ('plain','sealed','reverse','withheld') else [2200]:
                    tag = key+'-'+str(radius)
                    result[tag] = probe(model,case,radius,p if key=='mesh' and radius==2200 else None)
                    if radius==2200:
                        line(p.name+'-'+key,result[tag])
            write(p/'results.json',result)
    sums(out)


if __name__ == '__main__':
    if len(sys.argv)==2:
        run(directory(sys.argv[1]),VARIANTS,CASES)
    else:
        run(directory(sys.argv[1]),sys.argv[2:],{'withheld':WITHHELD})
