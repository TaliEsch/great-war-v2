"""W20 exact handoff; never search for alternate inputs or prefix locations."""
import json
import os
from pathlib import Path
import runpy
import shutil
import sys

PACKAGE = Path(__file__).resolve().parent
ROOT = PACKAGE/'private'
WORK = ROOT/'work'
DROP = Path('/tmp/opencode/v2-w20.pdbhaz_0')
PIN = '47fbfef465fd49b94098e608276e3012d24b06ef8ba5c3c533575add98647d22'
STEM = 'V2_BOURLON_01'
MAPS = {f'Data/Art/Maps/{STEM}.ted'} | {
    f'Data/Art/Maps/{folder}/{STEM}_{layer}.{ext}'
    for ext,folder in [('sob','ServerObjects'),('cpd','Passability'),('gpd','Passability')]
    for layer in ['ALLIED_CTRL','SHARED']}
TARGETS = MAPS | {f'Data/Art/Textures/SRGB/{STEM}.tga','grid.png','movement.png','vehicle.png','regions.png'}

# Only the stat, Data inventory and hash helpers; not W18's intake or launcher.
helpers = runpy.run_path(str(PACKAGE.parent/'bourlon_finish/gate.py'))
check, local, digest, data, DATA = (helpers[k] for k in ('check','local','digest','data','DATA'))
local(ROOT, True)
local(WORK, True)


def checkpoint(folder):
    local(folder, True)
    manifest = folder/'manifest.json'
    local(manifest)
    check(manifest.stat().st_size == 1988 and digest(manifest) == PIN, 'wrong checkpoint')
    rows = json.loads(manifest.read_bytes())
    check(isinstance(rows,list) and len(rows)==len(TARGETS) and
          all(set(r)=={'target','bytes','sha256'} for r in rows) and
          {r['target'] for r in rows}==TARGETS, 'unexpected target')
    expected = {manifest}
    for r in rows:
        p = folder
        for part in Path(r['target']).parts:
            p /= part
            local(p, p != folder/r['target'])
            expected.add(p)
        check(p.stat().st_size == r['bytes'] and digest(p) == r['sha256'], p.name)
    check(set(folder.rglob('*')) == expected, 'unexpected content')
    return {folder/r['target']:r['sha256'] for r in rows if r['target'] in MAPS}


def overlay(label, create=False):
    check(label in ('sparse','catalogue'), 'unexpected overlay')
    paths = checkpoint(WORK/'checkpoint')
    folder = WORK/label
    if create:
        folder.mkdir()
        for p in paths:
            shutil.copyfile(p, folder/p.name)
    local(folder,True)
    check(set(folder.iterdir())=={folder/p.name for p in paths}, 'unexpected overlay contents')
    for p,h in paths.items():
        local(folder/p.name)
        check(digest(folder/p.name)==h, 'changed '+p.name)
    return ''.join(f'{h}  {p.name}\n' for p,h in sorted(paths.items()))


if __name__ == '__main__':
    os.umask(0o077)
    op, = sys.argv[1:]
    if op == 'root':
        checkpoint(DROP)
    elif op == 'archive':
        archive = Path('/tmp/opencode/w16-offline/xvfb.deb')
        local(archive.parent,True)
        local(archive)
        check(digest(archive)=='e46d389ef552dfd557df22a49a1071fef2ab499951633e9857ebb763d7ae7d24','archive')
    elif op == 'copy':
        checkpoint(DROP)
        shutil.copytree(DROP, WORK/'checkpoint',copy_function=shutil.copyfile)
        checkpoint(WORK/'checkpoint')
        data(DATA)
    elif op == 'check':
        data(WORK/'game/Data')
    else:
        overlay(op,True)
