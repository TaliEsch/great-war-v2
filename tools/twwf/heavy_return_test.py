"""Private Hardécourt recording probe. Never modify a player adapter or its pins."""

import os
import subprocess
import tempfile
from pathlib import Path

from tools.twwf import game_data, march, pilot, player_front
from tools.twwf import package as pkg

GUIDE = "docs/tests/heavy-return.md"
HELPER = "V2_TESTHeavyReturn.lua"
SOURCES = {
    march.SCRIPTS + HELPER: "tools/lua/" + HELPER,
    **{
        pkg.LUA + name: "mod/" + pkg.LUA + name
        for name in ("V2/V2_Scars.lua", "V2/Mechanics/scars.lua", "V2/Mechanics/scarsData.lua")
    },
}
RULES = march.SCRIPTS + "V2_MarchRules.lua"
ORDERS = march.SCRIPTS + "V2_MarchOrders.lua"
ENV = b"    return env\nend"
BIND = b"V2Engine.Get_Native_Recreate_Suppressed, bind_hg)"
SEAMS = {
    RULES: (ENV, b"    require('MapScripts.V2_TESTHeavyReturn').install(env)\n" + ENV),
    ORDERS: (BIND, BIND[:-1] + b", require('MapScripts.V2_TESTHeavyReturn').attach)"),
}


def _overlay(rev):
    blobs = pkg.snapshot(rev, SOURCES.values())
    return {dest: blobs[src] for dest, src in SOURCES.items()}


def _player_subset(rev, files):
    """Reverse just the two calls and four additions; run the unchanged player checks."""
    game_data.unique_scripts([Path(k) for k in files if k.lower().endswith(".lua")])
    rest = {k: v for k, v in files.items() if k not in {pkg.META, pkg.ART}}
    for name, value in _overlay(rev).items():
        pkg.require(rest.pop(name, None) == value)
    for name, (old, new) in SEAMS.items():
        data = rest.get(name, b"")
        pkg.require(data.count(new) == 1)
        rest[name] = data.replace(new, old)
    player_front.check_player(rest)
    return rest


def payload(rev, pair, order, art):
    """Leave all field relays, campaign rules, AI and other adapters byte-identical."""
    base = player_front.assemble(rev, pair, order, art)
    pkg.require(not base.keys() & SOURCES.keys())
    files = base | _overlay(rev)
    for name, (old, new) in SEAMS.items():
        pkg.require(files[name].count(old) == 1 and b"V2_TEST" not in files[name])
        files[name] = files[name].replace(old, new)
    pkg._test_identity(
        files,
        "heavy-return",
        "Fresh Allied campaign. Record a Heavy barrage at Hardécourt and follow it back to the map. No visual replay.",
        "HEAVY RETURN",
        "ALLIES   /   PERONNE D1 1916",
    )
    pkg.require(_player_subset(rev, files) == {k: v for k, v in base.items() if k not in {pkg.META, pkg.ART}})
    return files


def replay(root, stock=None):
    """Exercise the recording path against the actual TEST extraction, not the stripped tree."""
    lua, paths = pilot.replay_inputs(root, stock)
    subprocess.run([lua, "tools/lua/test_heavy_return.lua", paths[0]], cwd=pkg.ROOT, check=True)


def _exercise(rev, root, stock, pair):
    files = pkg.readback(root)
    game_data.check_xml(root, stock)
    rest = _player_subset(rev, files)
    with tempfile.TemporaryDirectory(dir=pkg.WORK, prefix="heavy-return-") as tmp:
        campaign = Path(tmp) / "campaign"
        pkg.stage(campaign, {k: v for k, v in rest.items() if k.endswith(".lua") and k not in pair})
        game_data.check_lua(campaign, stock, pkg.WORK / "web/manual.txt")
        player = Path(tmp) / "player"
        pkg.stage(player, rest)
        player_front.replay(player, stock)
    replay(root, stock)


def build(art=None):
    """Seal one TEST-only kit without installing it or starting a game."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    stock = player_front.checked_stock()
    pair = pkg.original(pkg.PAIR_PIN)
    placeholder = art if art is not None else pkg.manager_jpeg(pkg.manager_frame()[0])
    files = payload(rev, pair, pkg.original(pkg.ORDER_PIN), placeholder)
    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))
    return pkg._test_archive(rev, out, files, "heavy-return", lambda root: _exercise(rev, root, stock, pair))
