"""Audit saved Waist against authoring evidence, not hidden masks or a running game."""
import argparse
import hashlib
import json
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

from .paint import preview
from .seed import (CTRL, D, MAPS, ROLES, SHARED, TITLE, WORK, lattice, objects,
                   relief, require, screen, zone)
from tools.editor.bellicourt import prop
from tools.editor.bundle import patch
from tools.editor.survey import read_sob

ORDER = ['A','B','X','Y','south','north']
NAMES = ['Capturable_Region_'+D['zones'][k]['label'] for k in ORDER]


def inventory(layer, suffix, count):
    path = MAPS/f'{TITLE}_{suffix}.sob'
    data = read_sob(path)
    require(data['size'] == [27320,33520] and data['bounds'] == [[-12440,-15540],[12440,15540]]
            and data['region_grid'] == dict(columns=683, rows=838, cell=40), 'wrong frame')
    require(data['regions'] == NAMES[:count], f"wrong regions: {data['regions']}")
    objs = {obj['id']: obj for obj in data['objects']}
    require(len(objs) == (10 if layer == CTRL else 20), 'wrong count')
    by_name = {obj['name']: obj for obj in objs.values()}
    records = dict(objects(ET.parse(path)))
    for name, xy in ROLES[layer].items():
        obj = by_name[name]
        require(obj['type'] == name[:-4] and obj['xyz'][:2] == list(xy), name)
        if name.startswith('MARKER_'):
            facing = prop(records[name], 'FACING_DATAPACK_CHUNK').text
            require(list(map(float, facing.split())) == [0, 0, 45.010986], 'start rotated')
            require(obj['faction'] == 'HUMANPLAYER' and obj['parent'] is None and lattice(*xy), name)
        else:
            flag = objs[obj['parent']]
            faction = 'ENEMYPLAYER' if layer == CTRL else 'ENVIRONMENTPLAYER'
            require(flag['type'] == 'SPAWNER' and flag['faction'] == faction, 'wrong flag')
            require(flag['xyz'][:2] == [c+75 for c in xy], 'detached flag')
        print(obj['id'], name, obj['xyz'], zone(xy))
    return data


def alignment(path):
    a = np.asarray(Image.open(path).convert('RGB'), dtype=int)
    for key, (x, y) in ROLES[CTRL].items():
        i, j = round(1067+.03796*x), round(828-.03796*y)
        area = a[j-4:j+5, i-4:i+5]
        if key.startswith('MARKER_'):
            m = (area[:,:,2]-area[:,:,0] > 35) & (area[:,:,2] > 135)
        else:
            m = (area == [0,122,0]).all(axis=-1)
        print(i, j, key, m.sum())
        require(m.sum() >= 2, 'control not visible near '+key)


def files(shared=SHARED):
    yield MAPS/(TITLE+'.ted'), 'Maps'
    for layer in [CTRL, shared]:
        for ext in ['sob', 'cpd', 'gpd']:
            yield MAPS/f'{TITLE}_{layer}.{ext}', 'Maps/'+('ServerObjects' if ext == 'sob' else 'Passability')
    yield WORK/'inputs'/(TITLE+'.tga'), 'Textures/SRGB'


def manifest(shared=SHARED):
    records = []
    for f, folder in files(shared):
        require(f.resolve() == f and f.is_file() and f.stat().st_nlink == 1 and f.stat().st_size, str(f))
        records.append(dict(source=str(f), target=f'Data/Art/{folder}/{f.name}', bytes=f.stat().st_size,
                            sha256=hashlib.sha256(f.read_bytes()).hexdigest()))
    if shared != SHARED:
        return dict(status='editor checkpoint only; DO NOT DEPLOY', deployable=False,
                    painted=ORDER[:2], missing=ORDER[2:], files=records)
    return dict(battle='Belleau Wood', period='June 1918 composite', player='Faction1',
                status='private editor candidate; no deployment, registration, layouts or gameplay proof',
                MapFileName=TITLE+'.ted', PreviewLoadingTextureName=TITLE+'.tga',
                ServerObjectFileName=TITLE+'_'+CTRL+'.sob', ArtServerObjectFileName=TITLE+'_SHARED.sob',
                PassabilityFilePrefix=TITLE+'_SHARED', files=records)


