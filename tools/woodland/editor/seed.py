"""Waist import gates and unpainted XML inputs. Run with python -B -m."""
from pathlib import Path
from tools.twwf.mapio import recipe_path
import shutil
import xml.etree.ElementTree as ET

import numpy as np

from tools.woodland.terrain import D, ROOT, decode, encode, pixel, surface, zone
from .paint import TITLE

from tools.editor.verify import MAPS, WORK, check_sob, overview, pixels, require
from tools.editor.bellicourt import group, objects

CTRL = 'ALLIED_CTRL'
SHARED = 'SHARED'
STARTS = [(-3820, -11580), (4340, 11620)]
ROLES = {
    CTRL: {**{f'MARKER_PLAYER_START_{i:03d}': xy for i, xy in enumerate(STARTS)},
           **{'CAPTURE_POINT_'+D['zones'][k]['label'].upper()+'_000': tuple(xy)
              for k, xy in D['layouts']['waist'].items()}},
    SHARED: {f'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT_{i:03d}': tuple(xy)
             for i, (_, xy, _) in enumerate(D['exits'])}}


def screen(tag, step):
    run = WORK/'runs'/tag
    require(run.resolve().parent == WORK/'runs', 'not local evidence')
    steps = recipe_path('belleau', step).read_text()
    require((run/'steps').read_text() == steps, 'recipe drift')
    require('closing private session None' in (run/'console').read_text(), 'unfinished run')
    for line in steps.splitlines():
        if line.startswith('expect '):
            _, name, text = line.split(' ', 2)
            require(text in (run/(name+'.txt')).read_text(), line)
    return run


def relief(export):
    src = encode(surface())
    require(np.array_equal(src, pixels(WORK/'inputs/BW.png')), 'source drift')
    observed = pixels(export)
    # All-positive input: export includes zero (water), not just the
    # render extrema. Validate against the full water-to-peak interval.
    error = np.abs(observed-decode(src)*255/432)
    print("export levels, MAE, max", observed.min(), observed.max(), error.mean(), error.max())
    require(error.max() <= 1 and error.mean() <= .5, "unexpected height transfer")
    # UI-reported range upon reopen is 43..432. Do not refit the holdout.
    z = observed.astype(float)*432/255
    for c,r in [(333,73),(127,727),(596,578),(316,311),(531,373),(363,577)]:
        print((c,r), int(observed[r,c]), round(z[r,c],3), round(decode(src)[r,c],3))
    require(np.abs(z-decode(src)).max() < 1.7, 'recheck displayed extrema')
    return decode(src)


def lattice(x, y):
    return (x % 960, y % 1600) in [(20,1220), (500,420)]


def write(layer, z):
    sample = WORK/'reference/SkirmishTestMap/Data/Art/Maps/ServerObjects'
    example = ET.parse(sample/f'PUB_20x25_MAP_01_00_{layer}.sob')
    base = MAPS/f'{TITLE}_DRY.sob'
    check_sob(base)
    tree = ET.parse(base)
    group(tree, '143').extend(group(example, '143'))
    for name, item in objects(example):
        if name not in ROLES[layer]:
            continue
        x, y = ROLES[layer][name]
        positions = item.findall('.//MicroChunk[@Name="POSITION_DATAPACK_CHUNK"]/*')
        require(len(positions) == (1 if name.startswith('MARKER_') else 2), name)
        for i, pos in enumerate(positions):
            a, b = x+75*i, y+75*i
            c, r = pixel(a,b)
            pos.text = f'{a:.6f} {b:.6f} {z[r,c]+.01:.6f}'
        for offset in item.findall('.//MicroChunk[@Name="Z_OFFSET_DATAPACK_CHUNK"]/*'):
            offset.text = '0.010000'
        group(tree, '140').append(item)
    require(list(dict(objects(tree))) == list(ROLES[layer]), 'example mismatch')
    ET.indent(tree, space='\t')
    dest = MAPS/f'{TITLE}_SRC_{layer}.sob'
    with dest.open('xb') as out:
        tree.write(out, encoding='UTF-8', xml_declaration=True, short_empty_elements=False)
    for ext in ['.gpd','.cpd']:
        shutil.copyfile(base.with_suffix(ext), dest.with_suffix(ext))


def main():
    require(MAPS.resolve() == MAPS and not WORK.stat().st_mode & 0o077, 'private clone only')
    require(not any(p.name.upper().startswith(TITLE+'_SRC') for p in MAPS.iterdir()), 'existing source')
    screen('relief2','create')
    screen('dry','generate')
    dry = screen('roundtrip','reopen')
    z = relief(dry/'out.png')
    core = overview(WORK/'runs/dry/after.png')[16:-16,16:-16]
    require((core==1).mean() > .99 and not (core==-1).any(), 'movement')
    for xy, home in zip(STARTS,['south','north']):
        require(lattice(*xy) and zone(xy) == home, 'off grid or wrong seat')
    # Preserve the reopenable untinted TED and untouched DRY sidecars.
    with (WORK/'inputs/relief.ted').open('xb') as out:
        out.write((MAPS/(TITLE+'.ted')).read_bytes())
    for layer in ROLES:
        write(layer, z)


if __name__ == '__main__':
    main()
