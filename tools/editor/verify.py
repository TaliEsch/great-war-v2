"""Read only our design, editor exports, GUI evidence and opaque file hashes."""
if __name__ == "__main__" and not __package__:
    from _cli import as_module
    as_module(__file__)

import argparse
from collections import defaultdict
import hashlib
import heapq
import json
import math
from pathlib import Path
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
from maps.quentin import field

WORK = ROOT/'work'
MAPS = WORK/'prefix/pfx/drive_c/users/steamuser/Documents/Petroglyph/TheGreatWar/Custom_Maps'
NAME = 'V2_QC_PORTAL'


def require(condition, message):
    if not condition:
        raise ValueError(message)


def distances(edges, sources, omitted=None):
    best = {}
    queue = [(0, v) for v in sources]
    heapq.heapify(queue)
    while queue:
        cost, v = heapq.heappop(queue)
        if v in best or v == omitted:
            continue
        best[v] = cost
        for w, d in edges[v]:
            if w not in best:
                heapq.heappush(queue, (cost+d, w))
    return best


def overview(path):
    # Pass pane coordinates on the fixed Xvfb layout. Colours describe the
    # rendered overview, NOT decoded movement flags. Keep cursor, blended
    # boundaries, icons and anything unclassified unknown.
    with Image.open(path) as im:
        a = np.array(im.convert('RGB').crop((101, 369, 413, 754)))
    r, g, b = a.transpose(2, 0, 1)
    edge = (r > 100) & (g < 100) & (b > 100)
    interior = (r < 50) & (g > 200) & (b < 50)
    require(edge[0].all() and edge[:, 0].all(), 'wrong overview frame')
    result = np.zeros(edge.shape, dtype='int8')
    result[interior] = 1
    result[edge] = -1
    return result


def movement(before, reopened, raster):
    # Compare away from the permanent skirt. Verify both cut segments, not
    # just sidecar churn. Grey 131 is just above z=0 in the authoring range.
    core = np.s_[16:-16, 16:-16]
    require(not np.any(before[core] == -1), 'unexpected baseline')
    z = np.asarray(Image.fromarray(raster).resize((312, 385), Image.Resampling.BICUBIC))
    wet = field.LOW + z.astype(float)*(field.HIGH-field.LOW)/255 < 0
    marked = reopened == -1
    for rows in (slice(16, 298), slice(298, -16)):
        area = (rows, slice(16, -16))
        intersection = (wet & marked)[area].sum()
        union = (wet | marked)[area].sum()
        require(union > 0 and intersection/union > .8, 'missing or displaced movement feature')
        print('movement preview overlap:', intersection, '/', union)


def routes(graph, raster, preview=None):
    nodes = {n['id']: n for n in graph['nodes']}
    goals = [i for i, n in nodes.items() if 'objective' in n]
    require(len(goals) == 3 and len(nodes) == len(graph['nodes']), 'objectives or IDs')
    edges = defaultdict(list)
    min_z, max_slope = math.inf, 0
    z = field.LOW + raster.astype(float)*(field.HIGH-field.LOW)/255
    # At most a half-cell between samples. Check the whole +/-400u square
    # corridor around each one, even on the deck and at the route joins.
    gy, gx = np.gradient(z, field.STEP)
    slope = np.hypot(gx, gy)
    cells = np.zeros(z.shape, dtype=bool)
    for e in graph['edges']:
        u, v = e['a'], e['b']
        a, b = [(nodes[i]['x'], nodes[i]['y']) for i in (u, v)]
        length = math.dist(a, b)
        require(length > 0, 'zero length')
        edges[u].append((v, length))
        edges[v].append((u, length))
        for x, y in np.linspace(a, b, 1 + math.ceil(length/20)):
            require(abs(x)+400 < 13660-1220-1043 and abs(y)+400 < 16760-1220-1043, 'boundary')
            c, r = field.pixel(x, y)
            area = np.s_[r-10:r+11, c-10:c+11]
            cells[area] = True
            min_z = min(min_z, z[area].min())
            max_slope = max(max_slope, slope[area].max())
    require(min_z > 0 and max_slope < 1, 'wet or steep corridor')
    if preview is not None:
        surveyed = np.asarray(Image.fromarray(cells).resize((312, 385), Image.Resampling.NEAREST))
        print('preview corridor pixels, unclassified:', surveyed.sum(), (preview[surveyed] == 0).sum())
        require(not np.any(preview[surveyed] == -1) and np.mean(preview[surveyed] == 1) > .98,
                'route disagrees with coarse movement overview')
    print('minimum height, max rise/run:', round(min_z, 2), round(max_slope, 3))
    for side in ['allied', 'central']:
        starts = [i for i, n in nodes.items() if n.get('spawn') == side]
        best = distances(edges, starts)
        for i in nodes:
            alternative = distances(edges, starts, omitted=i)
            require(all(g == i or g in alternative for g in goals), f'{side} depends on {i}')
        print(side, {g:round(best[g]) for g in goals})


