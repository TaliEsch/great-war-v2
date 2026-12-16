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


if __name__ == '__main__':
    prepare()
