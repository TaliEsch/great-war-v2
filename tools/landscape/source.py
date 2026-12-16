"""One sealed Autumn skirmish input; separate, never recycled writer directories."""
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import sys

DROP = Path('/tmp/opencode/v2-w17.ji887w98')
MANIFEST = '80efaecfaa53cdefb03f9bb17f8249dc8a3fe3690d8ffa675509ac6833ef6245'
TED = '25c42fef6fd4ea89d084f85a733f6c5b7b553300a5b9bfea32de8af59ca5959f'
NAME = 'V2_BELLICOURT_00'
WORK = Path.cwd()/'work'
DATA = frozenset('CONFIG MAPS MODELS MOVIES MUSIC SFX2D_ALL SFX2D_DE-DE SFX2D_EN-US SFX2D_ES-ES SFX2D_FR-FR SFX2D_RU-RU SFX3D SHADERS TEXTURES1 TEXTURES2 TEXTURES3 TEXTURES4'.split())


def check(test, error):
    if not test:
        raise SystemExit(error)


def private(p, directory=False):
    check(p.is_absolute() and p.resolve(strict=True) == p, 'path: '+str(p))
    s = p.lstat()
    check(s.st_uid == os.getuid() and not s.st_mode & 0o077 and
          (stat.S_ISDIR(s.st_mode) if directory else stat.S_ISREG(s.st_mode) and s.st_nlink == 1),
          'not private: '+str(p))


def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def verify_data(d):
    check(d.resolve(strict=True) == d and d.is_dir(), 'unsafe Data root')
    check({p.name for p in d.iterdir()} == {n+'.MEG' for n in DATA} | {'MEGAFILES.XML'}, 'unexpected Data inventory')
    for p in d.iterdir():
        check(p.is_file() and not p.is_symlink() and p.stat().st_uid == os.getuid(), 'unsafe data file')


def manifest(root):
    private(root, True)
    record = root/'manifest.json'
    private(record)
    check(record.stat().st_size == 1453 and digest(record) == MANIFEST, 'not the lead manifest')
    rows = json.loads(record.read_bytes())
    check(len(rows) == 8 and rows[0]['sha256'] == TED and 'ALLIED_CTRL.sob' in rows[1]['target'], 'wrong season or roles')
    return rows


def verify(folder, terrain=TED):
    private(WORK, True)
    rows = manifest(WORK/'original')
    private(folder, True)
    names = [Path(r['target']).name for r in rows]
    check(set(p.name for p in folder.iterdir()) == set(names), 'extra or missing files')
    for i, (r, name) in enumerate(zip(rows, names, strict=True)):
        p = folder/name
        private(p)
        check(digest(p) == (r['sha256'] if i else terrain), 'map drift: '+name)
    return rows


def copy(folder):
    root = WORK/'original'
    rows = verify(root/'maps')
    folder.mkdir(mode=0o700)
    for row in rows:
        p = folder/Path(row['target']).name
        with p.open('xb') as out:
            out.write((root/'maps'/p.name).read_bytes())
    verify(folder)


def ingest():
    private(WORK, True)
    rows = manifest(DROP)
    paths = {DROP/r['target'] for r in rows} | {DROP/'manifest.json'}
    dirs = {p for path in paths for p in path.parents if DROP in p.parents}
    check(set(DROP.rglob('*')) == paths | dirs, 'unlisted drop input')
    for p in dirs:
        private(p, True)
    for r in rows:
        p = DROP/r['target']
        private(p)
        check(p.stat().st_size == r['bytes'] and digest(p) == r['sha256'], 'input drift')
    dest = WORK/'original'
    dest.mkdir(mode=0o700)
    (dest/'maps').mkdir(mode=0o700)
    for p in paths:
        target = dest if p.name=='manifest.json' else dest/'maps'
        with (target/p.name).open('xb') as out:
            out.write(p.read_bytes())
    verify(dest/'maps')


if __name__ == '__main__':
    os.umask(0o077)
    if sys.argv[1:] == ['ingest']:
        ingest()
    elif sys.argv[1:] == ['data']:
        verify_data(Path('/home/tali/Tali/AI/GreatWar/twwf-extended/work/game/Data'))
    else:
        sys.exit(2)
