"""Build the supply order and two-field private daily from the repository root: python3 -B -m tools.daily."""
import argparse
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from xml.etree import ElementTree as ET

from tools.selector import selector
from tools.twwf import game, package as pkg

GUIDE = 'docs/DAILY.md'
FIELDS = ('belleau', 'bellicourt')
DESCRIPTION = ('PRIVATE TEST. Campaign: order Supply in lots of 1,000 Gold. New games only. '
               'Skirmish: Belleau (setup only) and Bellicourt.')


def tile():
    """Label the campaign supply experiment separately from the two skirmishes."""
    image, draw, caption = pkg.manager_frame()
    gold = '#e9bc75'
    caption(76, 268, 86, 'Supply orders', face='Serif')
    caption(80, 365, 40, 'Campaign  /  1,000 Gold per order', gold)
    draw.line((80, 455, 1120, 455), '#456365', 2)
    caption(80, 544, 52, 'Belleau and Bellicourt', face='Serif')
    caption(80, 620, 37, 'Skirmish  /  Belleau has no forest cover', gold)
    caption(80, 716, 32, 'NEW CAMPAIGNS ONLY     /     SINGLE PLAYER     /     0.8', gold)
    return pkg.manager_jpeg(image)


def validate(folder, sources):
    """Check the combined selector, then replay each field's actual extracted scripts."""
    files = pkg.readback(folder)
    pkg.verify_supply(files, *sources)
    game_root = pkg.WORK/'game'
    stock = ET.parse(game_root/'ModTools/src/xml/GameConstants.xml')
    purchase, = stock.findall('GameConstantsClass/StrategicPurchaseSupplyCostResources')
    pkg.require(purchase.text.strip()=='500')
    selector(folder, game_root, pair=True, supply=True)
    # The harness requires a single registration and the matching solo manager art.
    shared = {pkg.CONFIG, pkg.CSV, pkg.FIELDS, pkg.META, 'TheGreatWar_Mod.jpg'}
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
    files = pkg.supply_daily(rev, *sources, tile(), DESCRIPTION)
    payload = pkg.manifest(files, rev, GUIDE)
    out = Path(tempfile.mkdtemp(prefix='daily-', dir=pkg.WORK))
    pin = pkg.archive_check(payload, out, f'V2-daily-{rev[:12]}.zip', lambda folder: validate(folder, sources))
    if install:
        prefix = game.install(pin)
        print('Private mod installed, prefix not initialized; no launch or activation:', prefix.relative_to(pkg.ROOT))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('--install', action='store_true', help='Install this ZIP in a fresh private prefix; no launch')
    build(install=parser.parse_args().install)
