"""W2 on final editor anchors; coarse overview and W14 lattice, not game pathfinding."""

from math import dist

import numpy as np
from bundle import WORK, TITLE, KIT, require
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
    model.blocked = [k for k,(x,y) in model.xy.items() if not 0 < cost[419-round(y/40),341+round(x/40)] < 10]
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
                 sources=['tools/bourlon_finish/survey.py','tools/bourlon2/models.py'],inactive={})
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


def raster(model,search):
    from tools.bourlon2.models import Grid
    grid=Grid('saddles',{},40,search)
    w=model.cost[grid.idx]
    w[w>=10]=0
    w[[0,-1],:]=w[:,[0,-1]]=0
    grid.w=w
    grid.blocked=[k for k,i in grid.start.items() if not w.ravel()[i]]
    return grid


def execute(out):
    import json
    from field import MAPS, CTRL, VARIANT
    from tools.bourlon2.models import compile_grid
    from tools.bourlon2.screen import probe,line
    from tools.bourlon2.independent import audit
    from tools.fields.intake import collect, inspect
    from gate import digest
    from masks import overview, delta
    from clearances import check
    from editor import editor
    def write(key,data):
        (out/(key+'.json')).write_text(json.dumps(data,allow_nan=False)+'\n')
    out.mkdir(mode=0o700)
    files=[MAPS/(TITLE+'_'+s+'.sob') for s in (CTRL,'SHARED')]
    docs=editor(files)['editor']
    bank=WORK/(VARIANT+'-transfer')
    manifest=bank/'manifest.json'
    payload=collect(TITLE,bank,manifest,manifest.stat().st_size,digest(manifest))
    review=inspect(TITLE,payload)
    require(not review['review'] and all(review['files'][p.name]==digest(p) for p in files), 'receipt')
    # Include even blended edges in the slow/closed scenario. Use the sealed
    # sparse export for frame registration, not a theory about the palette.
    before=overview(WORK/'sparse-transfer/movement.png')
    a=overview(bank/'movement.png')
    changed=delta(before,a)
    require(changed.any()==(VARIANT=='wood'),'layer variant')
    if changed.any():
        require((a[changed,0]==0).all() and (a[changed,2]>0).all() and
                (a[changed].sum(1)==255).all(), 'unexpected non-blue change')
    wood=check(changed)
    search=compile_grid(out)
    for label,mode in ([('control',1)] if VARIANT=='sparse' else [('costly',2),('closed',0)]):
        mesh=survey(wood,mode)
        for g in GOALS:
            expected=mesh.solve(g,0,starts({}))
            for lost in (None,*GOALS):
                name=label+'-'+g+'-'+(lost or 'opening')
                data=layers(docs,mesh,g,lost)
                report=editor(files,data)
                require(report['gate']['status']=='incomplete','unexpected gate')
                for result in report['objectives'][g].values():
                    require(result['reachable'] and None not in result['spawn_costs'].values(), 'lost route')
                    for k,v in result['spawn_costs'].items():
                        e='e'+k[1:]
                        length=dist(KIT['points'][k]['xy'],mesh.xy[e])
                        require(abs(expected[e][0]+length-v)<1e-4,'mesh vs SOB spoke')
                write(name,report)
                if not lost:
                    write(name+'-input',data)
                    print(name,[(round(r['cost']),r['choice']) for r in report['objectives'][g].values()])
        for method,model in [('mesh',mesh),('grid',raster(mesh,search))]:
            write(f'{label}-{method}-full',audit(model,{}))
            for radius in (0,1800,2200,2600):
                name=f'{label}-{method}-{radius}'
                result=probe(model,{},radius)
                line(name,result)
                write(name,result)


if __name__=='__main__':
    from field import VARIANT
    execute(WORK/(VARIANT+'-survey'))
