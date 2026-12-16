"""Preserve exactly one new editor list. No regeneration or overwrites."""
import argparse
import os
from tools.bellicourt import field, stage
from tools.bellicourt_start import check as gate
from tools.start_editor.isolate import MAPS, ROOT, inputs
from tools.start_editor.join import join


def collect(tag, seat, replaces):
    inputs()
    field.require(tag.isalnum(), 'bad tag')
    name = f'{field.STEM}_StartObjects_{seat}_001.sob'
    stem = name[:-3]
    folder = ROOT/'work/runs'/tag/'final'
    dest = gate.PRIVATE/'candidate'
    field.require(gate.read(dest/stage.FIELD) == join(), 'join drift')
    files = {stem+k: gate.read(folder/(stem+k)) for k in ('sob', 'cpd', 'gpd')}
    if replaces:
        # Preserve the first export under its run; never clobber in place.
        field.require(replaces.isalnum() and replaces != tag, 'bad preview tag')
        old = ROOT/'work/runs'/replaces
        field.require(old.resolve() == old, 'unsafe preview directory')
        for key in files:
            field.require(gate.read(MAPS/key) == gate.read(old/'final'/key), 'preview drift')
        archive = old/'preview'
        archive.mkdir()
        for key in files:
            (MAPS/key).rename(archive/key)
    for key in files:
        field.require(not (MAPS/key).exists(), 'already present')
    for key, data in files.items():
        targets = [MAPS/key]
        if key == name and replaces:
            targets.append(dest/key)
        for path in targets:
            with path.open('xb') as out:
                out.write(data)
            path.chmod(0o400)
            field.require(gate.read(path) == data, 'roundtrip')
            print(path, len(data), stage.digest(data))


if __name__ == '__main__':
    os.umask(0o077)
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('tag')
    p.add_argument('seat', choices=['CP', 'ALLY'])
    p.add_argument('--replaces', help='final only: archive this preview and include SOB in candidate')
    args = p.parse_args()
    collect(args.tag, args.seat, args.replaces)
