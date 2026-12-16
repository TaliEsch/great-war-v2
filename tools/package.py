#!/usr/bin/env python3
"""Build a private offline preview from one committed snapshot; never install it."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
if __package__:
    from .twwf.package import ROOT, WORK, archive_check, checksums, git, revision
else:
    from twwf.package import ROOT, WORK, archive_check, checksums, git, revision

PAYLOAD = {
    'TheGreatWar_Mod.xml', 'TheGreatWar_Mod.jpg', 'Data/Text/V2.csv',
    'Data/XML/ModConfig.xml', 'Data/XML/V2_Fields.xml',
    *('Data/luaversions/current/lua/MapScripts/' + name + '.lua'
      for name in ('V2_Field', 'V2_BELLEAU', 'V2_CAMBRAI')),
}


def snapshot(rev):
    # The tactical preview must never include unregistered campaign modules or contracts.
    entries = git('ls-tree', '-rz', rev, '--', 'INSTALL.md',
                  *sorted('mod/'+name for name in PAYLOAD)).split(b'\0')[:-1]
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
    files['SHA256SUMS'] = checksums(files)
    return files


def validate_preview(folder):
    if __package__:
        from .selector import selector
    else:
        from selector import selector
    selector(folder, WORK / "game")
    subprocess.run([sys.executable, '-B', 'tools/lua/check.py', '--mod-root', folder], cwd=ROOT, check=True)


def package():
    rev = revision('INSTALL.md')
    files = snapshot(rev)
    out = Path(tempfile.mkdtemp(prefix='preview-', dir=WORK))
    archive_check(files, out, f'V2-offline-{rev[:12]}.zip', validate_preview)


if __name__ == '__main__':
    os.umask(0o077)
    package()
