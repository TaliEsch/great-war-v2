"""Over the Top (Workshop 2993435986) compatibility packaging on branch w/ott-compat."""

import os
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import march, pilot, player_front
from tools.twwf import package as pkg

GUIDE = "docs/OTT-COMPAT.md"
OTT_COMPAT_LUA = pkg.LUA + "AI/V2_Strategies/V2_OTT_Compat.lua"
FAIR_POP_XML = "Data/XML/V2_OTT_FairPop.xml"
# Single-line toggle for StartingAIPopulation (True = 32 matching OTT human pop; False = keep OTT's 42).
INCLUDE_FAIR_POP = True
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
    caption(80, 716, 32, "NEW GAME ONLY     /     SINGLE PLAYER     /     OTT-COMPAT", gold)
    return pkg.manager_jpeg(image)


def _apply_metadata(files):
    """Set distinct OTT-compat ModInfo name and required load-order description."""
    meta = ET.fromstring(files[pkg.META])
    meta.find("ModInfo/Name").text = MOD_NAME
    meta.find("ModInfo/Description").text = MOD_DESCRIPTION
    files[pkg.META] = pkg.xml_bytes(meta)


def _register_fair_pop(rev, files):
    """Add V2_OTT_FairPop.xml to AdditionalGameObjectXMLFiles when fair-pop override is enabled."""
    if not INCLUDE_FAIR_POP:
        return
    pkg.require(FAIR_POP_XML.casefold() not in {k.casefold() for k in files})
    files[FAIR_POP_XML] = pkg.snapshot(rev, ["mod/" + FAIR_POP_XML])["mod/" + FAIR_POP_XML]
    links = ET.fromstring(files[pkg.CONFIG])
    (objects,) = links.findall("ModConfig/AdditionalGameObjectXMLFiles")
    ET.SubElement(objects, "Entry").text = Path(FAIR_POP_XML).name
    files[pkg.CONFIG] = pkg.xml_bytes(links)


def assemble(rev, pair, order, art=None):
    """Layer Over the Top compatibility files on top of the integrated player archive."""
    tile = ott_tile() if art is None else art
    files = player_front.assemble(rev, pair, order, tile)
    pkg.require(OTT_COMPAT_LUA.casefold() not in {k.casefold() for k in files})
    files[OTT_COMPAT_LUA] = pkg.snapshot(rev, ["mod/" + OTT_COMPAT_LUA])["mod/" + OTT_COMPAT_LUA]
    _register_fair_pop(rev, files)
    _apply_metadata(files)
    # Reject any copied OTT content (never ship OTT_*.xml or OTT Lua files).
    for key in files:
        base = Path(key).name.upper()
        pkg.require(not base.startswith("OTT_") and base != "MODCOMPANYDATA.LUA")
        pkg.require(base != "FAR_STRATEGIC_EVENTS_FACTION_01.LUA")
    player_front.check_player(files)
    return files


def validate(root, pair, stock, validate_pair):
    """Validate the unpacked OTT-compat archive and replay all player and OTT-compat scripts."""
    files = pkg.readback(root)
    pkg.require(OTT_COMPAT_LUA in files and (FAIR_POP_XML in files) == INCLUDE_FAIR_POP)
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
