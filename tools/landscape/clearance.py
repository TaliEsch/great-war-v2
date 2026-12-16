"""Analytical setbacks in editor units; not collision or sight measurements."""
import ast
from math import dist, hypot
from pathlib import Path
import sys

from source import NAME, check, verify, WORK

ROOT = Path(__file__).resolve().parents[2]
sys.path.append(str(ROOT/'tools/editor'))
from crossing import TARGETS, ROLES, field
from survey import read_sob
import harvest


def setback(point, a, b):
    x, y = a
    dx, dy = b[0]-x, b[1]-y
    t = ((point[0]-x)*dx + (point[1]-y)*dy)/(dx*dx+dy*dy)
    t = min(1, max(0, t))
    return dist(point, (x+dx*t, y+dy*t))


def links(path):
    return zip(path, path[1:])


def layout(depth):
    # cross_stage.py:28–80. Read the literal extra pairs only; the full
    # builder would need other inputs not authorized for this checkout.
    tree = ast.parse((ROOT/'tools/editor/cross_stage.py').read_bytes())
    node, = [s.value for s in tree.body if isinstance(s, ast.Assign) and
             isinstance(s.targets[0], ast.Name) and s.targets[0].id == 'EXTRA']
    extra = ast.literal_eval(node)
    for key, x, advance in [('SOUTH', -4780, 1), ('NORTH', 4820, -1)]:
        pairs = list(enumerate((8420, -1180, -9180)))
        centres = [(x, y) for _, y in pairs]
        if depth:
            centres.extend((px, py) for _, px, py in extra[key])
        for px, py in centres:
            for sign in (-1, 1):
                yield (px+480*advance, py), (px-480*advance, py+sign*1600)


def saved(folder):
    result = {}
    for layer, expected in [('ALLIED_CTRL', TARGETS), ('SHARED', ROLES['SHARED'])]:
        doc = read_sob(folder/f'{NAME}_{layer}.sob')
        by_id = {o['id']: o for o in doc['objects']}
        check(len(by_id) == (20 if layer == 'SHARED' else 8), 'objects')
        for item in by_id.values():
            if item['type'] == 'SPAWNER':
                continue
            name = item['name']
            xy = tuple(item['xyz'][:2])
            check(expected.get(name) == xy and name not in result, 'mark drift')
            result[name] = xy
            if item['parent']:
                parent = tuple(by_id[item['parent']]['xyz'][:2])
                check(parent == tuple(v+75 for v in xy), 'parent drift')
                result[name+'+'] = parent
    check(len(result) == 28, 'missing mark')
    return result


def distances(folder, point):
    marks = saved(folder)
    graph = field.graph(field.encode(field.relief()))
    xy = {n['id']: (n['x'], n['y']) for n in graph['nodes']}
    route = [(xy[e['a']], xy[e['b']]) for e in graph['edges']]
    # survey.py: opening reserve approaches, plus the alternative shoulders.
    for i, key in enumerate(ROLES['SHARED']):
        side = 'W_' if i < 5 else 'E_'
        goal = ('Station_N','Station','Village','Bridge','Bridge_S')[i%5]
        route.append((marks[key], xy[side+goal]))
        if i%5 == 1:
            wide = (-10200 if i < 5 else 10200, -2100)
            route.extend(links([xy[side+'Village'],wide,xy[side+'Village_S']]))
            route.append((marks[key],xy[side+'Village_N']))
    roads = [harvest.ROAD, harvest.STREET, harvest.DECK, harvest.LINE, harvest.SIDING]
    # harvest.py: lanes and towpaths, including the outer bank strokes.
    lanes = [[(-3190,400),(-1580,1650),(200,1810),(1560,1590),(2700,770)],
             [(-2440,400),(-1960,-1020),(90,-1540),(1660,-900)],
             [(-1430,400),(-890,2610),(-520,7070),(-280,8600)],
             [(-4860,-5250),(-3910,-1750),(-3200,400)],
             [(3210,-2410),(3460,-5390),(3010,-6540)],
             [(-1710,8540),(-1840,7690),(-230,7540)], [(-1350,-4160),(1820,-4160)]]
    for segment in [(-4150,-8360),(-10080,-16800)]:
        for side in (-1,1):
            for offset in (1600,1765):
                lanes.append([(.045*(v+9220)+side*offset, v) for v in segment])
    def near(lines):
        return min(setback(point,a,b) for a,b in lines)
    def site(prefix):
        return min(dist(point,p) for key,p in marks.items() if key.startswith(prefix))
    x,y = point
    # Both wet reaches and walls entirely within this conservative rectangle.
    return dict(command=site('MARKER_'), claim=site('CAPTURE_'), reserve=site('REINFORCEMENT_'),
                basic=near(layout(False)), depth=near(layout(True)), route=near(route),
                road_rail=near(seg for path in roads for seg in links(path)),
                lane=near(seg for path in lanes for seg in links(path)),
                cut=hypot(max(0,abs(x)-2800),max(0,y+3400)),
                edge=min(12440-abs(x),15540-abs(y)))


if __name__ == '__main__':
    folder = WORK/'original/maps'
    verify(folder)
    for arg in sys.argv[1:]:
        p = tuple(map(float,arg.split(',')))
        print(p, {k:round(v) for k,v in distances(folder,p).items()})


def safe(values):
    # Design exclusions, not engine extents. A 250-unit visual allowance
    # around each trunk, over and above the gaps reserved for the other use.
    gaps = dict(command=2800, claim=1950, reserve=1500, basic=500, depth=500,
                route=hypot(400,400), road_rail=600, lane=180, cut=0, edge=1043)
    for kind, margin in gaps.items():
        check(values[kind] > margin + 250, 'too close: '+kind)
