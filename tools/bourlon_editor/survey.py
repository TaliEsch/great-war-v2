"""W2 on final editor anchors; coarse overview and W14 lattice, not game pathfinding."""
from math import dist
import sys
import json

import numpy as np
from bundle import WORK, TITLE, MAPS, ROLES, KIT, check_objects, require
from editor import editor
from tools.bourlon2.models import Mesh, weights
from tools.bourlon2.terrain import GOALS, box
from tools.bourlon2.screen import starts


def survey(wood, mode):
    # W14 pads and spokes (one sink per graph), but no hypothetical town,
    # no off-map shortcut, and no travel through an HQ. Stands from overview.
    model = Mesh('saddles', {'hq':1600})
    cost = np.ones_like(model.cost)
    cost[wood] = mode
    for name in 'SN':
        x,y = KIT['points'][name]['xy']
        (a,b),(c,d) = box((x-1600,y-1600,x+1600,y+1600))
        cost[b:d+1,a:c+1] = 0
    for i,(x,y) in enumerate(GOALS.values(),10):
        (a,b),(c,d) = box((x-800,y-800,x+800,y+800))
        require((cost[b:d+1,a:c+1] == 1).all(), 'claim not clear')
        cost[b:d+1,a:c+1] = i
    model.wood = wood
    model.cost = cost
    model.costs = weights(cost,model.samples)
    return model


def layers(docs,model,goal,loss):
    by_name = {obj['name']:obj for doc in docs for obj in doc['objects']}
    owners = starts({},loss)
    graph = model.graph(goal,0,owners)
    graph.update(name=f'{TITLE} {goal} {loss or "opening"}', scope='partial',units='game',
                 files={d['file']:d['sha256'] for d in docs},
                 provenance=dict(geometry='Saved SOB XY; W14 lattice and provisional entry links',
                                 height='W14 PNG and SOB; no live sampling'),
                 notes=f'Wood cost {model.cost[model.wood][0] if model.wood.any() else "none"}. '
                       'Single sink, no transit through pads. No surveyed exits or live ownership.',
                 sources=['tools/bourlon_editor/survey.py','tools/bourlon2/models.py'],inactive={})
    def anchor(key):
        item = KIT['points'][key]
        obj = by_name[item['role']]
        require(obj['xyz'][:2] == item['xy'], 'binding drift')
        return dict(anchor=obj['id'],height=obj['xyz'][2])
    for node in graph['nodes']:
        i = node['id']
        node.pop('spawn',None)
        if i == goal:
            require((node.pop('x'),node.pop('y')) == GOALS[i], 'wrong sink')
            node.update(anchor(i))
    for g in GOALS:
        if g != goal:
            graph['inactive'][anchor(g)['anchor']] = 'other objective excluded from single-sink analysis'
    for k,seat in owners.items():
        name = 'm'+k[1:]
        graph['nodes'].append(dict(id=name,spawn=seat,**anchor(name)))
        graph['edges'].append(dict(a=name,b=k))  # no verified offset
    return graph


def main(tag,folder):
    from bundle import movement
    out = WORK/folder
    require(out.resolve().parent == WORK, 'use private directory')
    out.mkdir()
    paths = [MAPS/f'{TITLE}_{layer}.sob' for layer in ROLES]
    docs = [check_objects(layer) for layer in ROLES]
    wood = movement(WORK/'runs'/tag/'movement.png')
    for mode in [1,2,0]:
        model = survey(wood,mode)
        for g in GOALS:
            routes = model.solve(g,0,starts({}))
            for loss in [None,*GOALS]:
                prefix = f'{mode}-{g}-{loss or "opening"}'
                data = layers(docs,model,g,loss)
                result = editor(paths,data)
                for suffix, payload in [('layers',data),('w2',result)]:
                    (out/f'{prefix}.{suffix}.json').write_text(json.dumps(payload)+'\n')
                print(prefix, result['gate']['status'], end=' ')
                for side,r in result['objectives'][g].items():
                    print(side, round(r['cost']), r['choice'], round((r['bypass'] or {}).get('multiple',0),3), end=' ')
                    for k,cost in r['spawn_costs'].items():
                        e = 'e'+k[1:]
                        delta = dist(KIT['points'][k]['xy'],model.xy[e])
                        require(cost is not None and abs(routes[e][0]+delta-cost)<1e-4, 'W2 discrepancy')
                print()


if __name__ == '__main__':
    main(*sys.argv[1:])
