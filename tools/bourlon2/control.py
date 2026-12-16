"""Run the published W12 challenges unchanged, writing only in W14."""
import re
import sys
from hashlib import sha256

from tools.bourlon.field import ROOT, require
from tools.bourlon.challenge import challenge
from tools.bourlon.contact import measure
from tools.bourlon.screen import write


def directory(tag):
    base = ROOT / 'tools/bourlon2/.private'
    require(base.resolve() == base and base.is_dir() and base.stat().st_mode & 0o777 == 0o700,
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


if __name__ == '__main__':
    out = directory(sys.argv[1])
    challenge(out)
    for step in (40, 80):
        write(out/f'contact-{step}.json', measure(step))
    for name in ['results', 'handover', 'contact-40', 'contact-80']:
        print(name, digest(out/(name+'.json')))
    sums(out)