LEGEND = [(181,230,29), (179,255,255), (213,162,213), (136,0,21), (94,72,0), (202,156,0)]
MOVE = (101,369,413,754)
TERRITORY = (104,521,410,898)


def panel(path, box):
    with Image.open(path) as im:
        return np.asarray(im.convert('RGB').crop(box))


def verify_regions(a, count=6):
    present = {}
    for i, key in enumerate(ORDER):
        mask = (a == LEGEND[i]).all(axis=-1)
        if i >= count:
            require(not mask.any(), 'unexpected '+key)
            continue
        present[key] = int(mask.sum())
        # Intended region cores and allowable perimeter. No assumptions about
        # subpixel fill or stacking. White viewport glyphs are unknowns.
        l,b,r,t = D['zones'][key]['box']
        x = (np.arange(306)-152.5)*27320/306
        y = (188-np.arange(377))[:,None]*33520/377
        inside = (x >= max(-12200,l+450)) & (x <= min(12200,r-450)) & (y >= max(-15300,b+450)) & (y <= min(15300,t-450))
        require(mask[inside].mean() > .99, 'missing region core '+key)
        outside = (x < l-420) | (x > r+420) | (y < b-420) | (y > t+420)
        require(not mask[outside].any(), 'overrun '+key)
    for layer, roles in ROLES.items():
        for name, pt in roles.items():
            key = zone(pt)
            i = ORDER.index(key)
            if i >= count:
                continue
            for d in ([0] if name.startswith('MARKER_') else [0,75]):
                tile = patch(a, pt[0]+d, pt[1]+d)
                hit = (tile == LEGEND[i]).all(axis=-1)
                require(hit[3,3] and hit.mean() >= .75 and (tile[~hit] >= LEGEND[i]).all() and
                        not any((tile[~hit] == c).all(axis=-1).any() for c in LEGEND), name)
    print('region pixels:', present)


def same_regions(a, b):
    # A moving viewport mark in the outer skirt columns can toggle opaque
    # white on black. Never exempt a territory colour, even in the skirt.
    delta = (a != b).any(axis=-1)
    print('region delta, including frame:', delta.sum(), '/', delta.size)
    require(not delta[:,3:-1].any(), 'territory changed away from frame')
    for image in (a,b):
        changed = image[delta]
        require(((changed == 0).all(axis=1) | (changed == 255).all(axis=1)).all(),
                'territory change in frame')


def movement(a):
    band, clear, skirt = [(a == color).all(axis=-1) for color in
                          [(18,52,86), (0,255,0), (188,0,188)]]
    # Viewport outline can occlude the outermost pixels. Demand solid inner
    # skirt strips, away from corners, and no known movement in the skirt.
    for mask in [skirt, skirt.T]:
        require(mask[3:10,14:-14].all() and mask[-10:-3,14:-14].all(), 'skirt')
    for mask in [clear | band, (clear | band).T]:
        require(not mask[:12].any() and not mask[-12:].any(), 'skirt encroachment')
    require(not skirt[15:-15,15:-15].any(), 'interior Impassable')
    for key, pt, exit_ in D['exits']:
        for d in (0,75):
            require(patch(band, pt[0]+d, pt[1]+d).mean() > .95, f'magnet off band {pt}')
        require(patch(clear, *exit_, radius=2).all(), 'blocked exit '+key)
    for pt in ROLES[CTRL].values():
        require(patch(clear,*pt).mean() > .95, 'blocked control')
    require(band[16:369,17:22].all() and band[16:369,290:295].all() and
            band[16:21,17:295].all() and band[364:369,17:295].all(), 'broken perimeter')
    print('south skirt-adjacent clear (check in play):', int(clear[370].sum()))
    print('zone, clear, skirt:', *(int(x.sum()) for x in (band,clear,skirt)))
    # Interior mesh: sample each link at <=20 units. No magnet stubs here:
    # each would enter the blue strip where ordinary travel is not evidenced.
    from tools.woodland.access import graph
    from tools.woodland.terrain import decode, encode, surface
    g = graph('waist', decode(encode(surface())))
    nodes = {n['id']: np.array([n['x'], n['y']]) for n in g['nodes']}
    samples = np.zeros_like(clear)
    for edge in g['edges']:
        p, q = (nodes[edge[k]] for k in ('a','b'))
        n = int(np.ceil(np.linalg.norm(p-q)/20))+1
        x,y = np.linspace(p,q,n).T
        cols = np.rint(155.5+x*312/27320).astype(int)
        rows = np.rint(192-y*385/33520).astype(int)
        for j in range(-2,3):
            for i in range(-2,3):
                samples[rows+j,cols+i] = True
    print('interior links, pixels, unknown:',len(g['edges']), samples.sum(), (~clear & samples).sum())
    require(not (samples & (band | skirt)).any() and clear[samples].mean() > .998, 'obstructed mesh')


