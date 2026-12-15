#!/usr/bin/env python3
"""Build a private offline preview from one committed snapshot; never install it."""
import hashlib
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import zipfile
from selector import selector

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / 'work'
PAYLOAD = {
    'TheGreatWar_Mod.xml', 'TheGreatWar_Mod.jpg', 'Data/Text/V2.csv',
    'Data/XML/ModConfig.xml', 'Data/XML/V2_Fields.xml',
    *('Data/luaversions/current/lua/MapScripts/' + name + '.lua'
      for name in ('V2_Field', 'V2_BELLEAU', 'V2_CAMBRAI')),
}


def git(*args):
    return subprocess.check_output(['git', *args], cwd=ROOT)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def snapshot(rev):
    entries = git('ls-tree', '-rz', rev, '--', 'mod', 'INSTALL.md').split(b'\0')[:-1]
    expected = {'INSTALL.md', *('mod/' + name for name in PAYLOAD)}
    files = {}
    for entry in entries:
        info, name = entry.decode('utf-8').split('\t', 1)
        mode, kind, oid = info.split()
        if (mode, kind) != ('100644', 'blob') or name not in expected:
            raise ValueError('Unexpected file or mode: ' + name)
        expected.remove(name)
        files[name.replace('mod/', 'V2/', 1)] = git('cat-file', 'blob', oid)
    if expected:
        raise ValueError(f'Missing files: {sorted(expected)}')
    files['REVISION.txt'] = (rev + '\n').encode('ascii')
    files['SHA256SUMS'] = ''.join(f'{digest(data)}  {name}\n' for name, data in sorted(files.items())).encode('ascii')
    return files


def package():
    info = WORK.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or stat.S_IMODE(info.st_mode) != 0o700:
        raise ValueError('Use a private, real 0700 work directory owned by this user')
    git('check-ignore', '-q', 'work/preview-probe')
    if git('status', '--porcelain', '--untracked-files=all', '--', 'mod', 'INSTALL.md', 'tools'):
        raise ValueError('Commit the payload, guide and tools first')
    rev = git('rev-parse', 'HEAD').decode('ascii').strip()
    files = snapshot(rev)
    out = Path(tempfile.mkdtemp(prefix='preview-', dir=WORK))
    # Extract only our exact, verified entries. Execute the extracted scripts, not mod/.
    tmp = out / 'UNVERIFIED.part'
    with zipfile.ZipFile(tmp, 'x') as z:
        for name, data in sorted(files.items()):
            item = zipfile.ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            item.external_attr = 0o100600 << 16
            z.writestr(item, data)
    with zipfile.ZipFile(tmp) as z:
        if z.namelist() != sorted(files):
            raise ValueError('Unexpected archive layout')
        for name, data in files.items():
            if z.read(name) != data:
                raise ValueError('Archive mismatch: ' + name)
            z.extract(name, out)
    subprocess.run(['sha256sum', '-c', '--quiet', 'SHA256SUMS'], cwd=out, check=True)
    selector(out / "V2", WORK / "game")
    subprocess.run([sys.executable, '-B', 'tools/lua/check.py', '--mod-root', out / 'V2'], cwd=ROOT, check=True)
    archive = out / f'V2-offline-{rev[:12]}.zip'
    tmp.rename(archive)
    print(digest(archive.read_bytes()), archive.relative_to(ROOT))


if __name__ == '__main__':
    os.umask(0o077)
    package()
