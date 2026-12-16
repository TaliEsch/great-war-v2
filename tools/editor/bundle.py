"""Check Bellicourt against the final private editor evidence. No binary decoding."""
if __name__ == '__main__' and not __package__:
    from _cli import as_module
    as_module(__file__)

import argparse
import hashlib
import json
from pathlib import Path
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

from tools.editor.verify import WORK, MAPS, field, require, compare, pixels, routes
from tools.editor.bellicourt import TITLE, CTRL, ROLES, objects, prop
from tools.editor.survey import read_sob
from maps.quentin import tint

NAMES = [f'Capturable_Region_{name}' for name in
         ['Allied_01', 'Allied_02', 'Allied_03', 'German_01', 'German_02', 'German_03',
          'Allied_Home', 'German_Home']]
SECTORS = {CTRL: [7, 6, 0, 3, 4], 'SHARED': [6, 0, 6, 6, 6, 7, 7, 3, 4, 7]}


def inputs():
    yield MAPS/(TITLE+'.ted'), 'Maps'
    for layer in ROLES:
        for ext in ['sob', 'cpd', 'gpd']:
            yield MAPS/f'{TITLE}_{layer}.{ext}', 'Maps/'+('ServerObjects' if ext == 'sob' else 'Passability')
    yield WORK/'inputs'/(TITLE+'.tga'), 'Textures/SRGB'


def check_objects(layer):
    path = MAPS/f'{TITLE}_{layer}.sob'
    data = read_sob(path)
    require(data['size'] == [27320, 33520] and data['bounds'] == [[-12440,-15540],[12440,15540]] and
            data['region_grid'] == dict(columns=683, rows=838, cell=40), 'unexpected frame')
    require(data['regions'] == (NAMES if layer == 'SHARED' else []), 'region declaration drift')
    objs = {obj['id']: obj for obj in data['objects']}
    require(len(objs) == (8 if layer == CTRL else 20), 'wrong object count')
    by_name = {obj['name']: obj for obj in objs.values()}
    records = dict(objects(ET.parse(path)))
    for name, xy in ROLES[layer].items():
        obj = by_name[name]
        require(obj['type'] == name[:-4] and obj['xyz'][:2] == list(xy), name)
        if name.startswith('MARKER_'):
            facing = prop(records[name], 'FACING_DATAPACK_CHUNK').text
            require(list(map(float, facing.split())) == [0, 0, 45.010986], 'start rotated')
            x, y = xy
            require(obj['faction'] == 'HUMANPLAYER' and obj['parent'] is None, 'marker role')
            require((x % 960, y % 1600) == (20,1220), 'start moved off target lattice')
        else:
            flag = objs[obj['parent']]
            faction = 'ENEMYPLAYER' if layer == CTRL else 'ENVIRONMENTPLAYER'
            require(flag['type'] == 'SPAWNER' and flag['faction'] == faction, 'wrong flag')
            require(flag['xyz'][:2] == [c+75 for c in xy], 'detached flag')
    return data


def screen(tag, step, work=WORK):
    run = work/'runs'/tag
    require(run.resolve().parent == work/'runs', 'not a private run')
    recipe = Path(__file__).with_name(step+'.steps')
    expected = recipe.read_bytes()
    if (run/"overlay").exists() and step in ("crosscheck", "crossground", "crossheight"):
        from tools.editor.reopen import read_only
        expected = read_only(recipe).encode()
    require((run/"steps").read_bytes() == expected, "recipe mismatch")
    require('closing private session None' in (run/'console').read_text(), 'unfinished run')
    return run


def alignment(grid, controls=ROLES[CTRL]):
    a = np.array(Image.open(grid).convert('RGB'), dtype=int)
    for key, (x, y) in controls.items():
        i, j = round(1067+.03796*x), round(828-.03796*y)
        area = a[j-4:j+5, i-4:i+5]
        if key.startswith('MARKER_'):
            m = (area[:,:,2]-area[:,:,0] > 35) & (area[:,:,2] > 135)
        else:
            m = (area == [0,122,0]).all(axis=-1)
        require(m.sum() >= 2, 'control not visible near '+key)


def patch(a, x, y, radius=3):
    h, w = a.shape[:2]
    i, j = round((w-1)/2+x*w/27320), round((h-1)/2-y*h/33520)
    return a[j-radius:j+radius+1,i-radius:i+radius+1]


