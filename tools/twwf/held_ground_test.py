"""Seal the isolated Held Ground TEST archive over the verbatim integrated player build."""

import os
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import game_data, march, pilot, player_front
from tools.twwf import package as pkg

GUIDE = "docs/tests/held-ground.md"
LEAF = "V2_VERDUN_D1_BOIS_DES_CAURES_1916"
HELPER = "V2_TESTHeldGround.lua"


def payload(rev, pair, order, art):
    """Assemble the real player build, then bind only Verdun D1 to the Battle-1 TEST wrapper."""
    files = player_front.assemble(rev, pair, order, art)
    helper_path = march.SCRIPTS + HELPER
    pkg.require(helper_path not in files)
    files[helper_path] = pkg.snapshot(rev, ["tools/lua/" + HELPER])["tools/lua/" + HELPER]
    sectors = ET.fromstring(files[player_front.SECTORS])
    entry = sectors.find(f"Instance[@Name='{LEAF}']/LuaMapScriptName")
    pkg.require(entry is not None and entry.text == r"lua\MapScripts\V2_MarchOrders.lua")
    entry.text = rf"lua\MapScripts\{HELPER}"
    files[player_front.SECTORS] = pkg.xml_bytes(sectors)
    pkg._test_identity(
        files,
        "held-ground",
        "Central Powers 1916, Verdun D1. Battle 1 flips A1/G1 and ends at 45s. Battle 2 is pure player Held Ground.",
        "HELD GROUND",
        "GERMAN   /   VERDUN D1 1916",
    )
    return files


def replay(root, stock=None):
    """Replay the unmodified player suite from extraction alongside the extracted TEST wrapper."""
    player_front.replay(root, stock)
    lua, _ = pilot.replay_inputs(root, stock)
    script = root / march.SCRIPTS / HELPER
    subprocess.run([lua, "tools/lua/test_held_ground_kit.lua", str(script)], cwd=pkg.ROOT, check=True)


def _player_subset(files):
    """Strip the single TEST helper and re-verify every player Lua file and pinned adapter."""
    helper_path = march.SCRIPTS + HELPER
    tests = {name for name in files if name.endswith(".lua") and "V2_TEST" in name}
    pkg.require(tests == {helper_path})
    sectors_raw = files[player_front.SECTORS]
    pkg.require(sectors_raw.count(b"V2_TEST") == 1 and sectors_raw.count(HELPER.encode()) == 1)
    rest = {k: v for k, v in files.items() if k != helper_path and k not in {pkg.META, pkg.ART, player_front.SECTORS}}
    player_front.check_player(rest)
    return {k: v for k, v in rest.items() if k.endswith(".lua")}


def _exercise(root, stock, pair):
    """Validate XML, unmodified player Lua/adapters, and the Battle-1/Battle-2 TEST wrapper."""
    files = pkg.readback(root)
    game_data.check_xml(root, stock)
    code = _player_subset(files)
    with tempfile.TemporaryDirectory(dir=pkg.WORK, prefix="hg-test-") as tmp:
        campaign = Path(tmp) / "campaign"
        pkg.stage(campaign, {k: v for k, v in code.items() if k not in pair})
        game_data.check_lua(campaign, stock, pkg.WORK / "web/manual.txt")
    replay(root, stock)


def build(art=None):
    """Seal V2-TEST-held-ground-<rev>.zip from one clean commit. No install or launch."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    stock = pkg.WORK / "game/ModTools/src"
    for guard in (pkg.front_stock, pkg.rain_stock, pkg.bombers_stock, pkg.intel_stock, pkg.railheads_stock):
        guard(stock)
    for seat in (pilot.GERMAN, march.ALLIES):
        pkg._campaign_entry(seat)
    pair = pkg.original(pkg.PAIR_PIN)
    placeholder = art if art is not None else pkg.manager_jpeg(pkg.manager_frame()[0])
    files = payload(rev, pair, pkg.original(pkg.ORDER_PIN), placeholder)
    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))
    return pkg._test_archive(rev, out, files, "held-ground", lambda root: _exercise(root, stock, pair))
