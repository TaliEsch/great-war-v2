"""Build the private skirmishes, campaign order or combined candidate: python3 -B -m tools.daily."""

import argparse
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from xml.etree import ElementTree as ET

from tools.maps.selector import selector
from tools.twwf import game
from tools.twwf import package as pkg

GUIDE = "docs/DAILY.md"
FIELDS = ("belleau", "bellicourt")
DESCRIPTION = "PRIVATE TEST. Skirmish: Belleau (setup only, no forest cover) and Bellicourt. English."

PAIR_PIN = (
    "daily-0cju9xhq/V2-daily-8c306755d04e.zip",
    "d9114343530231469746a3ecac1dc68692e8dd94f2b020eed6bebcd96a6f5e43",
)
ORDER_PIN = (
    "relief-9igd54yx/V2-relief-d5b5b3fb42e2.zip",
    "e77899ef9af25533622577ad29b78d52d5c59c0e17b9a2633648c433a5aa08a7",
)
ART = "TheGreatWar_Mod.jpg"
SHARED = {pkg.CONFIG, pkg.META, ART}
TRIAL = "PRIVATE TEST. Allies 1916: Relief at Thionville (new campaign). Skirmish: Belleau (setup only) and Bellicourt."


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


def trial_tile():
    """Distinguish the combined manager entry from both standalone kits."""
    image, draw, caption = pkg.manager_frame()
    gold = "#e9bc75"
    caption(76, 257, 88, "Relief in place", face="Serif")
    caption(80, 350, 42, "Allies 1916   /   Thionville", gold)
    draw.line((80, 426, 1120, 426), "#456365", 2)
    caption(76, 513, 69, "Belleau + Bellicourt", face="Serif")
    caption(80, 598, 37, "Skirmish   /   No forest cover at Belleau", gold)
    caption(80, 716, 32, "NEW GAME ONLY     /     SINGLE PLAYER     /     0.13", gold)
    return pkg.manager_jpeg(image)


def combine(fields, order, art):
    """Join only the two played registrations, never overlay gameplay files."""
    pkg.require(fields.keys() & order.keys() == SHARED)
    files = fields | order
    pkg.require(len(set(map(str.casefold, files))) == len(files))
    links = ET.fromstring(fields[pkg.CONFIG])
    group = "ModConfig/AdditionalInstancesXMLFiles"
    links.find(group).extend(ET.fromstring(order[pkg.CONFIG]).find(group))
    meta = ET.fromstring(order[pkg.META])
    meta.find("ModInfo/VersionLow").text = "13"
    meta.find("ModInfo/Description").text = TRIAL
    return files | {pkg.CONFIG: pkg.xml_bytes(links), pkg.META: pkg.xml_bytes(meta), ART: art}


def validate_trial(folder, fields, order, art, rev):
    """Check both modes against their own seals before replaying all three entries."""
    files = pkg.readback(folder)
    pkg.require(files.keys() == fields.keys() | order.keys())
    config = (
        "<ModConfigs><ModConfig><AdditionalInstancesXMLFiles><Entry>V2_Fields.xml</Entry>"
        "<Entry>V2_Handover.xml</Entry></AdditionalInstancesXMLFiles></ModConfig></ModConfigs>"
    )
    pkg.require(ET.canonicalize(files[pkg.CONFIG], strip_text=True) == config)
    metadata = (
        "<GreatWarMods><ModInfo><Name>The Great War V2</Name>"
        f"<Description>{TRIAL}</Description><Author>V2 project</Author>"
        "<VersionHigh>0</VersionHigh><VersionLow>13</VersionLow>"
        f"<ModTypeText>{pkg.GENERAL}</ModTypeText></ModInfo></GreatWarMods>"
    )
    pkg.require(ET.canonicalize(files[pkg.META], strip_text=True) == metadata and files[ART] == art)
    for source in fields, order:
        pkg.require(all(files[k] == source[k] for k in source.keys() - SHARED))
    pkg.verify_relief(order, rev)
    # The selector only accepts a skirmish kit. Restore its three envelope files, not its gameplay.
    with tempfile.TemporaryDirectory(dir=pkg.WORK, prefix="trial-pair-") as tmp:
        root = Path(tmp) / "V2"
        pkg.stage(root, {k: v if k in SHARED else files[k] for k, v in fields.items()})
        validate(root, controls())
    replay_relief(folder)


def trial(rev):
    """Require the authenticated Day 4 originals, not a different kit with the same version."""
    fields, order = pkg.original(PAIR_PIN), pkg.original(ORDER_PIN)
    art = trial_tile()
    return combine(fields, order, art), lambda root: validate_trial(root, fields, order, art, rev)


def build(*, install=False, relief=False, integrated=False):
    """Emit exactly one private mod after checking the selected extracted payload."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT and not (relief and integrated))
    if integrated:
        name, guide, prepare = "integrated", "docs/TRIAL.md", trial
    elif relief:
        name, guide, prepare = "relief", "docs/RELIEF.md", campaign
    else:
        name, guide, prepare = "daily", GUIDE, None
    rev = pkg.revision(guide)
    files, check = prepare(rev) if prepare else pair()
    payload = pkg.manifest(files, rev, guide)
    out = Path(tempfile.mkdtemp(prefix=name + "-", dir=pkg.WORK))
    pin = pkg.archive_check(payload, out, f"V2-{name}-{rev[:12]}.zip", check)
    if install:
        prefix = game.install(pin)
        print("Private mod installed, prefix not initialized; no launch or activation:", prefix.relative_to(pkg.ROOT))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--install", action="store_true", help="Install this ZIP in a fresh private prefix; no launch")
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--integrated", action="store_true", help="Combine the Day 4 skirmishes and campaign order")
    selection.add_argument(
        "--relief", action="store_true", help="Build only the campaign HQ assignment instead of the two skirmishes"
    )
    build(**vars(parser.parse_args()))
