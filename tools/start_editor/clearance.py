"""Distance to W5 sketch segments, not live placement or pathfinding."""
import json
from math import dist
from tools.bellicourt import field
from tools.bellicourt_start import check as gate
from tools.start_editor.isolate import ROOT


def distance(p, a, b):
    dx, dy = b[0]-a[0], b[1]-a[1]
    t = ((p[0]-a[0])*dx + (p[1]-a[1])*dy)/(dx*dx+dy*dy)
    t = min(1, max(0, t))
    return dist(p, (a[0]+t*dx, a[1]+t*dy))


def route(case, xy, flank):
    graph = json.loads(gate.read(ROOT/f'work/survey/{case}.layers.json'))
    for layer in field.CTRL, field.SHARED:
        name = layer+'.sob'
        field.require(graph['files'][name] == field.PINS[field.OBJECTS+name][1], 'survey drift')
    points = {n['id']: (n['x'], n['y']) for n in graph['nodes'] if 'x' in n}
    print(case, flank, min((round(distance(xy, points[e['a']], points[e['b']]), 2), e['a'], e['b'])
                           for e in graph['edges'] if e['a'] in points and e['b'] in points
                           and e['a'].startswith(flank+'_')))


if __name__ == '__main__':
    gate.check(False)
    files = gate.candidate(gate.PRIVATE/'candidate')
    for name in gate.SEATS:
        flag = gate.parse(files[name])[4][1]
        child, = flag.findall('.//Chunk[@Name="SPAWNER_OBJECT_CHUNK"]')
        xy = gate.record(child, True)[3]
        print(name, xy, 'lattice', (xy[0] % 960, xy[1] % 1600), 'nearest magnet',
              min((round(dist(xy, (x, y)), 2), magnet)
                  for magnet, x, y in field.ROLES[field.SHARED].values()))
        for case in 'opening', 'shoulders':
            route(case, xy, 'W' if xy[0] < 0 else 'E')
