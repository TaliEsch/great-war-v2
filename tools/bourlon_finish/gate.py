"""Strict W16 intake. No discovery of other workers or editor outputs."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import sys

DROP = Path('/tmp/opencode/v2-w18.lw27rm8z')
PIN = '434267975af1fc2f2b1000447feef5fb4a2a3587cd1043b354c216c0453348f2'
DATA = Path('/home/tali/Tali/AI/GreatWar/twwf-extended/work/game/Data')
NAMES = set('''CONFIG.MEG MAPS.MEG MEGAFILES.XML MODELS.MEG MOVIES.MEG MUSIC.MEG
SFX2D_ALL.MEG SFX2D_DE-DE.MEG SFX2D_EN-US.MEG SFX2D_ES-ES.MEG SFX2D_FR-FR.MEG
SFX2D_RU-RU.MEG SFX3D.MEG SHADERS.MEG TEXTURES1.MEG TEXTURES2.MEG TEXTURES3.MEG TEXTURES4.MEG'''.split())


def check(ok, reason):
    if not ok:
        raise SystemExit(reason)


def data(folder):
    for root in {DATA, folder}:
        check(root.resolve() == root and root.is_dir(), 'unsafe Data directory')
        check(set(p.name for p in root.iterdir()) == NAMES, 'different Data contents')
        for file in root.iterdir():
            check(stat.S_ISREG(file.lstat().st_mode) and file.stat().st_size and file.samefile(DATA/file.name),
                  'unexpected Data file '+file.name)


def local(path, directory=False):
    st = path.lstat()
    check(path.resolve() == path and st.st_uid == os.getuid() and
          st.st_mode == (stat.S_IFDIR | 0o700 if directory else stat.S_IFREG | 0o600) and
          (directory or st.st_nlink == 1), 'not private: '+str(path))


def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def checkpoint(folder):
    local(folder, True)
    manifest = folder/'manifest.json'
    local(manifest)
    check(manifest.stat().st_size == 1429 and digest(manifest) == PIN, 'wrong checkpoint')
    records = json.loads(manifest.read_text())
    files = {folder/r['target']:r for r in records}
    expected = {manifest, *files}
    for p in files:
        expected.update(p.parents[:p.parents.index(folder)])
    for p in expected:
        local(p, p not in files and p != manifest)
    check(set(folder.rglob('*')) == expected, 'unexpected content')
    for p,r in files.items():
        check(p.stat().st_size == r['bytes'] and digest(p) == r['sha256'], p.name)
    return files


def overlay(folder, work):
    local(folder, True)
    for p in folder.iterdir():
        if p.name == 'Backup':
            local(p,True)
            for backup in p.iterdir():
                local(backup)
                check(re.fullmatch(r'V2_BOURLON_01_[A-Z0-9]+![0-9_;-]+\.sob',backup.name) and
                      0 < backup.stat().st_size < 32<<20, 'unexpected editor backup')
            continue
        local(p)
        check(p.stem.startswith('V2_BOURLON_01') and p.suffix in {'.sob','.ted','.gpd','.cpd'} and
              0 < p.stat().st_size < 32<<20, 'unknown file '+p.name)
    for p,r in checkpoint(work/'checkpoint').items():
        if p.suffix != '.tga':
            check(digest(folder/p.name) == r['sha256'], 'checkpoint drift '+p.name)


def stage(work, label):
    local(work, True)
    check(label in ('sparse','wood'), 'unknown variant')
    folder = work/label
    folder.mkdir()
    for path in checkpoint(work/'checkpoint'):
        if path.suffix != '.tga':
            shutil.copyfile(path, folder/path.name)
    overlay(folder, work)


if __name__ == '__main__':
    os.umask(0o077)
    work = Path(__file__).resolve().parent/'private/work'
    local(work, True)
    op, = sys.argv[1:]
    if op == 'copy':
        checkpoint(DROP)
        shutil.copytree(DROP, work/'checkpoint', copy_function=shutil.copyfile)
        checkpoint(work/'checkpoint')
        data(DATA)
    elif op == 'check':
        data(work/'game/Data')
    else:
        stage(work, op)
