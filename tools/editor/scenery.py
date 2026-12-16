"""Duplicate only the authenticated skirmish map; never work on the control."""
import os
from pathlib import Path

from cross_bundle import inventory, PRIVATE, digest, require
from crossing import create


def prepare():
    os.umask(0o077)
    files = inventory()
    work = PRIVATE/'visual'
    require(work.resolve() == work, 'link')
    work.mkdir()
    for f in files:
        path = Path(f['source'])
        if path.suffix == '.tga':
            continue
        blob = path.read_bytes()
        require(digest(blob) == f['sha256'], 'changed source')
        create(work/path.name, blob)


def visual_files():
    files = inventory()
    work = PRIVATE/'visual'
    require(work.resolve() == work and not work.stat().st_mode & 0o077, 'unsafe scenery directory')
    for item in files:
        base = Path(item['source'])
        if base.suffix == '.tga':
            continue
        actual = work/base.name
        require(actual.resolve() == actual and actual.is_file() and actual.stat().st_nlink == 1, base.name)
        blob = actual.read_bytes()
        sha = digest(blob)
        if base.suffix == '.ted':
            require(sha != item['sha256'] and len(blob) > item['bytes'], 'no new scenery')
        else:
            require(sha == item['sha256'], 'movement or gameplay list changed: '+base.name)
        item.update(source=str(actual), bytes=len(blob), sha256=sha)
    return files


def survey(saved, grid, shared, height):
    import json
    from cross_bundle import (CTRL, ROLES, TARGETS, SECTORS, field, alignment,
                              compare, pixels, regions, movement, screen)

    os.umask(0o077)
    files = visual_files()
    ted = next(f['sha256'] for f in files if f['target'].endswith('.ted'))
    evidence = {}
    for tag, recipe in [(saved,'dress'),(grid,'crosscheck'),(shared,'crossground'),(height,'crossheight')]:
        run = screen(tag, recipe, PRIVATE)
        require((run/'overlay').read_text() == 'visual\n', 'wrong map overlay')
        expected = ted if tag != saved else next(f['sha256'] for f in inventory() if f['target'].endswith('.ted'))
        require((run/'terrain.sha256').read_text().strip() == expected, 'wrong terrain')
        evidence[recipe] = run
    alignment(evidence['crosscheck']/'grid.png', TARGETS)
    original = field.encode(field.relief())
    compare(original, pixels(evidence['crossheight']/'out.png'))
    ground = evidence['crossground']
    regions(ground/'regions.png', {CTRL: TARGETS, 'SHARED': ROLES['SHARED']},
            {CTRL: [6, 7, 0, 3, 4], 'SHARED': SECTORS['SHARED']})
    movement(ground/'movement.png', original, TARGETS)
    receipt = dict(status='scenery trial only', files=files, evidence={k:str(v) for k,v in evidence.items()})
    create(PRIVATE/'visual.json', (json.dumps(receipt, indent=2)+'\n').encode())


if __name__ == '__main__':
    import sys
    if len(sys.argv) == 1:
        prepare()
    else:
        survey(*sys.argv[1:])
