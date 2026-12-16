#!/usr/bin/env python3
"""Private V2 contract check. Execute trusted project + local game Lua, not a sandbox."""

import argparse
import csv
import ctypes as c
import json
import os
import sys
import xml.etree.ElementTree as ET
from importlib import import_module
from pathlib import Path

TEXT_COLUMNS = 23
BOUNDARY_CASES = 24
EXPECTED_TRACES = 22
REPORT_COUNT = 12
REPORTS_PER_SEAT = 6


os.chdir(Path(__file__).resolve().parents[2])
if not __debug__:
    raise RuntimeError("Assertions must be enabled")
parser = argparse.ArgumentParser(allow_abbrev=False)
parser.add_argument("--d4", action="append", choices=("stock", "data", "candidate"))
parser.add_argument("--mod-root", type=Path, default=Path("mod"), help="trusted V2 directory (executes Lua)")
fields = parser.add_mutually_exclusive_group()
woods = ("V2_WAIST_00", "V2_BOURLON_01")
fields.add_argument("--wood", choices=woods, help="one reviewed wood skirmish in isolation")
fields.add_argument("--wood-plan", choices=woods, help="exercise unregistered deployment Lua only")
fields.add_argument("--crossing", action="store_true", help="private editor smoke root only")
fields.add_argument("--solo", action="store_true", help="one genuine Bellicourt skirmish; no bonus scripts")
parser.add_argument("--sparse", action="store_true", help="require the deployment-only wood control")
args = parser.parse_args()
if args.sparse and not args.wood:
    parser.error("--sparse requires --wood, not a plan or a different field")
wood = args.wood or args.wood_plan
observe = False
single = args.solo or bool(args.wood)
if single:
    if args.d4:
        parser.error("solo does not accept any D4 mode")
    args.crossing = args.solo
modes = args.d4 or ["stock"]
if len(modes) != 1:
    parser.error("specify one D4 mode")
d4 = modes[0]
mod = args.mod_root / "Data"
assert not list(mod.rglob("*Relief*")), "D3 retired; keep retired experiments out of the mod"
source = Path("work/game/ModTools/src")
assert ET.parse(args.mod_root / "TheGreatWar_Mod.xml").findtext("ModInfo/Name") == "The Great War V2"
with (mod / "Text/V2.csv").open(encoding="utf-16", newline="") as f:
    header, *rows = csv.reader(f)
assert len(header) == TEXT_COLUMNS and all(len(r) == len(header) and r[3] for r in rows)
tags = {r[0] for r in rows}
assert len(tags) == len(rows)
texts = {r[0]: r[3] for r in rows}
base = ET.parse(source / "xml/Instances.xml")
instances = {i.get("Name").upper(): i for i in base.findall("Instance")}
config = ET.parse(mod / "XML/ModConfig.xml")
linked = config.findall("ModConfig/AdditionalInstancesXMLFiles/Entry")
assert linked
# Registration and script binding are independent gates. Neither proves activation.
parent = "FAR_HSTY_1915_Second_Champagne"
variant = "V2_CHAMPAGNE"
item_file, cards_file = "V2_Champagne.xml", "V2_History.xml"
script_path = "lua/MapScripts/V2_Champagne.lua"
modules = {script_path, "lua/AI/data/V2_Champagne_data.lua"}
root = mod / "luaversions/current"
instance_files = [e.text.strip() for e in linked]
card_files = [e.text.strip() for e in config.findall("ModConfig/AdditionalGameConstantsXMLFiles/Entry")]
assert len(set(instance_files)) == len(instance_files) and instance_files.count("V2_Fields.xml") == 1
assert len(set(card_files)) == len(card_files)
for files, name in ((instance_files, item_file), (card_files, cards_file)):
    assert files.count(name) == int(d4 != "stock"), f"{d4}: unexpected link count for {name}"
    assert (mod / "XML" / name).exists() == (d4 != "stock"), f"{d4}: unexpected file state for {name}"
for name in modules:
    assert (root / name).is_file() == (d4 == "candidate"), f"{d4}: unexpected module state for {name}"
