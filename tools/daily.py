"""Build the depot and two-field private daily from the repository root: python3 -B -m tools.daily."""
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
DESCRIPTION = ('PRIVATE TEST. Campaign: allow one turn for new Supply Depot I. New games only. '
               'Skirmish: Belleau (setup only) and Bellicourt.')


def tile():
    """Label both cards and their limitations without implying a campaign binding."""
    image, draw, caption = pkg.manager_frame()
    gold = '#e9bc75'
    caption(76, 268, 86, 'Supply depots', face='Serif')
    caption(80, 365, 40, 'Campaign  /  Allow one turn for level I', gold)
    draw.line((80, 455, 1120, 455), '#456365', 2)
    caption(80, 544, 52, 'Belleau and Bellicourt', face='Serif')
    caption(80, 620, 37, 'Skirmish  /  Belleau has no forest cover', gold)
    caption(80, 716, 32, 'NEW CAMPAIGNS ONLY     /     SINGLE PLAYER     /     0.7', gold)
    return pkg.manager_jpeg(image)


def validate(folder, sources):
    """Check the combined selector, then replay each field's actual extracted scripts."""
    files = pkg.readback(folder)
    pkg.verify_depot(files, *sources)
    game_root = pkg.WORK/'game'
    stock = ET.parse(game_root/'ModTools/src/xml/Objects/Strategic_Objects/Strategic_Structure_Objects.xml')
    leaf, = stock.findall(f"ObjectTypeClass[@Name='{pkg.DEPOT_ID}']")
    data = leaf.find('StrategicStructureComponent')
    pkg.require(leaf.get('Classification')=='StrategicStructure' and data.findtext('Category').strip()=='SupplyDepot'
                and data.findtext('Level').strip()=='1' and data.findtext('TurnsToBuild').strip()=='0'
                and data.findtext('RegionSupplyCapModifier').strip()=='400')
    selector(folder, game_root, pair=True, depot=True)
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
    files = pkg.depot_daily(rev, *sources, tile(), DESCRIPTION)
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
