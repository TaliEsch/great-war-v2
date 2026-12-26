"""One private Allied campaign TEST. No install, engine changes, fixtures or launch."""

import os
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import game_data, pilot
from tools.twwf import package as pkg

GUIDE = "docs/tests/march.md"
HELD_GROUND_XML = "Data/XML/V2_HeldGround.xml"
HELD_GROUND_TEXT = "mod/Data/Text/V2_HeldGround.tsv"
ALLIES = "CAMPAIGN_STRATEGIC_ALLIES_01"
HOME = "FAR_20X25_MAP_02_000_ALLIED_1916"
LATE = "FAR_20X25_MAP_02_000_ALLIED_1918"
STOCK_SURFACES = (HOME, LATE)
TARGET = b"V2_THIONVILLE_EXT_SLICE2_ALLIED_1916"
CAMPAIGN = "Data/XML/V2_March.xml"
SCRIPTS = pkg.LUA + "MapScripts/"
ENTRIES = (*pilot.ENTRIES, "V2_MarchLaunch", "V2_MarchOrders", "V2_MarchRules")
MODULES = (
    *pilot.MODULES,
    "V2_Front_GroundBook",
    "V2_Front_Standing",
    "V2_Front_ReliefLine",
    "V2_HeldGround",
    "Crossing",
    "Deployment",
    "FieldLedger",
    "Frontier",
    "Landing",
    "TurnOrders",
    "Push",
    "Recover",
    "Turn",
    "Mechanics/held_ground",
    "Mechanics/held_groundData",
    "Mechanics/history",
    "Mechanics/historyData",
    "Mechanics/parapet",
    "Mechanics/reverseData",
)
JUNE = ("V2_TEST_June.lua", "V2_TEST_Import.lua")
SAVED_REVISION = "56ec757d5b33d27a2750a3041b6572ac0cf4ec14"
SETTLEMENT = pkg.LUA + "V2/Settlement.lua"
READER = pkg.LUA + "V2/V2_TEST_June_Settlement.lua"
FRAME = "tools/lua/V2_TEST_June_Frame.lua"
SETUP = tuple(f"V2_TEST{part}.lua" for part in ("March", "Deploy", "Victory", "Sweep"))
# These are the only power-bearing lines in the two opt-in wrappers. No change to the normal paths.
PORTS = {
    "V2_MarchLaunch": (
        b"assert(V2Engine.Set_Native_Recreate(true) == true, 'native reset failed')",
        b"link.recreate = V2Engine.Set_Native_Recreate",
        b"link.rule = assert(V2Engine.Set_Native_Recreate_Rule, 'missing standing rules')",
        b"local clear = V2Engine.Clear_Native_Recreate_Rules",
        b"local reset = V2Engine.Clear_Native_Recreate_Rules",
    ),
    "V2_MarchOrders": (
        b"host.preview = V2Engine.Check_Structure_Placement",
        b"local remove_work = V2Engine.Remove_Structure",
        b"host.wound = V2Engine.Set_Object_Health",
        b"host.place = PGServer.Request_Create_Structure",
        b"return PGServer.Create_Object(player, kind, x, y, 0, false)",
        b"host.set_owner = PGServer.Set_Owner_Player",
        b"Misc.GiveTacticalSupply(player, -1)",
    ),
}


def check_player(files):
    """Exclude any accidental shortcut, even through a second copy of an approved line."""
    scan = files.copy()
    for name, lines in PORTS.items():
        path = SCRIPTS + name + ".lua"
        body = [line.strip() for line in scan[path].splitlines()]
        for line in lines:
            pkg.require(body.count(line) == 1)
            body.remove(line)
        scan[path] = b"\n".join(body)
    pkg.reject_shortcuts(scan, b"clear_native_recreate_rules", b"remove_structure", b"hardchoice_ai_surrender")


def _maps(files):
    root = ET.Element("Instances")
    for name, script in ((ALLIES, "V2_MarchLaunch"), (HOME, "V2_MarchOrders"), (LATE, "V2_MarchOrders")):
        entry = ET.SubElement(root, "Instance", Name=name, Modify="")
        ET.SubElement(entry, "LuaMapScriptName").text = rf"lua\MapScripts\{script}.lua"
    files[CAMPAIGN] = pkg.xml_bytes(root)
    field = files[pilot.FIELDS]
    pkg.require(field.count(TARGET) == pkg.CAMPAIGN_LEAF_REFERENCES and field.count(b"V2_FrontB.lua") == 1)
    files[pilot.FIELDS] = field.replace(b"V2_FrontB.lua", b"V2_MarchOrders.lua")
    links = ET.Element("ModConfigs")
    group = ET.SubElement(ET.SubElement(links, "ModConfig"), "AdditionalInstancesXMLFiles")
    for path in (CAMPAIGN, pilot.FIELDS):
        ET.SubElement(group, "Entry").text = Path(path).name
    files[pkg.CONFIG] = pkg.xml_bytes(links)


