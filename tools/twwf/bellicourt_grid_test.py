"""Seal the isolated Bellicourt Held Ground Grid TEST archive over the pinned Bellicourt skirmish."""

import os
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import game_data, march, pilot, player_front
from tools.twwf import package as pkg

GUIDE = "docs/tests/held-ground.md"
HELPER = "V2_TESTBellicourtGrid.lua"
STATE_XML = player_front.HELD_GROUND_STATE

BASE_FILES = (
    "Data/Art/Maps/Passability/V2_BELLICOURT_00_ALLIED_CTRL.cpd",
    "Data/Art/Maps/Passability/V2_BELLICOURT_00_ALLIED_CTRL.gpd",
    "Data/Art/Maps/Passability/V2_BELLICOURT_00_SHARED.cpd",
    "Data/Art/Maps/Passability/V2_BELLICOURT_00_SHARED.gpd",
    "Data/Art/Maps/ServerObjects/V2_BELLICOURT_00_ALLIED_CTRL.sob",
    "Data/Art/Maps/ServerObjects/V2_BELLICOURT_00_SHARED.sob",
    "Data/Art/Maps/V2_BELLICOURT_00.ted",
    "Data/Art/Textures/SRGB/V2_BELLICOURT_00.tga",
    "Data/Text/V2.csv",
    "Data/XML/ModConfig.xml",
    "Data/XML/V2_Fields.xml",
    "Data/luaversions/current/lua/MapScripts/V2_BELLICOURT_00.lua",
    "Data/luaversions/current/lua/TrenchTemplates/V2_BELLICOURT_00_TMP_NORTH_000.lua",
    "Data/luaversions/current/lua/TrenchTemplates/V2_BELLICOURT_00_TMP_NORTH_000_PLAYER.lua",
    "Data/luaversions/current/lua/TrenchTemplates/V2_BELLICOURT_00_TMP_SOUTH_000.lua",
    "Data/luaversions/current/lua/TrenchTemplates/V2_BELLICOURT_00_TMP_SOUTH_000_PLAYER.lua",
    "TheGreatWar_Mod.jpg",
    "TheGreatWar_Mod.xml",
)

EXPECTED_FILES = tuple(sorted((*BASE_FILES, STATE_XML, march.SCRIPTS + HELPER)))


def add_modconfig_entry(mod_cfg, group_tag, filename):
    """Append an XML filename entry to a ModConfig file list group."""
    group = mod_cfg.find(group_tag)
    if group is None:
        group = ET.SubElement(mod_cfg, group_tag)
    ET.SubElement(group, "Entry").text = filename


def retarget_bellicourt_script(files, helper):
    """Point V2_BELLICOURT_00's LuaMapScriptName at a Bellicourt TEST wrapper script."""
    fields = ET.fromstring(files[pkg.FIELDS])
    entry = fields.find("Instance[@Name='V2_BELLICOURT_00']/LuaMapScriptName")
    pkg.require(entry is not None and entry.text == r"lua\MapScripts\V2_BELLICOURT_00.lua")
    entry.text = rf"lua\MapScripts\{helper}"
    files[pkg.FIELDS] = pkg.xml_bytes(fields)


def payload(rev, bellicourt):
    """Wrap the pinned Bellicourt skirmish with V2_HeldGroundState.xml and V2_TESTBellicourtGrid.lua only."""
    files = dict(bellicourt)
    helper_path = march.SCRIPTS + HELPER
    pkg.require(helper_path not in files and STATE_XML not in files)
    blobs = pkg.snapshot(rev, ["tools/lua/" + HELPER, "mod/" + STATE_XML])
    files[helper_path] = blobs["tools/lua/" + HELPER]
    files[STATE_XML] = blobs["mod/" + STATE_XML]

    config = ET.fromstring(files[pkg.CONFIG])
    mod_cfg = config.find("ModConfig")
    pkg.require(mod_cfg is not None)
    add_modconfig_entry(mod_cfg, "AdditionalObjectStateXMLFiles", Path(STATE_XML).name)
    files[pkg.CONFIG] = pkg.xml_bytes(config)
    retarget_bellicourt_script(files, HELPER)

    pkg._test_identity(
        files,
        "hg-grid",
        "Bellicourt skirmish, Central human. Marks only Village X (German_01) with V2_HeldGroundNoBuild + veto.",
        "HELD GRID",
        "BELLICOURT / X SECTOR",
    )
    pkg.require(tuple(sorted(files)) == EXPECTED_FILES)
    return files


def verify_unchanged_base(files, bellicourt, expected_files):
    """Confirm terrain, templates, CTRL, art, text, and Bellicourt script stayed byte-identical."""
    pkg.require(tuple(sorted(files)) == expected_files)
    mutable = {pkg.CONFIG, pkg.FIELDS, pkg.META, pkg.ART}
    for key, data in bellicourt.items():
        if key not in mutable:
            pkg.require(files[key] == data)


def _verify_unchanged_bellicourt(files, bellicourt):
    verify_unchanged_base(files, bellicourt, EXPECTED_FILES)


def build_bellicourt_kit(meta, payload_fn, expected_files, scripts, extra_exercise=None):
    """Seal and validate a Bellicourt-based TEST archive from one clean commit."""
    guide, slug = meta
    helper, test_lua = scripts
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(guide)
    stock = pkg.WORK / "game/ModTools/src"
    stem, rel, sha = pkg.KITS["bellicourt"]
    bellicourt = pkg.original((rel, sha), stem=stem)
    files = payload_fn(rev, bellicourt)
    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))

    def exercise(root):
        verify_unchanged_base(pkg.readback(root), bellicourt, expected_files)
        game_data.check_xml(root, stock)
        lua, paths = pilot.replay_inputs(root, stock)
        script = root / march.SCRIPTS / helper
        subprocess.run([lua, test_lua, str(script)], cwd=pkg.ROOT, check=True)
        if extra_exercise is not None:
            extra_exercise(root, stock, lua, paths)

    return pkg._test_archive(rev, out, files, slug, exercise)


def build():
    """Seal V2-TEST-hg-grid-<rev>.zip from one clean commit. No install or launch."""
    return build_bellicourt_kit(
        (GUIDE, "hg-grid"),
        payload,
        EXPECTED_FILES,
        (HELPER, "tools/lua/test_bellicourt_grid_kit.lua"),
    )
