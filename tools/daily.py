"""Build the depot site probe and two-field private daily from the repository root: python3 -B -m tools.daily."""

import argparse
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from tools.maps.selector import selector
from tools.twwf import game
from tools.twwf import package as pkg

GUIDE = "docs/DAILY.md"
FIELDS = ("belleau", "bellicourt")
DESCRIPTION = (
    "PRIVATE TEST. Campaign: May only. Check for V2 Depot Site at Amiens. Do not upgrade. New games only. "
    "Skirmish: Belleau (setup only) and Bellicourt."
)


def tile():
    """Label the depot site probe separately from the two skirmishes."""
    image, draw, caption = pkg.manager_frame()
    gold = "#e9bc75"
    caption(76, 268, 86, "V2 Depot Site", face="Serif")
    caption(80, 365, 40, "Amiens  /  May only  /  Do not upgrade", gold)
    draw.line((80, 455, 1120, 455), "#456365", 2)
    caption(80, 544, 52, "Belleau and Bellicourt", face="Serif")
    caption(80, 620, 37, "Skirmish  /  Belleau has no forest cover", gold)
    caption(80, 716, 32, "NEW CAMPAIGNS ONLY     /     SINGLE PLAYER     /     0.11", gold)
    return pkg.manager_jpeg(image)


def validate(folder, pair, sources, rev):
    """Check the combined selector, then replay each field's actual extracted scripts."""
    files = pkg.readback(folder)
    pkg.verify_depot(files, pair, sources, rev)
    game_root = pkg.WORK / "game"
    pkg.depot_stock(game_root / "ModTools/src")
    with tempfile.TemporaryDirectory(dir=pkg.WORK, prefix="pair-replay-") as tmp:
        root = Path(tmp) / "V2"
        pkg.stage(root, pair)
        selector(root, game_root, pair=True)
    # The harness requires a single registration and the matching solo manager art.
    shared = {pkg.CONFIG, pkg.CSV, pkg.FIELDS, pkg.META, "TheGreatWar_Mod.jpg"}
    for name, control, flags in zip(
        FIELDS, sources, (("--wood", pkg.KITS["belleau"][0], "--sparse"), ("--solo",)), strict=True
    ):
        with tempfile.TemporaryDirectory(dir=pkg.WORK, prefix=name + "-replay-") as tmp:
            root = Path(tmp) / "V2"
            pkg.stage(root, {k: v if k in shared else files[k] for k, v in control.items()})
            subprocess.run(
                [sys.executable, "-B", "-m", "tools.lua.check", "--mod-root", root, *flags], cwd=pkg.ROOT, check=True
            )


def build(*, install=False):
    """Emit one private ZIP only after both pinned kits and their union check out."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    sources = [pkg.original((rel, pin), stem=stem) for stem, rel, pin in (pkg.KITS[k] for k in FIELDS)]
    pair = pkg.compose(*sources, tile(), DESCRIPTION, "6")
    files = pkg.depot_daily(rev, pair)
    payload = pkg.manifest(files, rev, GUIDE)
    out = Path(tempfile.mkdtemp(prefix="daily-", dir=pkg.WORK))
    pin = pkg.archive_check(
        payload, out, f"V2-daily-{rev[:12]}.zip", lambda folder: validate(folder, pair, sources, rev)
    )
    if install:
        prefix = game.install(pin)
        print("Private mod installed, prefix not initialized; no launch or activation:", prefix.relative_to(pkg.ROOT))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--install", action="store_true", help="Install this ZIP in a fresh private prefix; no launch")
    build(install=parser.parse_args().install)
