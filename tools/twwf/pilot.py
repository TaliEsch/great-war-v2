"""Seal the private first return. No install, selector permission or launch."""

import os
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import game_data
from tools.twwf import package as pkg

GUIDE = "docs/tests/first-return.md"
ROOT = "V2_Return"
GERMAN = "CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01"
CAMPAIGN = "Data/XML/V2_Return.xml"
FIELDS = "Data/XML/V2_Advance.xml"
CONFIG = pkg.LUA + "V2/Config.lua"
MODULES = (
    "Config",
    "Core",
    "Store",
    "Util",
    "Log",
    "Roster",
    "Survey",
    "Settlement",
    "Mechanics/depth",
    "Mechanics/depthData",
    "Mechanics/carry",
    "Mechanics/carryData",
)
ENTRIES = ("V2_Return", "V2_FirstField")


def _maps(files):
    campaign = ET.fromstring(files[CAMPAIGN])
    (entry,) = campaign.findall("Instance")
    pkg.require(
        entry.attrib == {"Name": GERMAN, "Modify": ""}
        and len(entry) == 1
        and entry.findtext("LuaMapScriptName") == r"lua\MapScripts\V2_Return.lua"
    )
    old = b"V2_THIONVILLE_EXT_SLICE2_ALLIED_1916"
    src = files[FIELDS]
    pkg.require(src.count(old) == pkg.CAMPAIGN_LEAF_REFERENCES and src.count(b"V2_FrontB.lua") == 1)
    files[FIELDS] = src.replace(b"V2_FrontB.lua", b"V2_FirstField.lua")
    files["Data/XML/V2_Ornes.xml"] = files[FIELDS].replace(old, b"V2_THIONVILLE_EXT_SLICE3_ALLIED_1916")
    config = ET.Element("ModConfigs")
    entries = ET.SubElement(ET.SubElement(config, "ModConfig"), "AdditionalInstancesXMLFiles")
    for name in ("V2_Return.xml", "V2_Advance.xml", "V2_Ornes.xml"):
        ET.SubElement(entries, "Entry").text = name
    files[pkg.CONFIG] = pkg.xml_bytes(config)


def _identity(files):
    meta = ET.fromstring(files[pkg.META])
    for tag, value in {
        "Name": "V2 | Return to Ornes",
        "VersionLow": "1",
        "ModTypeText": pkg.GENERAL,
        "Description": "Private campaign. Germany, 1916. Fight for Verdun and revisit your line after a hold.",
    }.items():
        meta.find("ModInfo/" + tag).text = value
    files[pkg.META] = pkg.xml_bytes(meta)
    image, _, caption = pkg.manager_frame()
    caption(80, 342, 88, "RETURN TO ORNES")
    caption(80, 510, 42, "GERMANY    /    MAY 1916", "#e9bc75")
    caption(80, 678, 32, "Fight for Verdun. Find your line again.")
    files[pkg.ART] = pkg.manager_jpeg(image)


def payload(rev):
    """Select only player adapters and their rules; never start from a TEST build."""
    private = "tools/lua/return/"
    targets = {private + "V2_Return.xml": CAMPAIGN}
    targets.update({private + m + ".lua": pkg.LUA + "MapScripts/" + m + ".lua" for m in ENTRIES})
    names = {pkg.META, FIELDS, *(pkg.LUA + "V2/" + m + ".lua" for m in MODULES)}
    targets.update({"mod/" + n: n for n in names})
    files = {targets[k]: data for k, data in pkg.snapshot(rev, targets).items()}
    _identity(files)
    _maps(files)
    pkg._observer_flags(files[CONFIG], enabled=False, receipt=False)
    files[CONFIG] = files[CONFIG].replace(b"enabled = false,", b"enabled = true,")
    pkg._observer_flags(files[CONFIG], enabled=True, receipt=False)
    pkg.southern_layers(rev, files)
    pkg.reject_shortcuts(files)
    return files


def _exercise(root):
    stock = pkg.WORK / "game/ModTools/src"
    game_data.check_xml(root, stock)
    game_data.check_lua(root, stock, pkg.WORK / "web/manual.txt")
    replay(root, stock)


def replay(root, stock=None):
    """Run the extracted entries together with a cold, empty mailbox on reload."""
    lua, paths = replay_inputs(root, stock)
    if stock is not None:
        subprocess.run([lua, "tools/lua/ground.lua", paths[1], paths[0], "verdun", "return"], check=True, cwd=pkg.ROOT)
    subprocess.run([lua, "tools/lua/pilot.lua", *paths], check=True, cwd=pkg.ROOT)


def replay_inputs(root, stock):
    """Use the checked host and the extracted tree, never the working Lua files."""
    lua = Path(os.environ.get("TWWF_CHECK_ENV", pkg.WORK / "checks")) / "usr/bin/lua5.1"
    paths = [str(root / pkg.LUA) + "/"]
    if stock is not None:
        paths.append(str(stock / "lua") + "/")
    return lua, paths


def build():
    """Issue one revision-pinned offline archive only after its extracted replay succeeds."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    pkg.front_stock(pkg.WORK / "game/ModTools/src")
    pkg._campaign_entry(GERMAN)
    files = payload(rev)
    out = Path(tempfile.mkdtemp(prefix="return-", dir=pkg.WORK))
    bundle = pkg._manifest({ROOT + "/" + path: data for path, data in files.items()}, rev, GUIDE)
    return pkg._seal(bundle, out, f"V2-return-{rev[:12]}.zip", _exercise, ROOT)


if __name__ == "__main__":
    build()
