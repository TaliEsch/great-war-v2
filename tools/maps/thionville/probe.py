"""Build the non-terrain half of the one-edge TEST. Never select a player map or install."""

import subprocess
from pathlib import Path
from xml.etree import ElementTree as ET

from tools.maps import edge
from tools.twwf import package
from tools.twwf.validation import require

from .layout import layout

SCRIPTS = package.LUA + "MapScripts/"


def _register(files):
    """Narrow the shared diagnostic to two new leaves and one stock front binding."""
    files.pop(package.FRONT_LEAVES)
    config = ET.fromstring(files[package.CONFIG])
    row = config.find("ModConfig")
    row.find("AdditionalInstancesXMLFiles/Entry").text = Path(edge.INSTANCES).name
    ET.SubElement(ET.SubElement(row, "AdditionalGameObjectXMLFiles"), "Entry").text = Path(edge.REGIONS).name
    files[package.CONFIG] = package.xml_bytes(config)
    clock = ET.fromstring(files[package.FRONT_AGE])
    clock.find("GameConstantsClass/BattleAgeBattleCountMultiplier").text = "40"
    files[package.FRONT_AGE] = package.xml_bytes(clock)


def _scripts(rev, files):
    """Keep stock phase and eligibility checks except the sole permitted May ID."""
    files.pop(SCRIPTS + "V2_TESTState.lua")
    added = package.snapshot(rev, [f"tools/lua/V2_TEST{script}.lua" for script in ("Ground", "Work", "Survey")])
    for path, data in added.items():
        files[SCRIPTS + Path(path).name] = data
    for entry, window in zip("AB", edge.WINDOWS, strict=True):
        name = SCRIPTS + f"V2_Front{entry}.lua"
        state = b"require('MapScripts.V2_TESTState')"
        require(files[name].count(state) == 1, "lost private observer")
        hook = f"require('MapScripts.V2_TESTGround')('{window}')\nrequire('MapScripts.V2_TESTSurvey')"
        files[name] = files[name].replace(state, hook.encode("ascii"))
    name = SCRIPTS + "V2_TESTFinish.lua"
    stock = (package.FRONT_FAMILY.upper() + "_1916").encode("ascii")
    require(files[name].count(stock) == 1, "unexpected offer gate")
    files[name] = files[name].replace(stock, (edge.FAMILY + "_1916").encode("ascii"))
    for key, data in layout(advance=True).items():
        files[package.LUA + key] = data


def controls(rev, src):
    """Return XML, AI offers, stock-based scripts and labels. No map bytes or archive."""
    files = package.finish_files(rev, winner="offer", scale=11)
    _register(files)
    _scripts(rev, files)
    files.update(edge.layers(src))
    info = ET.fromstring(files[package.META])
    info.find("ModInfo/Name").text = "V2_TEST Ground"
    info.find("ModInfo/Description").text = "TEST ONLY. Scheduled VALE to RIDGE. German surrender offer in May."
    files[package.META] = package.xml_bytes(info)
    image, _, caption = package.manager_frame()
    caption(80, 330, 92, "TEST ONLY", "#e9bc75")
    caption(80, 470, 56, "GROUND   /   VALE TO RIDGE")
    caption(80, 665, 36, "THIONVILLE   /   MAY OFFER")
    files["TheGreatWar_Mod.jpg"] = package.manager_jpeg(image)
    return files


def replay(lua, root, src):
    """Exercise only the extracted private hooks against stock in the offline harness."""
    subprocess.run(
        [lua, "tools/lua/finish.lua", str(root / package.LUA) + "/", str(src / "lua") + "/", "offer", "11", "ground"],
        cwd=package.ROOT,
        check=True,
    )