expected_tags = {"TEXT_" + variant, "TEXT_" + variant + "_DESC"}
assert {t for t in tags if t.upper().startswith("TEXT_" + variant)} == (set() if d4 == "stock" else expected_tags)
assert variant not in instances
for name in instance_files:
    doc = ET.parse(mod / "XML" / name)
    if name == item_file:
        assert doc.getroot().tag == "Instances" and len(doc.getroot()) == 1
    for i in doc.findall("Instance"):
        key = i.get("Name").upper()
        assert (key == variant) == (name == item_file)
        assert key not in instances and i.get("Variant").upper() in instances
        assert i.findtext("IsMultiplayerMap") == "false"
        instances[key] = i
        for field in ["LocationNameTextID", "LocationDescriptionTextID"]:
            assert i.findtext(field) in tags
        script = (i.findtext("LuaMapScriptName") or "").replace("\\", "/")
        if key == variant:
            assert i.attrib == {"Name": variant, "Variant": parent}
            fields = {
                "IsDeveloper": "false",
                "IsSkirmishMap": "false",
                "IsMultiplayerMap": "false",
                "LocationNameTextID": "TEXT_" + variant,
                "LocationDescriptionTextID": "TEXT_" + variant + "_DESC",
            }
            if d4 == "candidate":
                assert script == script_path
                fields["LuaMapScriptName"] = i.findtext("LuaMapScriptName")
            assert len(i) == len(fields) and {f.tag: f.text for f in i} == fields
            if d4 == "data":
                inherited = instances[parent.upper()].findtext("LuaMapScriptName").strip().replace("\\", "/")
                assert inherited == "lua/MapScripts/FAR_HSTY_1915_SCND_CHMPGN01.lua"
                assert (source / "lua" / inherited).is_file()
                continue
        assert script and (root / script).is_file(), script
assert ("V2_BELLICOURT_00" in instances) == args.crossing
assert set(woods).intersection(instances) == ({args.wood} if args.wood else set())
if wood:
    sys.path.insert(0, str(Path.cwd()))
    from tools.fields.deploy import positions, scripts

    if args.wood_plan:
        from tools.fields.rehearse import duty

        scripts_dir = root / "lua/MapScripts"
        assert (scripts_dir / (wood + "_trial.lua")).read_bytes() == duty(wood, scripts_dir)
    for path, data in scripts(wood).items():
        assert (root / "lua" / path).read_bytes() == data
assert (variant in instances) == (d4 != "stock")


def signature(e):
    return e.tag, e.attrib, (e.text or "").strip(), [signature(child) for child in e]


for name in card_files:
    tree = ET.parse(mod / "XML" / name).getroot()
    if name != cards_file:
        assert all((n.text or "").strip().upper() != variant for n in tree.iter("InstanceName"))
        continue
    assert tree.tag == "GameConstants" and len(tree) == len(tree[0]) == 1
    cards = tree.find("GameConstantsClass/HistoricBattlesData")
    assert cards.attrib == {"network": "client", "append": ""} and len(cards) == 1
    shipped = ET.parse(source / "xml/GameConstants.xml").findall("GameConstantsClass/HistoricBattlesData/entry")
    (original,) = [c for c in shipped if c.findtext("InstanceName").strip() == parent]
    assert (
        len(original.findall("ObjectivesData/entry")) == 1 and original.findtext("PlayerFaction").strip() == "Faction2"
    )
    # Alter the parsed reference in memory only. Comments and edge whitespace aren't fields.
    original.find("InstanceName").text = variant
    original.find("BattleNameHeaderTextID").text = "TEXT_" + variant
    original.find("BattleDescriptionTextID").text = "TEXT_" + variant + "_DESC"
    assert signature(cards[0]) == signature(original)
studies = [("BELLEAU", "04", "_1917"), ("CAMBRAI", "05", "_1918")]
if single:
    stem = args.wood or "V2_BELLICOURT_00"
    assert instance_files == ["V2_Fields.xml"] and not card_files
    assert tags == {"TEXT_" + stem, "TEXT_" + stem + "_DESC"}
    assert [i.get("Name") for i in ET.parse(mod / "XML/V2_Fields.xml").getroot()] == [stem]
    expected = {"MapScripts/" + stem + ".lua"} | {
        f"TrenchTemplates/{stem}_TMP_{side}_000{player}.lua"
        for side in ("NORTH", "SOUTH")
        for player in ("", "_PLAYER")
    }
    assert {str(p.relative_to(root / "lua")) for p in root.rglob("*") if p.is_file()} == expected
    assert instances[stem].findtext("LuaMapScriptName").replace("\\", "/") == f"lua/MapScripts/{stem}.lua"
    if args.wood:
        from tools.fields.contract import check_files

        xy = check_files(args.mod_root, stem, texts, sparse=args.sparse)
    if args.solo:
        control = Path("tools/editor") / (stem + ".lua")
        actual = (root / "lua/MapScripts" / control.name).read_bytes()
        observe = actual != control.read_bytes()
        if observe:
            assert actual == control.read_bytes() + control.with_name("check_start.lua").read_bytes()
            assert "two basic trenches per route." in texts["TEXT_" + stem + "_DESC"]
    studies = []
