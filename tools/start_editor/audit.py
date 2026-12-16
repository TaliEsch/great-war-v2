"""Explain differences from the W13 examples. No substitutions, no writes."""
import argparse
from tools.bellicourt import field, stage
from tools.bellicourt_start import check as gate
from tools.start_editor.isolate import MAPS, ROOT, inputs


def leaves(node, path=''):
    path += '/' + node.get('Name', node.tag)
    if len(node) == 0:
        text = node.text or ''
        yield path, (text if len(text) < 120 else len(text))
    for item in node:
        yield from leaves(item, path)


def inspect(name, folder):
    ctrl = stage.snapshot(gate.PRIVATE/'field')[field.OBJECTS+field.CTRL+'.sob']
    role, faction, command = gate.SEATS[name]
    ref = ROOT/'work/ref'/name.replace(field.STEM, 'FAR_HSTY_MOD_VIMY_RIDGE01')
    other = gate.parse(gate.read(ref))
    field.require(gate.signatures(other) == gate.SIGNATURES, 'unexpected reference')
    blob = gate.read(folder/name)
    root = gate.parse(blob)
    print(name, len(blob), stage.digest(blob), 'objects', len(root[4]))
    for n in root.iter('MicroChunk'):
        if n.get('Name').startswith(gate.META):
            print(n.get('Name'), n[0].text)
    print('W13 signatures:', gate.signatures(root), 'require', gate.SIGNATURES)
    raw = root.find('.//Raw').text or ''
    print('region length', len(raw), 'nonzero digits', len(raw)-raw.count('0'))
    for obj in root[4]:
        try:
            print(gate.record(obj))
        except ValueError as error:
            print('invalid object:', error)
            for k, v in leaves(obj):
                if k.split('/')[-2] in gate.OBJECT_FIELDS | {gate.GAME+'OBJECT_FACTION_NAME_MICROCHUNK', 'FACING_DATAPACK_CHUNK'}:
                    print(k, v)
        for child in obj.findall('.//Chunk[@Name="SPAWNER_OBJECT_CHUNK"]'):
            print('child', gate.record(child, True))
    # Include even apparently irrelevant constant differences for lead review.
    for i, item in enumerate(root):
        if i == 4:
            continue
        if gate.normalized(item) != gate.normalized(other[i]):
            print('shell', i, set(leaves(item)) ^ set(leaves(other[i])))
    for item, old in zip(root[4], other[4]):
        for cur, ref in zip(leaves(item), leaves(old), strict=True):
            if cur != ref and cur[0].split('/')[-2] not in gate.OBJECT_FIELDS:
                print('difference', cur, 'vs', ref)
    gate.start(root, name, gate.ground(ctrl)[role], gate.metadata(gate.parse(ctrl)))
    print(command, faction, 'individual W13 structural match only')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('seat', choices=['CP', 'ALLY'])
    p.add_argument('--scratch', help='name of private run')
    args = p.parse_args()
    inputs()
    folder = MAPS
    if args.scratch:
        field.require(args.scratch.isalnum(), 'need simple run name')
        folder = ROOT/'work/runs'/args.scratch/'final'
    inspect(f'{field.STEM}_StartObjects_{args.seat}_001.sob', folder)
