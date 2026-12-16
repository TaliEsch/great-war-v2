"""Build fresh private editor inputs, never edit opaque layers or a prior save."""
if __name__ == '__main__' and not __package__:
    from _cli import as_module
    as_module(__file__)

import shutil
import xml.etree.ElementTree as ET
from tools.editor.verify import MAPS, NAME, WORK, check_sob, field, require

TITLE = 'V2_BELLICOURT_00'
CTRL = 'CENTRAL_CTRL'
ROLES = {
    CTRL: {'MARKER_PLAYER_START_000': (8660, -380),
           'MARKER_PLAYER_START_001': (-8620, -380),
           'CAPTURE_POINT_ALLIED_01_000': (-280, 8600),
           'CAPTURE_POINT_GERMAN_01_000': (320, 400),
           'CAPTURE_POINT_GERMAN_02_000': (0, -9220)},
    'SHARED': {f'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT_{i:03d}': xy
               for i, xy in enumerate((x, y) for x in (-11920, 11920)
                                      for y in (11760, 8600, 400, -9220, -12300))}}


def group(root, name):
    return root.find(f'.//Chunk[@Name="{name}"]')


def prop(obj, name):
    return obj.find(f'.//MicroChunk[@Name="{name}"]/*')


def objects(root):
    for item in group(root, '140'):
        yield prop(item, 'NAME_DATAPACK_MICROCHUNK').text, item


def seed(layer, output):
    # Only XML object records and the AI list
    # from the matching-dimensions authoring example. No sample terrain/masks.
    ref = WORK/'reference/SkirmishTestMap/Data/Art/Maps/ServerObjects'
    sample = ET.parse(ref/f'PUB_20x25_MAP_01_00_{"ALLIED_CTRL" if layer == CTRL else layer}.sob')
    base = MAPS/f'{NAME}_SHARED.sob'
    check_sob(base)
    tree = ET.parse(base)
    z = field.LOW + field.encode(field.relief()).astype(float)*(field.HIGH-field.LOW)/255
    wanted = ROLES[layer]
    group(tree, '143').extend(group(sample, '143'))
    for name, item in objects(sample):
        if name not in wanted:
            continue
        x, y = wanted[name]
        # In this sample each magnet or claim is a child of a SPAWNER.
        # The nested target position comes first in document order.
        # Keep it beside its parent, including in the XML before first open.
        for i, pos in enumerate(item.findall('.//MicroChunk[@Name="POSITION_DATAPACK_CHUNK"]/*')):
            px, py = x + i*75, y + i*75
            c, r = field.pixel(px, py)
            pos.text = f'{px:.6f} {py:.6f} {z[r,c]+.01:.6f}'
        for offset in item.findall('.//MicroChunk[@Name="Z_OFFSET_DATAPACK_CHUNK"]/*'):
            offset.text = '0.010000'
        group(tree, '140').append(item)
    require(list(dict(objects(tree))) == list(wanted), 'unexpected example')
    ET.indent(tree, space='\t')
    tree.write(output, encoding='UTF-8', xml_declaration=True, short_empty_elements=False)
    for suffix in ['.gpd', '.cpd']:
        shutil.copyfile(base.with_suffix(suffix), output.with_suffix(suffix))


def main():
    require(MAPS.resolve() == MAPS and not WORK.stat().st_mode & 0o077, 'use fresh private clone')
    require(not any(p.name.upper().startswith('V2_BELLICOURT') for p in MAPS.iterdir()), 'keep earlier work')
    shutil.copyfile(MAPS/f'{NAME}.ted', MAPS/f'{TITLE}.ted')
    for layer in ROLES:
        seed(layer, MAPS/f'{TITLE}_SRC_{layer}.sob')


if __name__ == '__main__':
    main()
