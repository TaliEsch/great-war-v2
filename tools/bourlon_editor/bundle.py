"""Check Bourlon Wood against the final private editor evidence. No binary decoding."""
import sys
import hashlib
import json
from pathlib import Path
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

from field import ROOT, WORK, MAPS, KIT, Z, ROLES, CTRL, TITLE, height, require, relief
from seed import objects, prop
sys.path.insert(0, str(ROOT/'tools/maps'))
from editor import read_sob
from start_alignment import nearest
from tools.bourlon2.build import preview, earth

NAMES = [f'Capturable_Region_{name}' for name in
         ['Allied_01', 'Allied_02', 'Allied_03', 'German_01', 'German_02', 'German_03',
          'Allied_Home', 'German_Home']]
SECTORS = {CTRL: [6, 7, 0, 1, 3, 4], 'SHARED': [6, 6, 6, 7, 7, 7, 0, 1, 3, 4]}


def inputs():
    yield MAPS/(TITLE+'.ted'), 'Maps'
    for layer in ROLES:
        for ext in ['sob', 'cpd', 'gpd']:
            yield MAPS/f'{TITLE}_{layer}.{ext}', 'Maps/'+('ServerObjects' if ext == 'sob' else 'Passability')
    yield WORK/'inputs'/(TITLE+'.tga'), 'Textures/SRGB'


def check_objects(layer, suffix=None):
    path = MAPS/f'{TITLE}_{suffix or layer}.sob'
    data = read_sob(path)
    require(data['size'] == [27320, 33520] and data['bounds'] == [[-12440,-15540],[12440,15540]] and
            data['region_grid'] == dict(columns=683, rows=838, cell=40), 'unexpected frame')
    require(data['regions'] == (NAMES if layer == 'SHARED' else []), 'region declaration drift')
    objs = {obj['id']: obj for obj in data['objects']}
    require(len(objs) == (10 if layer == CTRL else 20), 'wrong object count')
    by_name = {obj['name']: obj for obj in objs.values()}
    records = dict(objects(ET.parse(path)))
    for name, xy in ROLES[layer].items():
        obj = by_name[name]
        require(obj['type'] == name[:-4] and obj['xyz'][:2] == list(xy), name)
        print(name, obj['xyz'], 'design Z', height(Z,xy))
        require(abs(obj['xyz'][-1]-height(Z,xy)) < 6, 'check Z '+name)
        if name.startswith('MARKER_'):
            require(nearest(xy)[0][0] == 0, 'not on triangle grid')
            facing = prop(records[name], 'FACING_DATAPACK_CHUNK').text
            require(list(map(float, facing.split())) == [0, 0, 45.010986], 'start rotated')
            x, y = xy
            require(obj['faction'] == 'HUMANPLAYER' and obj['parent'] is None, 'marker role')
            require((x % 960, y % 1600) == (20,1220), 'start moved off target lattice')
        else:
            flag = objs[obj['parent']]
            faction = 'ENEMYPLAYER' if layer == CTRL else 'ENVIRONMENTPLAYER'
            require(flag['type'] == 'SPAWNER' and flag['faction'] == faction, 'wrong flag')
            print('    flag', flag['xyz'], 'design Z', height(Z,flag['xyz'][:2]))
            require(abs(flag['xyz'][-1]-height(Z,flag['xyz'][:2])) < 6, 'flag Z '+name)
            require(flag['xyz'][:2] == [c+75 for c in xy], 'detached flag')
    return data


def screen(tag, step):
    run = WORK/'runs'/tag
    require(run.resolve().parent == WORK/'runs', 'not a private run')
    recipe = Path(__file__).with_name(step+'.steps')
    require((run/'steps').read_bytes() == recipe.read_bytes(), 'recipe mismatch')
    require('closing private session None' in (run/'console').read_text(), 'unfinished run')
    return run


def alignment(grid):
    a = np.array(Image.open(grid).convert('RGB'), dtype=int)
    for key, (x, y) in ROLES[CTRL].items():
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


def regions(path):
    im = Image.open(path).convert('RGB')
    a = np.asarray(im.crop((104,521,410,898)))
    colors = [(181,230,29), (179,255,255), (213,162,213), (136,0,21), (94,72,0),
              (202,156,0), (18,92,40), (0,121,121)]
    for i, color in enumerate(colors):
        y = 137+17*i
        swatch = np.asarray(im.crop((27,y-6,40,y+6)))
        require((swatch == color).all(axis=-1).sum() > 40, 'legend '+str(i))
    for layer, names in ROLES.items():
        for name, region in zip(names, SECTORS[layer], strict=True):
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
    for i in (2,5):
        require(not (a == colors[i]).all(axis=-1).any(), 'unexpected painted region')
    print('region pixels:', [(a == color).all(axis=-1).sum().item() for color in colors])
    for role, (name,x,y,right,top) in KIT['plan']['regions'].items():
        i = NAMES.index('Capturable_Region_'+name)
        def corner(east,north):
            return round(153+east*306/27320), round(188.5-north*377/33520)
        left, row = corner(x,top)
        end, last = corner(right,y)
        core = a[row+3:last-3,left+3:end-3]
        require((core == colors[i]).all(axis=-1).mean() > .99, 'missing sector '+role)
    painted = np.stack([(a == c).all(axis=-1) for c in colors]).any(axis=0)
    require(not painted[185:192].any() and not painted[85:290,152:154].any(), 'gap closed')


def manifest():
    records = []
    for f, folder in inputs():
        require(f.resolve() == f and f.is_file() and f.stat().st_size, str(f))
        records.append(dict(source=str(f), target=f'Data/Art/{folder}/{f.name}', bytes=f.stat().st_size,
                            sha256=hashlib.sha256(f.read_bytes()).hexdigest()))
    return dict(battle='Bourlon Wood', date='1917-11-23/24', mode='skirmish',
                status='editor candidate; no deployment, registration or game verification',
                MapFileName=TITLE+'.ted', PreviewLoadingTextureName=TITLE+'.tga',
                ServerObjectFileName=TITLE+'_'+CTRL+'.sob', ArtServerObjectFileName=TITLE+'_SHARED.sob',
                PassabilityFilePrefix=TITLE+'_SHARED', files=records)



def bands(a):
    zone, pit, clear, skirt = [(a == color).all(axis=-1) for color in
                               [(18,52,86), (2,232,148), (0,255,0), (188,0,188)]]
    print('zone, pit, clear, skirt:', *(int(x.sum()) for x in (zone,pit,clear,skirt)))
    require(skirt[0].all() and skirt[-1].all() and skirt[:,0].all() and skirt[:,-1].all(), 'skirt')
    require(not pit.any() and not skirt[15:-15,15:-15].any(), 'interior block')
    require(not zone[29:-29,29:-29].any(), 'excess zone')
    for i, (x,y) in enumerate(ROLES['SHARED'].values()):
        for d in (0,75):
            require(patch(zone,x+d,y+d).mean()>.95, f'magnet off band {i} {d}')
        u,v = KIT['points'][f'e{i}']['xy']
        require(patch(clear,u,v,5).all(), 'blocked adjacent shoulder '+str(i))
    for name, (x,y) in ROLES[CTRL].items():
        r = 17 if name.startswith('MARKER_') else 8
        require(patch(clear,x,y,r).mean()>.99, 'blocked start or point '+name)
    for view in (zone,zone.T):
        require(view[16:-16,17:23].all() and view[16:-16,-23:-17].all(), 'ring incomplete')
    return clear
