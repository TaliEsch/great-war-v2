"""Build the private skirmishes, campaign order or combined candidate: python3 -B -m tools.daily."""

import argparse
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from tools.maps.selector import selector
from tools.twwf import game, ott_compat, player_front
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
    shared = {pkg.CSV, pkg.FIELDS, pkg.META, pkg.ART}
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
    replay_relief(folder)


def replay_relief(folder):
    """Use the actual extracted campaign scripts in either layout."""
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


def controls():
    """Authenticate both solo skirmish kits."""
    return [pkg.original((rel, pin), stem=stem) for stem, rel, pin in (pkg.KITS[k] for k in FIELDS)]


def pair():
    """Return the authenticated field union and its two controls."""
    sources = controls()
    return pkg.compose(*sources, tile(), DESCRIPTION, "6"), lambda root: validate(root, sources)


def trial_tile(*, front=False):
    """Distinguish the combined manager entry from both standalone kits."""
    image, draw, caption = pkg.manager_frame()
    gold = "#e9bc75"
    caption(76, 257, 88, "Deep Front" if front else "Relief in place", face="Serif")
    subtitle = "1916   /   Both armies   +   Allied HQ Relief" if front else "Allies 1916   /   Thionville"
    caption(80, 350, 42, subtitle, gold)
    draw.line((80, 426, 1120, 426), "#456365", 2)
    caption(76, 513, 69, "Belleau + Bellicourt", face="Serif")
    caption(80, 598, 37, "Skirmish   /   No forest cover at Belleau", gold)
    version = "0.19" if front else "0.13"
    caption(80, 716, 32, "NEW GAME ONLY     /     SINGLE PLAYER     /     " + version, gold)
    return pkg.manager_jpeg(image)


def validate_trial(folder, fields, order, art):
    """Replay the three entries only after checking the combined extraction."""
    files = pkg.readback(folder)
    pkg.verify_trial(files, fields, order, art)
    # The selector only accepts a skirmish kit. Restore its XML, keeping the new tile and gameplay.
    with tempfile.TemporaryDirectory(dir=pkg.WORK, prefix="trial-pair-") as tmp:
        root = Path(tmp) / "V2"
        pkg.stage(root, {k: v if k in {pkg.CONFIG, pkg.META} else files[k] for k, v in fields.items()})
        validate(root, controls())
    replay_relief(folder)


def prepare_trial():
    """Require the authenticated Day 4 originals, not a different kit with the same version."""
    fields, order = pkg.original(pkg.PAIR_PIN), pkg.original(pkg.ORDER_PIN)
    art = trial_tile()
    return pkg.combine(fields, order, art), lambda root: validate_trial(root, fields, order, art)


def build(*, install=False, relief=False, trial=False):
    """Emit exactly one private mod after checking the selected extracted payload."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT and not (relief and trial))
    if trial:
        name, guide, prepare = "trial", "docs/TRIAL.md", prepare_trial
    elif relief:
        name, guide, prepare = "relief", "docs/RELIEF.md", campaign
    else:
        name, guide, prepare = "daily", GUIDE, pair
    rev = pkg.revision(guide)
    files, check = prepare(rev) if relief else prepare()
    payload = pkg.manifest(files, rev, guide)
    out = Path(tempfile.mkdtemp(prefix=name + "-", dir=pkg.WORK))
    pin = pkg.archive_check(payload, out, f"V2-{name}-{rev[:12]}.zip", check)
    if install:
        prefix = game.install(pin)
        print("Private mod installed, prefix not initialized; no launch or activation:", prefix.relative_to(pkg.ROOT))


def main(argv=None):
    """Build the selected campaign or skirmish archive."""
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--install", action="store_true", help="Install this ZIP in a fresh private prefix; no launch")
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--integrated", action="store_true", help="Both campaigns, Relief and both skirmishes")
    selection.add_argument("--ott", action="store_true", help="Integrated build with Over the Top compatibility")
    selection.add_argument(
        "--ott-lite", action="store_true", help="Standalone AI + rules Over the Top compatibility archive"
    )
    selection.add_argument("--trial", action="store_true", help="Rebuild the pre-Deep Front 0.13 control")
    selection.add_argument(
        "--relief", action="store_true", help="Build only the campaign HQ assignment instead of the two skirmishes"
    )
    args = parser.parse_args(argv)
    if args.ott or args.ott_lite:
        if args.install:
            parser.error("the OTT-compat build is archive-only")
        if args.ott_lite:
            ott_compat.build_standalone()
        else:
            ott_compat.build(lambda root: validate(root, controls()))
    elif args.integrated:
        if args.install:
            parser.error("the integrated build is archive-only")
        player_front.build(trial_tile(front=True), lambda root: validate(root, controls()))
    else:
        build(install=args.install, relief=args.relief, trial=args.trial)


if __name__ == "__main__":
    main()
