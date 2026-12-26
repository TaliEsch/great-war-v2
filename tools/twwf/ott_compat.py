"""Over the Top (Workshop 2993435986) compatibility packaging on branch w/ott-compat."""

import os
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import game_data, march, pilot, player_front
from tools.twwf import package as pkg

GUIDE = "docs/OTT-COMPAT.md"
OTT_COMPAT_LUA = pkg.LUA + "AI/V2_Strategies/V2_OTT_Compat.lua"
OTT_TEXT_SRC = "mod/Data/Text/V2_OTT_Text.tsv"
OTT_TEXT_CSV = "Data/Text/V2_OTT_TEXT.csv"
BREAD_SCRIPT = march.SCRIPTS + "V2_Bread.lua"
BREAD_TEXT = "mod/Data/Text/V2_Bread.tsv"
CAMPAIGN_XML = "Data/XML/V2_OTT_Campaign.xml"
STANDALONE_EXTRA_LUA = (
    *sorted(player_front.FRESH),
    pkg.LUA + "V2/Hooks.lua",
    pkg.LUA + "V2/Mechanics/bread.lua",
    pkg.LUA + "V2/Mechanics/breadData.lua",
    BREAD_SCRIPT,
)
MOD_NAME = "The Great War V2 (Over the Top Compat)"
MOD_DESCRIPTION = (
    "Over the Top (Workshop 2993435986) compatibility build. "
    "Requires OvertheTop active BELOW this mod in the Mod Manager list. "
    "V2 AI & Deep Front + OTT balance."
)


def ott_tile():
    """Render a distinct Mod Manager tile stating the required load order above Over the Top."""
    image, draw, caption = pkg.manager_frame()
    gold = "#e9bc75"
    caption(76, 240, 84, "Deep Front + OTT", face="Serif")
    caption(80, 336, 40, "Requires Over the Top (2993435986)", gold)
    draw.line((80, 412, 1120, 412), "#456365", 2)
    caption(76, 492, 62, "Place ABOVE OvertheTop", face="Serif")
    caption(80, 578, 36, "V2 AI + Deep Front  /  OTT balance applies", gold)
    caption(80, 716, 32, "NEW GAME ONLY   /   SINGLE PLAYER   /   OTT", gold)
    return pkg.manager_jpeg(image)


def _apply_metadata(files):
    """Set distinct OTT-compat ModInfo name and required load-order description."""
    meta = ET.fromstring(files[pkg.META])
    meta.find("ModInfo/Name").text = MOD_NAME
    meta.find("ModInfo/Description").text = MOD_DESCRIPTION
    files[pkg.META] = pkg.xml_bytes(meta)


def _apply_ott_layer(rev, files):
    """Attach V2_OTT_Compat.lua, V2_OTT_TEXT.csv, and OTT-compat ModInfo."""
    existing = {k.casefold() for k in files}
    pkg.require(OTT_COMPAT_LUA.casefold() not in existing and OTT_TEXT_CSV.casefold() not in existing)
    snaps = pkg.snapshot(rev, ["mod/" + OTT_COMPAT_LUA, OTT_TEXT_SRC])
    files[OTT_COMPAT_LUA] = snaps["mod/" + OTT_COMPAT_LUA]
    files[OTT_TEXT_CSV] = pkg.english_table(pkg.fallback_labels(snaps[OTT_TEXT_SRC]))
    _apply_metadata(files)
    _reject_ott_copies(files)


def _reject_ott_copies(files):
    """Fail closed if any Over the Top XML or Lua file is copied into our archive."""
    for key in files:
        base = Path(key).name.upper()
        pkg.require(not base.startswith("OTT_") and base != "MODCOMPANYDATA.LUA")
        pkg.require(base != "FAR_STRATEGIC_EVENTS_FACTION_01.LUA")


def assemble(rev, pair, order, art=None):
    """Layer Over the Top compatibility files on top of the integrated player archive."""
    tile = ott_tile() if art is None else art
    files = player_front.assemble(rev, pair, order, tile)
    _apply_ott_layer(rev, files)
    player_front.check_player(files)
    return files


def _attach_standalone_bread(rev, files):
    """Bind Allied 1916 strategic map to V2_Bread.lua and attach Bread event XML and labels."""
    snaps = pkg.snapshot(rev, ["mod/" + player_front.BREAD, BREAD_TEXT])
    files[player_front.BREAD] = snaps["mod/" + player_front.BREAD]
    entries = ET.Element("Instances")
    seat = ET.SubElement(entries, "Instance", Name=march.ALLIES, Modify="")
    ET.SubElement(seat, "LuaMapScriptName").text = r"lua\MapScripts\V2_Bread.lua"
    files[CAMPAIGN_XML] = pkg.xml_bytes(entries)
    links = ET.fromstring(files[pkg.CONFIG])
    config = links.find("ModConfig")
    ET.SubElement(config.find("AdditionalGameObjectXMLFiles"), "Entry").text = Path(player_front.BREAD).name
    instances = config.find("AdditionalInstancesXMLFiles")
    if instances is None:
        instances = ET.SubElement(config, "AdditionalInstancesXMLFiles")
    ET.SubElement(instances, "Entry").text = Path(CAMPAIGN_XML).name
    files[pkg.CONFIG] = pkg.xml_bytes(links)
    labels = pkg.rows(files)
    extra = pkg.rows({pkg.CSV: pkg.english_table(pkg.fallback_labels(snaps[BREAD_TEXT]))})
    pkg.require(extra[0] == labels[0])
    combined = labels + extra[1:]
    pkg.require(len({row[0].casefold() for row in combined}) == len(combined))
    files[pkg.CSV] = pkg.encode_rows(combined)


