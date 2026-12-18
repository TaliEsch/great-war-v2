"""Build the two-field daily or a separate private campaign test from the repository root: python3 -B -m tools.daily."""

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
DESCRIPTION = "PRIVATE TEST. Skirmish: Belleau (setup only, no forest cover) and Bellicourt. English."


def tile():
    """Label both cards and their limitations without implying a campaign binding."""
    image, draw, caption = pkg.manager_frame()
    gold = "#e9bc75"
    for y, title, subtitle in (
        (246, "Belleau", "Setup only  /  No forest cover"),
        (492, "Bellicourt", "Three approaches"),
    ):
        caption(76, y, 94, title, face="Serif")
        caption(80, y + 94, 42, subtitle, gold)
    draw.line((80, 409, 1120, 409), "#456365", 2)
    caption(80, 716, 32, "TWO SKIRMISHES     /     SINGLE PLAYER     /     0.6", gold)
    return pkg.manager_jpeg(image)


def validate(folder, sources):
    """Check the extracted pair itself before replaying each field's scripts."""
    files = pkg.readback(folder)
    pkg.compare(files, *sources)
    selector(folder, pkg.WORK / "game", pair=True)
    # The harness requires a single registration and the matching solo manager art.
    shared = {pkg.CSV, pkg.FIELDS, pkg.META, "TheGreatWar_Mod.jpg"}
    for name, control, flags in zip(
        FIELDS, sources, (("--wood", pkg.KITS["belleau"][0], "--sparse"), ("--solo",)), strict=True
    ):
        with tempfile.TemporaryDirectory(dir=pkg.WORK, prefix=name + "-replay-") as tmp:
            root = Path(tmp) / "V2"
            pkg.stage(root, {k: v if k in shared else files[k] for k, v in control.items()})
            subprocess.run(
                [sys.executable, "-B", "-m", "tools.lua.check", "--mod-root", root, *flags], cwd=pkg.ROOT, check=True
            )


def validate_relief(folder, rev):
    """Exercise the extracted handover scripts against the shipped tactical entry."""
    pkg.verify_relief(pkg.readback(folder), rev)
    src = pkg.WORK / "game/ModTools/src"
    pkg.front_stock(src)
    lua = Path(os.environ.get("TWWF_CHECK_ENV", pkg.WORK / "checks")) / "usr/bin/lua5.1"
    subprocess.run(
        [lua, "tools/lua/handover.lua", str(folder / pkg.LUA) + "/", str(src / "lua") + "/"],
        cwd=pkg.ROOT,
        check=True,
    )


def campaign(rev):
    """Keep the tactical assignment out of the two-field daily."""
    image, _, caption = pkg.manager_frame()
    caption(76, 312, 96, "Relief in place", face="Serif")
    caption(80, 444, 52, "Thionville   /   Allies 1916", "#e9bc75")
    caption(80, 566, 39, "Start with one company at HQ.")
    caption(80, 702, 33, "CAMPAIGN     /     NEW GAME ONLY     /     0.12", "#e9bc75")
    return pkg.relief_files(rev, pkg.manager_jpeg(image)), lambda root: validate_relief(root, rev)


def pair():
    """Return the authenticated field union and its two controls."""
    sources = [pkg.original((rel, pin), stem=stem) for stem, rel, pin in (pkg.KITS[k] for k in FIELDS)]
    return pkg.compose(*sources, tile(), DESCRIPTION, "6"), lambda root: validate(root, sources)


def build(*, install=False, relief=False):
    """Emit exactly one private mod after checking the selected extracted payload."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    guide = "docs/RELIEF.md" if relief else GUIDE
    rev = pkg.revision(guide)
    files, check = campaign(rev) if relief else pair()
    payload = pkg.manifest(files, rev, guide)
    name = "relief" if relief else "daily"
    out = Path(tempfile.mkdtemp(prefix=name + "-", dir=pkg.WORK))
    pin = pkg.archive_check(payload, out, f"V2-{name}-{rev[:12]}.zip", check)
    if install:
        prefix = game.install(pin)
        print("Private mod installed, prefix not initialized; no launch or activation:", prefix.relative_to(pkg.ROOT))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--install", action="store_true", help="Install this ZIP in a fresh private prefix; no launch")
    parser.add_argument(
        "--relief", action="store_true", help="Build only the campaign HQ assignment instead of the two skirmishes"
    )
    build(**vars(parser.parse_args()))
