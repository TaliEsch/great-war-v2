"""Build fresh private editor inputs, never edit opaque layers or a prior save."""
import shutil
import xml.etree.ElementTree as ET
import sys
from field import MAPS, TITLE, WORK, ROLES, Z, height, require, dry_check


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
    ref = WORK/'reference'
    sample = ET.parse(ref/f'PUB_20x25_MAP_01_00_{layer}.sob')
    base = MAPS/f'{TITLE}_DRY.sob'
    tree = ET.parse(base)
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
            pos.text = f'{px:.6f} {py:.6f} {height(Z,(px,py))+.01:.6f}'
        for offset in item.findall('.//MicroChunk[@Name="Z_OFFSET_DATAPACK_CHUNK"]/*'):
            offset.text = '0.010000'
        group(tree, '140').append(item)
    require(list(dict(objects(tree))) == list(wanted), 'unexpected example')
    ET.indent(tree, space='\t')
    tree.write(output, encoding='UTF-8', xml_declaration=True, short_empty_elements=False)
    for suffix in ['.gpd', '.cpd']:
        shutil.copyfile(base.with_suffix(suffix), output.with_suffix(suffix))


def main(tag):
    dry_check(tag)
    require(not any(p.name.upper().startswith(TITLE+'_SRC_') for p in MAPS.iterdir()), 'keep earlier work')
    for layer in ROLES:
        seed(layer, MAPS/f'{TITLE}_SRC_{layer}.sob')


if __name__ == '__main__':
    main(*sys.argv[1:])