def compare(original, exported):
    require(exported.shape == original.shape, 'wrong image dimensions')
    # Reopening a TED fits the export range to actual extrema, not the
    # original authoring limits. Keep absolute range as a separate UI check.
    lo, hi = float(original.min()), float(original.max())
    expected = (original.astype(float)-lo)*255/(hi-lo)
    delta = np.abs(exported-expected)
    print('source extrema, normalized MAE, max:', lo, hi, round(delta.mean(), 3), round(delta.max(), 3))
    require(delta.max() <= 2 and delta.mean() <= 1, 'round trip changed relief')


def pixels(path):
    with Image.open(path) as image:
        require(image.mode == 'RGB' and image.size == (field.WIDTH, field.HEIGHT), 'unexpected image')
        a = np.asarray(image)
        require(np.all(a == a[:, :, :1]), 'expected neutral height')
        return a[:, :, 0]


def artifact(path):
    require(path.resolve() == path and path.is_file() and path.stat().st_size > 0, str(path))
    data = path.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    print(path.name, len(data), digest)
    return digest


def check_sob(path):
    tree = ET.parse(path)
    require(tree.getroot().tag == 'ChunkFile', 'unexpected object format')
    for name, expected in [('MAP_WIDTH_CHUNK', [27320]), ('MAP_HEIGHT_CHUNK', [33520]),
                           ('MAP_MIN_BOUNDS_CHUNK', [-12440, -15540, 0]),
                           ('MAP_MAX_BOUNDS_CHUNK', [12440, 15540, 0])]:
        value = tree.findtext(f'.//MicroChunk[@Name="GameModeClass::{name}"]/*')
        require(value and list(map(float, value.split())) == expected, 'wrong dimensions: '+name)
    require(not tree.findall('.//String[.="MARKER_PLAYER_START"]'), 'stray control markers')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('create')
    parser.add_argument('generate')
    parser.add_argument('reopen')
    args = parser.parse_args()
    for step, tag in vars(args).items():
        here = WORK/'runs'/tag
        require(here.resolve().parent == WORK/'runs', 'not a local run')
        require((here/'steps').read_bytes() == Path(__file__).with_name(step+'.steps').read_bytes(), 'recipe drift')
        require('closing private session None' in (here/'console').read_text(), 'incomplete run')
        for line in (here/'steps').read_text().splitlines():
            if line.startswith('expect '):
                _, image, title = line.split(' ', 2)
                require(title in (here/(image+'.txt')).read_text(), line)
                with Image.open(here/(image+'.png')) as screenshot:
                    require(screenshot.size == (1600, 1050), 'wrong display')
                    screenshot.verify()
    before = (WORK/'runs'/args.generate/'confirm.txt').read_text()
    after = (WORK/'runs'/args.generate/'after.txt').read_text()
    dialog = 'Generate Default Movement Passability'
    require(dialog in before and dialog not in after, 'generation not confirmed')
    artifact(MAPS/(NAME+'.ted'))
    for layer in ('BASE', 'SHARED'):
        check_sob(MAPS/f'{NAME}_{layer}.sob')
    for ext in ['sob', 'cpd', 'gpd']:
        base, final = [artifact(MAPS/f'{NAME}_{layer}.{ext}') for layer in ('BASE', 'SHARED')]
        if ext != 'sob':
            require(base != final, 'passability data unchanged: '+ext)
    original = pixels(WORK/'inputs'/f'{NAME}.png')
    require(np.array_equal(original, field.encode(field.relief())), 'design drift')
    graph = json.loads((ROOT/'maps/quentin/portal.json').read_text())
    require(field.graph(original) == graph, 'graph drift')
    export = WORK/'runs'/args.reopen/'out.png'
    artifact(export)
    compare(original, pixels(export))
    preview = overview(WORK/'runs'/args.reopen/'movement.png')
    movement(overview(WORK/'runs'/args.generate/'before.png'), preview, original)
    routes(graph, original, preview)


if __name__ == '__main__':
    main()
