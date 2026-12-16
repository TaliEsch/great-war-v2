"""Pin the lead's exact field and evidence set, not a prefix or an earlier layer."""
import hashlib
import json
import os
from pathlib import Path
import stat

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT/'work'
SOURCE = Path('/tmp/opencode/v2-w21.shf6gnkc')
PIN = "4c79f3ad7e9a81f1d5d820c13f120e3dcde689cf6d085bd9e8eb39b18b47328f"


def need(ok, message):
    if not ok:
        raise ValueError(message)


def private(p, folder=True):
    s = p.lstat()
    kind = stat.S_ISDIR(s.st_mode) if folder else stat.S_ISREG(s.st_mode) and s.st_nlink == 1
    need(p.resolve() == p and kind and s.st_uid == os.getuid() and not s.st_mode & 0o077, p)


def digest(p, size, expected):
    private(p, False)
    need(p.stat().st_size == size and hashlib.sha256(p.read_bytes()).hexdigest() == expected, p)


def verify(base):
    private(base)
    need(stat.S_IMODE(base.lstat().st_mode) == 0o700, base)
    m = base/'manifest.json'
    digest(m, 1734, PIN)
    records = json.loads(m.read_text())
    need(len(records) == 10, "missing item")
    paths = {m}
    for item in records:
        rel = Path(item['target'])
        need(not rel.is_absolute() and '..' not in rel.parts and rel.as_posix() == item['target'], rel)
        paths.add(base/rel)
        paths.update(base/p for p in rel.parents if p != Path('.'))
    need(set(base.rglob('*')) == paths, 'unexpected handoff')
    for p in paths:
        private(p, p.is_dir())
    for item in records:
        digest(base/item['target'], item['bytes'], item['sha256'])
    return records


def field(maps, preview):
    private(WORK)
    private(maps)
    private(preview)
    names = set()
    for row in verify(WORK/'original'):
        target = Path(row['target'])
        if target.parts[0] != 'Data':
            continue
        if target.suffix == '.tga':
            p = preview/target.name
        else:
            names.add(target.name)
            p = maps/target.name
        digest(p, row['bytes'], row['sha256'])
    need(len(names) == 7 and names == {p.name for p in maps.iterdir()}, 'wrong field directory')


def copy(source, destination):
    destination.parent.mkdir(parents=True, exist_ok=True)
    with destination.open('xb') as out:
        out.write(source.read_bytes())


if __name__ == '__main__':
    os.umask(0o077)
    private(WORK)
    items = verify(SOURCE)
    orig = WORK/'original'
    orig.mkdir()
    for rel in ['manifest.json']+[r['target'] for r in items]:
        copy(SOURCE/rel, orig/rel)
    for row in verify(orig):
        dest = Path(row['target'])
        if dest.parts[0] == 'Data':
            copy(orig/dest, WORK/('inputs' if dest.suffix == '.tga' else 'field')/dest.name)
    field(WORK/'field', WORK/'inputs')
    print(len(items), PIN)
