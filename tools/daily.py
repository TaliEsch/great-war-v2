"""Build the two-field private daily from the repository root: python3 -B -m tools.daily."""
import argparse
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from tools.selector import selector
from tools.twwf import game, package as pkg

GUIDE = 'docs/DAILY.md'
FIELDS = ('belleau', 'bellicourt')
DESCRIPTION = 'PRIVATE TEST. Skirmish: Belleau (setup only, no forest cover) and Bellicourt. English.'


def tile():
    """Label both cards and their limitations without implying a campaign binding."""
    image, draw, caption = pkg.manager_frame()
    gold = '#e9bc75'
    for y, title, subtitle in ((246, 'Belleau', 'Setup only  /  No forest cover'),
                               (492, 'Bellicourt', 'Three approaches')):
        caption(76, y, 94, title, face='Serif')
        caption(80, y+94, 42, subtitle, gold)
    draw.line((80, 409, 1120, 409), '#456365', 2)
    caption(80, 716, 32, 'TWO SKIRMISHES     /     SINGLE PLAYER     /     0.6', gold)
    return pkg.manager_jpeg(image)


def validate(folder, sources):
    """Check the combined selector, then replay each field's actual extracted scripts."""
    files = pkg.readback(folder)
    pkg.compare(files, *sources)
    selector(folder, pkg.WORK/'game', pair=True)
    # The harness requires a single registration and the matching solo manager art.
    shared = {pkg.CSV, pkg.FIELDS, pkg.META, 'TheGreatWar_Mod.jpg'}
    for name, control, flags in zip(FIELDS, sources, (('--wood', pkg.KITS['belleau'][0], '--sparse'),
                                                    ('--solo',)), strict=True):
        with tempfile.TemporaryDirectory(dir=pkg.WORK, prefix=name+'-replay-') as tmp:
            root = Path(tmp)/'V2'
            pkg.stage(root, {k:v if k in shared else files[k] for k,v in control.items()})
            subprocess.run([sys.executable, '-B', '-m', 'tools.lua.check', '--mod-root', root, *flags],
                           cwd=pkg.ROOT, check=True)


def build(*, install=False):
    """Emit one private ZIP only after both pinned kits and their union check out."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    sources = [pkg.original((rel, pin), stem=stem) for stem, rel, pin in (pkg.KITS[k] for k in FIELDS)]
    files = pkg.compose(*sources, tile(), DESCRIPTION, '6')
    payload = pkg.payload(files)
    payload['INSTALL.md'] = pkg.git('show', rev+':'+GUIDE)
    payload['REVISION.txt'] = (rev+'\n').encode('ascii')
    payload['SHA256SUMS'] = pkg.checksums(payload)
    out = Path(tempfile.mkdtemp(prefix='daily-', dir=pkg.WORK))
    pin = pkg.archive_check(payload, out, f'V2-daily-{rev[:12]}.zip', lambda folder: validate(folder, sources))
    if install:
        prefix = game.install(pin)
        print('Private mod installed, prefix not initialized; no launch or activation:', prefix.relative_to(pkg.ROOT))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('--install', action='store_true', help='Install this ZIP in a fresh private prefix; no launch')
    build(install=parser.parse_args().install)
