"""Exercise only the proposed Lua. No card, export, install or activation."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from .deploy import scripts, WAIST, BOURLON


def exercise(stem):
    with tempfile.TemporaryDirectory(dir='work') as tmp:
        root = Path(tmp)/'unregistered'
        shutil.copytree('mod',root)
        for name,blob in scripts(stem).items():
            dest = root/'Data/luaversions/current/lua'/name
            dest.parent.mkdir(exist_ok=True)
            with dest.open('xb') as out:
                out.write(blob)
        print('Proposed coordinates only:',stem,flush=True)
        subprocess.run([sys.executable,'-B','tools/lua/check.py','--mod-root',root,'--wood-plan',stem],check=True)


if __name__ == '__main__':
    for field in WAIST,BOURLON:
        exercise(field)