for key, terrain, period in studies:
    b = instances["V2_" + key]
    assert b.get("Variant") == "Base_SimpleRTS_Skirmish_Instance"
    assert b.findtext("IsDeveloper") == "false"
    assert b.findtext("LocationNameTextID") == "TEXT_V2_" + key
    assert b.findtext("LocationDescriptionTextID") == "TEXT_V2_" + key + "_DESC"
    assert b.findtext("LuaMapScriptName").replace("\\", "/") == f"lua/MapScripts/V2_{key}.lua"
    desc = texts[b.findtext("LocationDescriptionTextID")]
    assert ("French Woods" if terrain == "04" else "French Farms") in desc and "Separate bonus clock" in desc
    original = [instances["FAR_20X22_MAP_" + terrain + suffix] for suffix in (period, "")]
    dated, clean = original
    assert dated.get("Variant") == clean.get("Name") and dated.findtext("IsDateVariation") == "true"
    switches = sorted(
        (int(e.findtext("StartYear")), e.findtext("AlternateInstance").strip())
        for e in clean.findall("AlternatesByDate/Entry")
    )
    assert switches[-1] == (1917, dated.get("Name"))
    for field in [
        "MapFileName",
        "ServerObjectFileName",
        "ArtServerObjectFileName",
        "PassabilityFilePrefix",
        "PreviewLoadingTextureName",
    ]:
        assert b.findtext(field) == next(i.findtext(field).strip() for i in original if i.find(field) is not None)

# Stock SM10. Both selectors share art, never substitute one start or prefix
# for the other. Use only plain file indexes for terrain/preview references.
sys.path.insert(0, str(Path.cwd()))
names = import_module("tools.selector").names

maps, art = (names(source.parents[1] / "Data" / name) for name in ["MAPS.MEG", "TEXTURES2.MEG"])
belgium = "FAR_20X25_MAP_03"
for family in (belgium, belgium + "_V1"):
    clean = instances[family]
    assert clean.get("Variant") == "Base_SimpleRTS_Skirmish_Instance"
    assert clean.findtext("IsDeveloper").strip() == "false"
    assert [
        (int(e.findtext("StartYear")), e.findtext("AlternateInstance").strip().upper())
        for e in clean.findall("AlternatesByDate/Entry")
    ] == [(1915, family + "_1916"), (1917, family + "_1918")]
    for suffix, state in [("", "CLN"), ("_1916", "DMG"), ("_1918", "SCR")]:
        field = instances[family + suffix]
        if suffix:
            assert field.get("Variant") == clean.get("Name") and field.findtext("IsDateVariation") == "true"

        def read(tag, field=field, clean=clean):
            return field.findtext(tag, clean.findtext(tag)).strip().upper()

        assert read("ServerObjectFileName") == family + "_000_ALLIED_CTRL.SOB"
        assert read("PassabilityFilePrefix") == family + "_SHARED"
        assert read("ArtServerObjectFileName") == belgium + "_SHARED.SOB"
        assert read("LuaMapScriptName") == r"LUA\MAPSCRIPTS\FAR_20X22_MAP_03.LUA"
        assert read("LocationNameTextID") == "TEXT_NAME_" + family + "_" + state
        assert read("MapFileName") == belgium + suffix + ".TED"
        assert read("PreviewLoadingTextureName") == belgium + suffix + ".TGA"
        assert "DATA\\ART\\MAPS\\" + read("MapFileName") in maps
        assert "DATA\\ART\\TEXTURES\\SRGB\\" + belgium + suffix + ".DDS" in art

# Replay the W4 synthetic timelines under both callback priorities. Only pass
# a tabular subset of checked values to the harness; never eval JSON as Lua.
score = import_module("tools.sim.objectives").score
field_band = import_module("tools.sim.settlement").field_band

# Pair W1's diagnostic with actual expiry (first argument = human here,
# not a claim that the human is always the attacker). Cover both directions.
bounds = [(0, 0), (100, 100)]
for n in (40, 41, 42, 60, 61, 80, 81, 100, 101, 200):
    bounds.extend([(200 + n, 200 - n), (200 - n, 200 + n)])
bounds.extend([(483, 317), (317, 483)])  # 41.5 also floors to 41
assert len(bounds) == BOUNDARY_CASES
bands = "\n".join(f"{a} {b} {field_band(a, b)}" for a, b in bounds)

