"""Local experiment outputs; never overwrite an earlier run."""
import os
import re
from hashlib import sha256

from .terrain import ROOT, require


def directory(tag):
    base = ROOT / 'tools/bourlon2/.private'
    require(base.resolve() == base and base.is_dir() and base.stat().st_uid == os.getuid() and base.stat().st_mode & 0o777 == 0o700,
            'need real 0700 private directory')
    require(re.fullmatch('[a-z][a-z0-9-]{0,25}', tag), 'tag')
    out = base / tag
    out.mkdir(mode=0o700)
    return out


def digest(p):
    return sha256(p.read_bytes()).hexdigest()


def sums(out):
    rows = [f'{digest(p)}  {p.relative_to(out)}\n' for p in sorted(out.rglob('*')) if p.is_file()]
    path = out/'SHA256SUMS'
    with path.open('x') as f:
        f.writelines(rows)
    print(out, len(rows), digest(path))
