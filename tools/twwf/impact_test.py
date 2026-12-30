"""Private server-side sample of skirmish spell centres. No visual or campaign effects."""

import os
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import game_data
from tools.twwf import package as pkg

GUIDE = "docs/tests/impact-sample.md"
SKIRMISH = "FAR_30x22_MAP_01"
LEAF = SKIRMISH + "_1918"
ENTRY = "V2_TESTImpacts.lua"
STOCK = r"lua\MapScripts\FAR_20x22_MAP_03.lua"
XML = "Data/XML/V2_TESTImpacts.xml"
SCARS = pkg.LUA + "V2/V2_Scars.lua"
SAMPLE = pkg.LUA + "MapScripts/" + ENTRY


def check_stock(src: Path) -> None:
    """Modify the dated leaf, not a parent shared by several theatres."""
    root = ET.parse(src / "xml/Instances.xml").getroot()
    (parent,) = root.findall(f"Instance[@Name='{SKIRMISH}']")
    (leaf,) = root.findall(f"Instance[@Name='{LEAF}']")
    pkg.require(parent.get("Variant") == "Base_SimpleRTS_Skirmish_Instance")
    pkg.require(leaf.get("Variant") == SKIRMISH and leaf.find("LuaMapScriptName") is None)
    (script,) = parent.findall("LuaMapScriptName")
    pkg.require(script.text == STOCK)
    source = (src / "lua" / Path(STOCK.replace("\\", "/"))).read_bytes()
    pkg.require(b"function GamePhaseStarted_Handler(data)" in source)
    pkg.require(b'Register_Global_Signal("GamePhaseStarted", GamePhaseStarted_Handler)' in source)


def payload(rev: str) -> dict[str, bytes]:
    """Use the production scanner byte for byte, with no campaigning or graphics module."""
    sources = {pkg.META: "mod/" + pkg.META, SCARS: "mod/" + SCARS, SAMPLE: "tools/lua/" + ENTRY}
    blobs = pkg.snapshot(rev, sources.values())
    files = {member: blobs[name] for member, name in sources.items()}
    links = ET.Element("ModConfigs")
    config = ET.SubElement(links, "ModConfig")
    ET.SubElement(ET.SubElement(config, "AdditionalInstancesXMLFiles"), "Entry").text = Path(XML).name
    instances = ET.Element("Instances")
    node = ET.SubElement(instances, "Instance", Name=LEAF, Modify="")
    ET.SubElement(node, "LuaMapScriptName").text = "lua\\MapScripts\\" + ENTRY
    files.update({pkg.CONFIG: pkg.xml_bytes(links), XML: pkg.xml_bytes(instances)})
    pkg._test_identity(
        files,
        "impacts",
        "River and Fields, Late War. Sample spell positions in battle. No lasting changes.",
        "BARRAGE SAMPLE",
        "RIVER AND FIELDS    /    LATE WAR",
    )
    return files


def validate(root: Path, src: Path | None) -> None:
    """After exact archive readback, run the extracted observer against controlled ticks."""
    pkg.require(set(pkg.readback(root)) == {pkg.META, pkg.CONFIG, pkg.ART, SCARS, SAMPLE, XML})
    game_data.check_xml(root, src)
    lua = Path(os.environ.get("TWWF_CHECK_ENV", pkg.WORK / "checks")) / "usr/bin/lua5.1"
    command = [str(lua), "tools/lua/test_impacts.lua", str(root / SAMPLE), str(root / SCARS)]
    subprocess.run(command, cwd=pkg.ROOT, check=True)


def build() -> tuple[Path, str]:
    """Private finish.build entry: cwd, assertions and umask checked by the dispatcher."""
    rev = pkg.revision(GUIDE)
    src = pkg.WORK / "game/ModTools/src"
    check_stock(src)
    files = payload(rev)
    stage = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))
    return pkg._test_archive(rev, stage, files, "impacts", lambda root: validate(root, src))