cases = json.loads(Path("tools/sim/tests/ownership.json").read_text())
assert cases["origin"] == "invented-callbacks"
assert cases["initial"] == dict(H="us", J="us", X="them", Y="them", N="neutral", Q="hq")
traces = []
for case in cases["cases"]:
    for order in ("timer", "event"):
        end, early = case.get("end", 240), case.get("early", False)
        row = score(cases["initial"], case["events"], end, early=early, order=order)
        traces.append(
            " ".join(
                map(
                    str,
                    [
                        case["id"],
                        order,
                        end,
                        int(early),
                        row["d1_status"],
                        row["bank"] or 0,
                        row["d2_status"],
                        *(v for change in case["events"] for v in change),
                    ],
                )
            )
        )
assert len(traces) == EXPECTED_TRACES

# Use the distro LuaJIT runtime without requiring an interpreter executable or headers.
lib = import_module("tools.lua.runtime").luajit()
vm = c.c_void_p(lib.luaL_newstate())
if not vm:
    raise MemoryError()
try:
    lib.luaL_openlibs(vm)
    if args.wood_plan:
        lib.lua_pushboolean(vm, 1)
        lib.lua_setfield(vm, -10002, b"REHEARSE_DUTY")
    if observe:
        sys.path.insert(0, str(Path.cwd() / "tools/editor"))
        from deployment import compare, reference

        observed = reference(args.mod_root)
        placements = "\n".join(f"{name} {x} {y} {bits}" for name, (x, y, bits, _) in observed[0].items())
        lib.lua_pushstring(vm, placements.encode("ascii"))
        lib.lua_setfield(vm, -10002, b"OBSERVER_ANCHORS")
        lib.lua_pushboolean(vm, 1)
        lib.lua_setfield(vm, -10002, b"OBSERVE_START")
    if single:
        lib.lua_pushboolean(vm, 1)
        lib.lua_setfield(vm, -10002, b"SOLO_FIELD")
    if args.crossing or wood:
        lib.lua_pushstring(vm, (wood or "V2_BELLICOURT_00").encode("ascii"))
        lib.lua_setfield(vm, -10002, b"FIELD_STEM")
        lib.lua_pushstring(vm, os.fsencode(root / "lua/TrenchTemplates") + b"/")
        lib.lua_setfield(vm, -10002, b"CROSSING_TEMPLATES")
    if args.crossing:
        label = texts["TEXT_V2_BELLICOURT_00_DESC"]
        size = b"16" if "16 basic trenches:" in label else b"6"
        assert (size == b"6") == ("two basic trenches per route." in label)
    if wood:
        size = b"8"
        if args.wood_plan:
            xy = positions(wood)
        coords = ",".join(str(value) for k in "SNABXY" for value in xy[k])
        lib.lua_pushstring(vm, coords.encode("ascii"))
        lib.lua_setfield(vm, -10002, b"FIELD_COORDS")
    if args.crossing or wood:
        lib.lua_pushstring(vm, size)
        lib.lua_setfield(vm, -10002, b"CROSSING_COUNT")
    lib.lua_pushstring(vm, os.fsencode(root / "lua/MapScripts") + b"/")
    lib.lua_setfield(vm, -10002, b"V2_SCRIPTS")
    lib.lua_pushstring(vm, "\n".join(traces).encode("ascii"))
    lib.lua_setfield(vm, -10002, b"PAIRED_TRACES")
    lib.lua_pushstring(vm, bands.encode("ascii"))
    lib.lua_setfield(vm, -10002, b"FIELD_BANDS")
    lib.lua_pushstring(vm, d4.encode("ascii"))
    lib.lua_setfield(vm, -10002, b"D4_MODE")  # Lua 5.1 LUA_GLOBALSINDEX
    if lib.luaL_loadfile(vm, b"tools/lua/replay.lua") or lib.lua_pcall(vm, 0, 0, 0):
        raise SystemExit(lib.lua_tolstring(vm, -1, None).decode(errors="replace"))
    if observe:
        lib.lua_getfield(vm, -10002, b"OBSERVER_RUNS")
        reports = lib.lua_tolstring(vm, -1, None).decode("ascii").split("\n\n")
        assert len(reports) == REPORT_COUNT
        for i, report in enumerate(reports):
            reply = "decline" if i % 3 == 1 else "accept"
            seat = "allied" if i < REPORTS_PER_SEAT else "german"
            actual = compare(report.splitlines(), observed, seat, reply)
            assert actual["allied"] == i % 6 // 3 and actual["german"] == 1 - actual["allied"]
            assert actual["start"] == (900, 800) and not actual["other_bits"]
            for phase, delta in actual["human_ai_changes"].items():
                assert delta == (0, 50 if phase == "deployment to offer" else 0)
        print("Bellicourt diagnostic: 12 simulated openings compared with the two saved object lists")
finally:
    lib.lua_close(vm)