def main():
    parser = argparse.ArgumentParser()
    for name in ('grid','three','named','zoned','south','west','claims','homes','far','final'):
        parser.add_argument(name)
    parser.add_argument('export', nargs='?')
    parser.add_argument('--write', action='store_true')
    args = parser.parse_args()
    require(MAPS.resolve() == MAPS and not WORK.stat().st_mode & 0o077, 'private clone required')
    screen('tint','tint')
    screen('control','control')
    alignment(screen(args.grid,'grid')/'grid.png')
    inventory(CTRL,CTRL,0)
    for tag, recipe, suffix, count in [(args.three,'first','THREE',3),(args.named,'second','NAMED',6),
                                       (args.zoned,'zone','ZONED',6),(args.south,'claims','SOUTH',6),
                                       (args.west,'north','WEST',6),(args.claims,'east','CLAIMS',6),
                                       (args.homes,'homes','BASES',6),(args.far,'far',SHARED,6)]:
        screen(tag,recipe)
        inventory(SHARED,suffix,count)
    prior = None
    for tag, name, count in [(args.south,'allied2',2),(args.west,'german1',3),
                              (args.claims,'german2',4),(args.homes,'south',5),(args.far,'north',6)]:
        folder = WORK/'runs'/tag
        if prior is not None:
            same_regions(panel(folder/'before.png',TERRITORY), prior)
        prior = panel(folder/(name+'.png'),TERRITORY)
        verify_regions(prior,count)
    final = screen(args.final,'finalcheck')
    move = panel(final/'movement.png', MOVE)
    territory = panel(final/'regions.png', TERRITORY)
    same_regions(territory, panel(WORK/'runs'/args.far/'north.png', TERRITORY))
    saved = panel(WORK/'runs'/args.zoned/'ring.png', MOVE)
    delta = (move != saved).any(axis=-1)
    print('movement delta, including frame:', delta.sum(), '/', delta.size)
    require(not delta[3:-3,3:-3].any(), 'movement changed')
    for image in (move, saved):
        colors = {tuple(row) for row in image[delta]}
        require(colors <= {(0,0,0), (255,255,255), (188,0,188)}, 'movement in frame')
    movement(move)
    for i, color in enumerate(LEGEND):
        y = 137+17*i
        swatch = panel(final/'regions.png',(27,y-6,40,y+6))
        require((swatch == color).all(axis=-1).sum() > 40, 'legend '+ORDER[i])
    verify_regions(territory)
    export = (screen(args.export,'heightcheck') if args.export else screen('roundtrip','reopen'))/'out.png'
    relief(export)
    require(export.read_bytes() == (screen('roundtrip','reopen')/'out.png').read_bytes(), 'height drift')
    result = manifest()
    if not args.export:
        result.update(status='reopened editor checkpoint; final height re-export outstanding; do not deploy',
                      deployable=False)
        require(result['files'][0]['sha256'] == '75712e5f5d01a26f366beef88199c51994d0f6b39593ce7b248d406e5d569aa5',
                'terrain changed since SOUTH')
    with Image.open(result['files'][-1]['source']) as tga:
        require(tga.size == (1024,1024) and tga.mode == 'RGBA' and
                np.array_equal(np.asarray(tga), np.asarray(preview())), 'preview drift')
    print(json.dumps(result, indent=2))
    if args.write:
        name = 'waist.json' if args.export else 'waist-reopened.json'
        with (WORK/name).open('x') as f:
            json.dump(result, f, indent=2)
            f.write('\n')


if __name__ == '__main__':
    main()
