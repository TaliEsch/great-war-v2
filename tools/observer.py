"""Seal a separate, non-playing campaign observer. Never installs or launches."""

import argparse
import os
import subprocess
import tempfile
from pathlib import Path
from xml.etree import ElementTree as ET

from tools.twwf import package as pkg

GUIDE = "docs/OBSERVER.md"


def validate(folder, *, receipt=False):
    """Check stock dependencies and run extracted scripts against the shipped strategic entry."""
    pkg.verify_memory(pkg.readback(folder), receipt=receipt)
    src = pkg.WORK / "game/ModTools/src"
    instances = ET.parse(src / "xml/Instances.xml")
    base = instances.find("Instance[@Name='CAMPAIGN_STRATEGIC_ALLIES_01']")
    pkg.require(
        base.findtext("LuaMapScriptName").strip() == r"lua\MapScripts\FAR_STRATEGIC_EVENTS_FACTION_01.lua"
        and base.findtext("LuaVictoryConditionsScriptName").strip()
        == r"lua\MapScripts\TGW_Strategic_Victory_Conditions.lua"
        and base.findtext("StrategicRegionsFileName").strip() == r"Strategic\Regions_1916.xml"
        and instances.find("Instance[@Name='V2_MEMORY_1916']") is None
    )
    regions = ET.parse(src / "xml/Strategic/Regions_1916.xml")
    for region, side in ((19, 1), (20, 2), (32, 2)):
        row = regions.find(f".//Region[@Id='{region}']")
        pkg.require(
            row.findtext("ObjectTypeName") == f"Strategic_Region_{region}"
            and row.findtext("StartingOwnerFaction") == f"Faction{side}_Strategic"
        )
    lua = Path(os.environ.get("TWWF_CHECK_ENV", pkg.WORK / "checks")) / "usr/bin/lua5.1"
    subprocess.run(
        [
            lua,
            "tools/lua/front_memory.lua",
            str(folder / pkg.LUA) + "/",
            str(src / "lua") + "/",
            "receipt" if receipt else "observer",
        ],
        cwd=pkg.ROOT,
        check=True,
    )


def build(*, receipt=False):
    """Build only the reports-only variant; the daily remains independent."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    image, _, caption = pkg.manager_frame()
    caption(76, 340, 96, "Verdun receipt" if receipt else "Verdun reports", face="Serif")
    caption(80, 464, 52, "Allies  /  1916", "#e9bc75")
    caption(80, 702, 35, "CAMPAIGN OBSERVER     /     NO EFFECTS")
    files = pkg.memory_observer(rev, pkg.manager_jpeg(image), receipt=receipt)
    mode = "receipt" if receipt else "observer"
    out = Path(tempfile.mkdtemp(prefix=mode + "-", dir=pkg.WORK))
    return pkg.archive_check(
        pkg.manifest(files, rev, GUIDE), out, f"V2-{mode}-{rev[:12]}.zip", lambda root: validate(root, receipt=receipt)
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--receipt", action="store_true", help="Show one directional report in a private test dialog")
    build(receipt=parser.parse_args().receipt)
