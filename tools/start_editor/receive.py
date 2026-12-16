"""One authorized W5 drop only. Run in a fresh physical clone as a module."""
from pathlib import Path
import os
import stat
import subprocess
from tools.bellicourt import stage
from tools.bellicourt.field import require
from tools.bellicourt_start import check


def owned(path, mode):
    info = path.lstat()
    require(path.resolve() == path and info.st_uid == os.getuid() and
            stat.S_IMODE(info.st_mode) == mode, 'unsafe '+str(path))


def receive():
    os.umask(0o077)
    source = Path('/tmp/opencode/v2-w15.eCliIaNt/field')
    for folder in Path.cwd(), Path.cwd()/'work', source.parent, source:
        owned(folder, 0o700)
    for p in source.rglob('*'):
        owned(p, 0o700 if stat.S_ISDIR(p.lstat().st_mode) else 0o600)
    for p in (check.PRIVATE, Path.cwd()/'work'):
        subprocess.run(['git', 'check-ignore', '-q', p/'probe'], check=True)
    data = stage.snapshot(source)
    check.PRIVATE.mkdir()
    target = check.PRIVATE/'field'
    for name, blob in data.items():
        path = target/name
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open('xb') as out:
            out.write(blob)
        path.chmod(0o400)
    require(data == stage.snapshot(target), 'failed roundtrip')
    print('Authenticated', len(data), 'W5 inputs')


if __name__ == '__main__':
    receive()