def assemble_standalone(rev, art=None):
    """Build a standalone AI + balance + Bread OTT-compat archive without baked Deep Front maps."""
    tile = ott_tile() if art is None else art
    snaps = pkg.snapshot(rev, [f"mod/{pkg.META}", f"mod/{pkg.CSV}", *(f"mod/{p}" for p in STANDALONE_EXTRA_LUA)])
    files = {
        pkg.META: snaps["mod/" + pkg.META],
        pkg.ART: tile,
        pkg.CSV: snaps["mod/" + pkg.CSV],
        pkg.CONFIG: (
            b'<?xml version="1.0" encoding="utf-8"?>\n'
            b"<ModConfigs><ModConfig><AdditionalGameObjectXMLFiles/></ModConfig></ModConfigs>\n"
        ),
        **{p: snaps["mod/" + p] for p in STANDALONE_EXTRA_LUA},
    }
    meta = ET.fromstring(files[pkg.META])
    meta.find("ModInfo/VersionLow").text = "18"
    meta.find("ModInfo/ModTypeText").text = pkg.GENERAL
    files[pkg.META] = pkg.xml_bytes(meta)
    pkg.add_campaign_rules(rev, files, player_front.NATIVE)
    player_front._bombers(rev, files)
    player_front._tactical_ai(rev, files)
    _attach_standalone_bread(rev, files)
    _apply_ott_layer(rev, files)
    pkg.player_only(files)
    pkg.require(len({key.casefold() for key in files}) == len(files))
    game_data.unique_scripts([Path(key) for key in files if key.lower().endswith(".lua")])
    return files


def validate_standalone(root, stock):
    """Validate an extracted standalone OTT-compat archive against stock XML, Lua, and AI replays."""
    files = pkg.readback(root)
    pkg.player_only(files)
    pkg.require(
        OTT_COMPAT_LUA in files and OTT_TEXT_CSV in files and BREAD_SCRIPT in files and CAMPAIGN_XML in files
    )
    game_data.check_xml(root, stock)
    pkg.rain_rule(files["Data/XML/V2_Rain.xml"])
    game_data.check_lua(root, stock, pkg.WORK / "web/manual.txt")
    lua, paths = pilot.replay_inputs(root, stock)
    subprocess.run([lua, "tools/lua/test_ott_compat.lua", *paths], cwd=pkg.ROOT, check=True)
    for script in (
        "test_enemy_commander_stage2",
        "test_enemy_commander_strategic",
        "test_general_personas",
        "test_trench_siting",
    ):
        subprocess.run([lua, f"tools/lua/{script}.lua", *paths, "front"], cwd=pkg.ROOT, check=True)


def build_standalone():
    """Build and validate a standalone OTT-compat archive (AI + native rules, no baked maps)."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev, stock = pkg.revision(GUIDE), pkg.WORK / "game/ModTools/src"
    for check_stock in (pkg.rain_stock, pkg.bombers_stock, pkg.intel_stock, pkg.railheads_stock):
        check_stock(stock)
    payload = pkg._manifest(pkg.payload(assemble_standalone(rev)), rev, GUIDE)
    out = Path(tempfile.mkdtemp(prefix="ott-lite-", dir=pkg.WORK))
    return pkg._seal(payload, out, f"V2-ott-lite-{rev[:12]}.zip", lambda root: validate_standalone(root, stock), "V2")


def validate(root, pair, stock, validate_pair):
    """Validate the unpacked OTT-compat archive and replay all player and OTT-compat scripts."""
    files = pkg.readback(root)
    pkg.require(OTT_COMPAT_LUA in files and OTT_TEXT_CSV in files)
    player_front.validate(root, pair, stock, validate_pair)
    lua, paths = pilot.replay_inputs(root, stock)
    subprocess.run([lua, "tools/lua/test_ott_compat.lua", *paths], cwd=pkg.ROOT, check=True)


def build(validate_pair):
    """Build and validate a single private OTT-compat archive from a clean revision."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev, stock = pkg.revision(GUIDE), pkg.WORK / "game/ModTools/src"
    for check_stock in (pkg.front_stock, pkg.rain_stock, pkg.bombers_stock, pkg.intel_stock, pkg.railheads_stock):
        check_stock(stock)
    for seat in (pilot.GERMAN, march.ALLIES):
        pkg._campaign_entry(seat)
    pair = pkg.original(pkg.PAIR_PIN)
    payload = pkg._manifest(pkg.payload(assemble(rev, pair, pkg.original(pkg.ORDER_PIN))), rev, GUIDE)
    out = Path(tempfile.mkdtemp(prefix="ott-", dir=pkg.WORK))
    return pkg._seal(
        payload, out, f"V2-ott-{rev[:12]}.zip", lambda root: validate(root, pair, stock, validate_pair), "V2"
    )