def regions(path, roles=ROLES, sectors=SECTORS):
    im = Image.open(path).convert('RGB')
    a = np.asarray(im.crop((104,521,410,898)))
    colors = [(181,230,29), (179,255,255), (213,162,213), (136,0,21), (94,72,0),
              (202,156,0), (18,92,40), (0,121,121)]
    for i, color in enumerate(colors):
        y = 137+17*i
        swatch = np.asarray(im.crop((27,y-6,40,y+6)))
        require((swatch == color).all(axis=-1).sum() > 40, 'legend '+str(i))
    for layer, names in roles.items():
        for name, region in zip(names, sectors[layer], strict=True):
            x, y = names[name]
            for offset in [0,75]:
                sample = patch(a, x+offset, y+offset)
                matches = (sample == colors[region]).all(axis=-1)
                # A white viewport glyph may overlap the rim of a patch.
                # Never accept a missing centre or colours from a different
                # region as glyph pixels. Keep at least 3/4 direct evidence.
                unknown = ~matches
                require(matches[3,3] and matches.mean() >= .75 and
                        (sample[unknown] >= colors[region]).all() and
                        not any((sample[unknown] == c).all(axis=-1).any() for c in colors),
                        'region '+name)
    # Guard the connecting runs as well as the anchor patches. A dot at each
    # end would verify the anchors but silently leave the wrong trench area.
    # Coordinates within the 306x377 overview; leave blended borders out.
    for region, rects in {
        0: [(17,73,165,111)],
        3: [(142,161,182,206), (142,159,289,168), (279,161,289,206)],
        4: [(142,278,289,312)],
        6: [(17,17,119,60), (17,125,119,359)],
        7: [(187,17,288,146), (195,181,266,220), (187,220,288,263), (187,326,288,359)]
    }.items():
        for x, y, right, bottom in rects:
            core = a[y:bottom,x:right]
            require((core == colors[region]).all(axis=-1).mean() > .99, 'missing sector '+str(region))
    for i in (1,2,5):
        require(not (a == colors[i]).all(axis=-1).any(), 'unexpected painted region')
    print('region pixels:', [(a == color).all(axis=-1).sum().item() for color in colors])


def manifest():
    records = []
    for f, folder in inputs():
        require(f.resolve() == f and f.is_file() and f.stat().st_size, str(f))
        records.append(dict(source=str(f), target=f'Data/Art/{folder}/{f.name}', bytes=f.stat().st_size,
                            sha256=hashlib.sha256(f.read_bytes()).hexdigest()))
    return dict(battle='St Quentin Canal', date='1918-09-29', player='Faction2',
                status='editor candidate; no deployment, registration or game verification',
                MapFileName=TITLE+'.ted', PreviewLoadingTextureName=TITLE+'.tga',
                ServerObjectFileName=TITLE+'_'+CTRL+'.sob', ArtServerObjectFileName=TITLE+'_SHARED.sob',
                PassabilityFilePrefix=TITLE+'_SHARED', files=records)


def movement(path, raster, controls=ROLES[CTRL]):
    im = Image.open(path).convert('RGB')
    a = np.asarray(im.crop((101,369,413,754)))
    zone, pit, clear, skirt = [(a == color).all(axis=-1) for color in
                               [(18,52,86), (2,232,148), (0,255,0), (188,0,188)]]
    require(skirt[0].all() and skirt[-1].all() and skirt[:,0].all() and skirt[:,-1].all(), 'skirt')
    require(not skirt[15:-15,15:-15].any(), 'interior Impassable')
    # Check both the child and its parent. The overview can't prove a valid exit.
    for x, y in ROLES['SHARED'].values():
        for d in (0,75):
            require(patch(zone, x+d, y+d).mean() > .95, f'magnet off band {x} {y}')
        require(patch(clear, np.sign(x)*10300, y).all(), 'blocked adjacent shoulder')
    for x, y in controls.values():
        require(patch(clear, x, y).mean() > .95, 'blocked start or point')
    require(zone[45:-45,17:23].all() and zone[45:-45,290:296].all() and
            zone[16:22,40:-40].all(), 'missing west/east/north band')
    for span in (slice(40,128), slice(181,272)):
        require(zone[363:369,span].all(), 'south band')
    # Trace both banks, continuous dry crossing, and no shortcut around
    # the southern cap. Unknown boundary pixels are not evidence either way.
    require(clear[235:351,114:123].all() and clear[235:351,189:198].all(), 'banks')
    require(clear[283:311,44:268].all(), 'deck')
    require(pit[247:263,148:166].all() and pit[331:371,145:163].all(), 'cut')
    tunnel = np.s_[60:228,129:173]
    # The viewport icon obscures up to 65 pixels in the short layout.
    require(clear[tunnel].mean() > .99 and not (pit | zone | skirt)[tunnel].any(), 'tunnel')
    print('zone, pit, clear, skirt:', *(int(x.sum()) for x in (zone,pit,clear,skirt)))
    preview = np.zeros(zone.shape, dtype='int8')
    preview[clear] = 1
    preview[pit | zone | skirt] = -1
    routes(field.graph(raster), raster, preview)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('grid')
    parser.add_argument('recheck')
    parser.add_argument('heightcheck')
    args = parser.parse_args()
    require(WORK.resolve() == WORK and not WORK.stat().st_mode & 0o077, 'private work required')
    alignment(screen(args.grid, 'grid')/'grid.png')
    run = screen(args.recheck, 'finalcheck')
    original = field.encode(field.relief())
    compare(original, pixels(screen(args.heightcheck, 'heightcheck')/'out.png'))
    for layer in ROLES:
        check_objects(layer)
    regions(run/'regions.png')
    movement(run/'movement.png', original)
    result = manifest()
    tga = Image.open(result['files'][-1]['source'])
    require(tga.size == (1024,1024) and tga.mode == 'RGBA' and
            np.array_equal(np.asarray(tga), np.asarray(tint.preview())), 'preview drift')
    print(json.dumps(result, indent=2))
    with (WORK/'bellicourt.json').open('x') as f:
        json.dump(result, f, indent=2)
        f.write('\n')


if __name__ == '__main__':
    main()