def payload(rev, *, june=False):
    """Select the real adapters first. Only then wrap the stock first field for setup."""
    names = {pkg.META, pilot.FIELDS, *(pkg.LUA + "V2/" + name + ".lua" for name in MODULES)}
    targets = {"mod/" + n: n for n in names}
    targets.update({f"tools/lua/return/{k}.lua": SCRIPTS + k + ".lua" for k in ENTRIES})
    files = {targets[k]: data for k, data in pkg.snapshot(rev, targets).items()}
    _maps(files)
    card, text = "Data/XML/V2_Reverse.xml", "mod/Data/Text/V2_Reverse.tsv"
    inputs = pkg.snapshot(rev, ["mod/" + card, text, "mod/" + HELD_GROUND_XML, HELD_GROUND_TEXT])
    pkg.bind_quote(files, card, inputs["mod/" + card], pkg.fallback_labels(inputs[text]))
    files[HELD_GROUND_XML] = inputs["mod/" + HELD_GROUND_XML]
    links = ET.fromstring(files[pkg.CONFIG])
    (objects,) = links.findall("ModConfig/AdditionalGameObjectXMLFiles")
    ET.SubElement(objects, "Entry").text = Path(HELD_GROUND_XML).name
    files[pkg.CONFIG] = pkg.xml_bytes(links)
    base_rows = pkg.rows(files)
    hg_rows = pkg.rows({pkg.CSV: pkg.english_table(pkg.fallback_labels(inputs[HELD_GROUND_TEXT]))})
    pkg.require(hg_rows[0] == base_rows[0])
    files[pkg.CSV] = pkg.encode_rows(base_rows + hg_rows[1:])
    pkg._observer_flags(files[pilot.CONFIG], enabled=False, receipt=False)
    files[pilot.CONFIG] = files[pilot.CONFIG].replace(b"enabled = false,", b"enabled = true,")
    pkg._observer_flags(files[pilot.CONFIG], enabled=True, receipt=False)
    pkg.bezonvaux(rev, files)
    check_player(files)
    helpers = pkg.snapshot(rev, ["tools/lua/" + k for k in (JUNE if june else SETUP)])
    files.update({SCRIPTS + Path(k).name: data for k, data in helpers.items()})
    pkg.require(files[CAMPAIGN].count(b"V2_MarchOrders.lua") == len(STOCK_SURFACES))
    if june:
        # The saved observer imports this literal path. Move the intact reader
        # aside only inside this TEST archive, never in the player sources.
        files[READER] = files[SETTLEMENT]
        files[SETTLEMENT] = pkg.snapshot(rev, [FRAME])[FRAME]
        pkg.require(files[CAMPAIGN].count(b"V2_MarchLaunch.lua") == 1)
        files[CAMPAIGN] = files[CAMPAIGN].replace(b"V2_MarchLaunch.lua", b"V2_TEST_June.lua")
    else:
        files[CAMPAIGN] = files[CAMPAIGN].replace(b"V2_MarchOrders.lua", b"V2_TESTMarch.lua", 1)
    pkg._test_identity(
        files,
        "campaign-march",
        "Load the kept June 1916 checkpoint only. No setup helper."
        if june
        else "Allies, 1916. First tied battle shortened. Choice and payment are yours.",
        "BEZONVAUX AND BACK",
        "ALLIES   /   JUNE 1916" if june else "ALLIES   /   MAY 1916",
    )
    return files


def replay(root, stock=None):
    """Exercise the extracted campaign and the setup timing independently of the game."""
    lua, paths = pilot.replay_inputs(root, stock)
    script = "june" if (root / SCRIPTS / JUNE[0]).is_file() else "march"
    command = [lua, f"tools/lua/{script}.lua", *paths]
    subprocess.run(command, cwd=pkg.ROOT, check=True)
    if stock is not None and script == "june":
        # Public CI has only the PR parents. The private seal also requires
        # the exact observer functions saved by P218b, outside the archive.
        names = [f"tools/lua/return/{name}.lua" for name in ("V2_Return", "V2_MarchLaunch")]
        with tempfile.TemporaryDirectory() as tmp:
            for path, data in pkg.snapshot(SAVED_REVISION, names).items():
                (Path(tmp) / Path(path).name).write_bytes(data)
            subprocess.run([*command, tmp + "/"], cwd=pkg.ROOT, check=True)


def _player_code(files, rev):
    # TEST scripts never receive an exception from the player API checker.
    helpers = JUNE if SCRIPTS + JUNE[0] in files else SETUP
    if helpers == JUNE:
        files = files.copy()
        source = "mod/" + SETTLEMENT
        expected = pkg.snapshot(rev, [FRAME, source])
        pkg.require(files.get(SETTLEMENT) == expected[FRAME] and files.get(READER) == expected[source])
        files[SETTLEMENT] = files.pop(READER)
    tests = {name for name in files if name.endswith(".lua") and "V2_TEST" in name}
    pkg.require(tests == {SCRIPTS + name for name in helpers})
    code = {k: v for k, v in files.items() if k.endswith(".lua") and k not in tests}
    check_player(code)
    return code


def _exercise(root, rev):
    stock = pkg.WORK / "game/ModTools/src"
    game_data.check_xml(root, stock)
    code = _player_code(pkg.readback(root), rev)
    with tempfile.TemporaryDirectory() as tmp:
        target = Path(tmp) / "player"
        pkg.stage(target, code)
        game_data.check_lua(target, stock, pkg.WORK / "web/manual.txt")
    replay(root, stock)


def build(*, june=False):
    """Create the named TEST archive from one clean commit only."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    pkg.front_stock(pkg.WORK / "game/ModTools/src")
    pkg._campaign_entry(ALLIES)
    files = payload(rev, june=june)
    out = Path(tempfile.mkdtemp(prefix="march-", dir=pkg.WORK))
    return pkg._test_archive(rev, out, files, "campaign-march", lambda root: _exercise(root, rev))


if __name__ == "__main__":
    build(june=True)
