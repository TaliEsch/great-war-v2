"""Private single-player assembly: both campaign seats, HQ Relief and the two skirmishes."""

import copy
import os
import re
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from importlib import import_module
from pathlib import Path

from tools.twwf import game_data, march, pilot, player_mod_settings, presentation, stock_fixes
from tools.twwf import package as pkg

GUIDE = "docs/FRONT.md"
SECTORS = "Data/XML/V2_CampaignFields.xml"
ROUTES = pkg.LUA + "V2/Mechanics/depthData.lua"
SURVEY = pkg.LUA + "V2/Mechanics/V2_CampaignFields.lua"
FIELD_TITLE_BYTES = 28
ORNES = "Data/XML/V2_Ornes.xml"
GROUND = "Data/XML/V2_GroundEffects.xml"
BREAD = "Data/XML/V2_Bread.xml"
BOMBERS = "Data/XML/V2_Bombers.xml"
HELD_GROUND_STATE = "Data/XML/V2_HeldGroundState.xml"
SPECIALIST_AUDIO = "Data/XML/V2_SpecialistAudio.xml"
LEGION_SAPPERS = "Data/XML/V2_LegionSappers.xml"
TANK_ARMOR_SUPPORT = "Data/XML/V2_TankArmorSupport.xml"
UNIT_OMISSIONS = "Data/XML/V2_UnitOmissions.xml"
TACTICAL_AI_XML = "Data/XML/AIDefaultPersonalities.xml"
TACTICAL_AI_FILES = (
    pkg.AI_ENTRY,
    *(f"{pkg.LUA}V2/Mechanics/enemy_commander{s}.lua" for s in ("", "Data", "_attack", "_attackData")),
    *(f"{pkg.LUA}V2/Mechanics/general_personas{s}.lua" for s in ("", "Data")),
    *(f"{pkg.LUA}V2/Mechanics/trench_siting{s}.lua" for s in ("", "Data")),
    f"{pkg.LUA}V2/Mechanics/unit_traitsData.lua",
    *(
        f"{pkg.LUA}AI/V2_Strategies/V2_AI_{n}.lua"
        for n in ("Fortify", "Defense", "Attack", "TrenchSiting", "UnitTraits")
    ),
)
# Optional positive-only Over the Top compatibility modules shipped in the player front build
# only (excluded from stock-only skirmish test kits that reuse `TACTICAL_AI_FILES`).
OPTIONAL_OTT_AI_FILES = (
    f"{pkg.LUA}V2/Mechanics/ott_unit_traitsData.lua",
    f"{pkg.LUA}AI/V2_Strategies/V2_AI_OTTUnitTraits.lua",
)
STRATEGIC_AI_FILES = (
    pkg.AI_STRATEGIC_ENTRY,
    *(f"{pkg.LUA}V2/Mechanics/enemy_commander_strategic{s}.lua" for s in ("", "Data")),
    f"{pkg.LUA}AI/V2_Strategies/V2_AI_Strategic.lua",
)
CARD = "Data/XML/V2_Reverse.xml"
TEXT = "mod/Data/Text/V2_Reverse.tsv"
ALLIES_1914 = "CAMPAIGN_STRATEGIC_ALLIES_00"
GERMAN_1914 = "CAMPAIGN_STRATEGIC_CENTRAL_POWERS_00"
NATIVE = ("intel", "railheads", "trials", "rain")
VERSION_LOW = "32"
FRONT = (
    "PRIVATE. 1916: 261 fixed battlefields in 105 regions. Relief and Bread. Belleau and Bellicourt. New games only."
)
FRESH = {pkg.LUA + "V2/" + k + ".lua" for k in ("Config", "Core", "Log", "Store", "Util")}
SKIRMISH_STEMS = ("V2_BELLICOURT_00", "V2_WAIST_00")
UNUSED_SKIRMISH_PASSABILITY = frozenset(
    f"Data/Art/Maps/Passability/{stem}_ALLIED_CTRL.{ext}" for stem in SKIRMISH_STEMS for ext in ("cpd", "gpd")
)
_UNUSED_SKIRMISH_PASSABILITY_CF = frozenset(path.casefold() for path in UNUSED_SKIRMISH_PASSABILITY)
LEGAL_FILES = {
    "LICENSE": "LICENSE",
    "NOTICE.md": "NOTICE.md",
    "CREDITS.md": "CREDITS.md",
    "THIRD_PARTY_NOTICES.md": "engine/graphics/THIRD_PARTY_NOTICES.md",
}
# Only these four reviewed adapters can talk to the engine. Pin the final bytes,
# not just API names: a second use or a changed condition needs review too.
ADAPTERS = {
    "V2_FirstField": "7a7ff8d870d316047f61944de87fe3cd35256b02f983f26b33b96cd5889cd024",
    "V2_MarchLaunch": "3d5969f33d6ba2be04760f9d71a1ed15a05cf7623db0b3e123c213f38ec5e80a",
    "V2_MarchOrders": "a45baf780bbd124e4601e18bc3f4172900eedccada01bb9a1456a287aa748f70",
    "V2_Return": "1372754ff0f191f18f49e8b6072e657be6efa7abb48486dcd525d7fc87264e78",
}


def _entries(files):
    # On the opening map Handover itself imports stock. restricted_require does
    # not memoise modules. If the name isn't ready, leave the decision to
    # Handover: it checks the actual instance again at objective setup.
    path = march.SCRIPTS + "V2_FirstField.lua"
    stock = b"require('MapScripts.FAR_20x22_MAP_03')"
    pkg.require(files[path].count(stock) == 1)
    files[path] = files[path].replace(
        stock,
        b"""local ok, leaf = pcall(Get_Instance_Name)
if not ok or type(leaf) ~= 'string' or leaf:upper() == 'FAR_20X25_MAP_02_000_ALLIED_1916' then
    require('MapScripts.V2_Handover')
else
    require('MapScripts.FAR_20x22_MAP_03')
end
require('MapScripts.V2_Ground_Frost')""",
    )
    # Only the private rehearsal accepts an old bridge. Refuse a count request
    # here even on load; the original campaign Main still runs exactly once.
    path = march.SCRIPTS + "V2_MarchLaunch.lua"
    for name in (b"clear", b"reset"):
        guard = b"if " + name + b" then"
        pkg.require(files[path].count(guard) == 1)
        files[path] = files[path].replace(guard, b"assert(" + name + b", 'standing rules required')\n        do")


def _register(files):
    march._maps(files)
    entries = ET.fromstring(files[march.CAMPAIGN])
    # The bare leaf is the first age band, not a parent alias.
    opening = ET.SubElement(entries, "Instance", Name=march.HOME.removesuffix("_1916"), Modify="")
    ET.SubElement(opening, "LuaMapScriptName").text = r"lua\MapScripts\V2_MarchOrders.lua"
    allied = entries.find(f"Instance[@Name='{march.ALLIES}']/LuaMapScriptName")
    pkg.require(allied.text == r"lua\MapScripts\V2_MarchLaunch.lua")
    allied.text = r"lua\MapScripts\V2_Bread.lua"
    for name, script in (
        (ALLIES_1914, r"lua\MapScripts\V2_Bread.lua"),
        (GERMAN_1914, r"lua\MapScripts\V2_Guided_German.lua"),
        (pilot.GERMAN, r"lua\MapScripts\V2_Guided_German.lua"),
    ):
        seat = ET.SubElement(entries, "Instance", Name=name, Modify="")
        ET.SubElement(seat, "LuaMapScriptName").text = script
    files[march.CAMPAIGN] = pkg.xml_bytes(entries)
    files[ORNES] = files[pilot.FIELDS].replace(march.TARGET, b"V2_THIONVILLE_EXT_SLICE3_ALLIED_1916")
    links = ET.fromstring(files[pkg.CONFIG])
    for path in (ORNES, SECTORS, pkg.FIELDS):
        ET.SubElement(links.find("ModConfig/AdditionalInstancesXMLFiles"), "Entry").text = Path(path).name
    files[pkg.CONFIG] = pkg.xml_bytes(links)


def _ground(files):
    # Variants resolve before Modify. Neither stock children nor a new approach
    # inheriting a dated stock map will see a later patch to its parent.
    root = ET.fromstring(files[GROUND])
    (base,) = root
    (regions,) = base
    pkg.require(
        base.attrib
        == {
            "Name": "V2_Campaign_Ground",
            "Variant": "Base_SimpleRTS_Campaign_Region_Instance",
            "CanInstantiate": "false",
        }
    )
    pkg.require(regions.tag == "RegionEffectGenerators")
    game_data.check_ground(regions, GROUND)
    for name in game_data.PAINTED:
        entry = ET.SubElement(root, "Instance", Name=name, Modify="")
        entry.append(copy.deepcopy(regions))
        ET.SubElement(entry, "LuaMapScriptName").text = r"lua\MapScripts\V2_Ground_Painted.lua"
    files[GROUND] = pkg.xml_bytes(root)
    for path in (pilot.FIELDS, ORNES, SECTORS):
        fields = ET.fromstring(files[path])
        for entry in fields:
            if entry.get("Variant") == base.get("Variant"):
                entry.set("Variant", base.attrib["Name"])
            else:
                pkg.require(entry.find("MapFileName") is None and entry.find("RegionEffectGenerators") is None)
                entry.append(copy.deepcopy(regions))
        files[path] = pkg.xml_bytes(fields)
    links = ET.fromstring(files[pkg.CONFIG])
    (group,) = links.findall("ModConfig/AdditionalInstancesXMLFiles")
    first = ET.Element("Entry")
    first.text = Path(GROUND).name
    group.insert(0, first)
    files[pkg.CONFIG] = pkg.xml_bytes(links)


def _surveys(files, headings=None):
    # Read the same Lua that will ship. Pilot fields have no surveyed reserve
    # line and retain their original, separately pinned deployment recipes.
    lua, _ = pilot.replay_inputs(pkg.ROOT, None)
    script = b"package.preload['V2.Mechanics.V2_CampaignFields'] = function()\n" + files[SURVEY] + b"\nend\n"
    script += b"local function routes()\n" + files[ROUTES] + b"\nend\n"
    script += b"""
local data = routes()
local function centres(points)
    local list = {}
    for i, xy in ipairs(points) do list[i] = table.concat(xy, ',') end
    return table.concat(list, ';')
end
local armies = { Faction1_Strategic = 'ALLIED', Faction2_Strategic = 'GERMAN' }
for region, route in pairs(data.routes) do
    for level, name in pairs(route.sites) do
        local site = assert(data.sites[name])
        if name ~= 'opening' and name ~= 'bezonvaux' and name ~= 'ornes' then
            assert(site.relief and not site.stock, 'missing campaign survey')
            local home, away = site.relief.F1, site.relief.F2
            assert(#home > 0 and #away > 0, 'both armies need reserve sites')
            assert(site.homeY * site.awayY < 0)
            if site.homeY > 0 then home, away = away, home end
            if site.parent then
                local stem = assert(site.instance:match('^(V2_[A-Z_]+_D0_APPROACH)_1916$'))
                assert(site.early == stem .. '_1914' and site.late == stem .. '_1918')
                assert(armies[route.attacker], 'unknown approach army')
                assert(level == 1 and (route.maximum == 4 or route.maximum == 5))
                local side = site.homeY < 0 and 'ALLIED' or 'GERMAN'
                local family = assert(site.parent:match('^(.-)_000_' .. side .. '_191[56]$'))
                assert(family:match('^FAR_%d+X%d+_MAP_%d%d$') or family:match('^FAR_%d+X%d+_MAP_%d%d_V1$'))
            end
            print(name, site.instance, site.homeX, site.homeY, site.awayX, site.awayY,
                centres(home), centres(away), site.parent or '-', region, level, site.title)
        end
    end
end
"""
    raw = subprocess.run([lua, "-"], input=script, capture_output=True, check=True).stdout

    def line(text):
        return [list(map(int, pair.split(","))) for pair in text.split(";") if pair]

    for row in sorted(raw.decode("utf-8").splitlines()):
        name, leaf, x, y, u, v, south, north, parent, region, level, title = row.split("\t")
        if headings is not None and not title.isascii():
            pkg.require(title.isprintable() and len(title.encode("utf-8")) <= FIELD_TITLE_BYTES)
            place = title.partition(": ")[2]
            if not place.isascii():
                tag = f"TEXT_V2_SITE_{region}_{level}"
                pkg.require(tag not in headings)
                headings[tag] = place
            for role, prefix in (("ATTACK", "Attacking"), ("DEFEND", "Defending")):
                tag = f"TEXT_V2_FIELD_{role}_{region}_{level}"
                pkg.require(tag not in headings)
                headings[tag] = f"{prefix} {title}"
                headings[tag + "_HELD"] = "Held: no works, 4 infantry, no tanks | " + headings[tag]
                headings[tag + "_FULL"] = "Held: 4/4 infantry, no works or tanks | " + headings[tag]
        pkg.require(re.fullmatch("[a-z][a-z0-9]*", name))
        yield (
            name,
            {
                "leaf": leaf,
                **({"parent": parent} if parent != "-" else {}),
                "home": [int(x), int(y)],
                "away": [int(u), int(v)],
                "starts": {"SOUTH": line(south), "NORTH": line(north)},
            },
        )


def _sectors(rev, files):
    defence = import_module("tools.maps.mapformat.defence")
    base = files[ROUTES]
    pkg.require(base.count(b"return {") == 1 and SECTORS not in files)
    files[ROUTES] = base.replace(b"return {", b"return require('V2.Mechanics.V2_CampaignFields') {")
    entries = ET.Element("Instances")
    headings = {}
    for name, spec in _surveys(files, headings):
        if "parent" in spec:
            # The dated stock variant supplies its own control, art and movement files.
            parent = spec["parent"].replace("X", "x", 1)
            # Native build 17044257 has both 1915/17 and 1916/18 surface pairs.
            # Alias dates remain common so the exported battle-age policy stays uniform.
            family, year = parent.rsplit("_", 1)
            pkg.require(year in {"1915", "1916"} and spec["leaf"].endswith("_1916"))
            late = family + ("_1917" if year == "1915" else "_1918")
            for date, source in (("_1914", family), ("_1916", parent), ("_1918", late)):
                alias = spec["leaf"].removesuffix("_1916") + date
                pkg.require(source in game_data.CAMPAIGN_BATTLEFIELDS)
                entry = ET.SubElement(entries, "Instance", Name=alias, Variant=source)
                ET.SubElement(entry, "LuaMapScriptName").text = r"lua\MapScripts\V2_ApproachOrders.lua"
            continue
        path = f"maps/{name}/land.json"
        pins = pkg.snapshot(rev, [path])[path]
        folder = pkg.WORK / "baked" / name
        layers = defence.baked(folder, pins, spec, defence.fort_grid.PERIOD[0])
        pkg.require(files.keys().isdisjoint(layers))
        # 246 six-layer sets exceed the build host's safe memory allowance.
        # Only immutable native art can be referenced by pin, never XML or scripts.
        for key, data in layers.items():
            if not key.startswith("Data/Art/"):
                files[key] = data
                continue
            files[key] = pkg.CampaignLayer(folder / Path(key).name, pkg.digest(data))
        field = files[pilot.FIELDS].replace(march.TARGET, spec["leaf"].encode("ascii"))
        (entry,) = ET.fromstring(field)
        entries.append(entry)
    pkg.require(len(entries) > 0)
    files[SECTORS] = pkg.xml_bytes(entries)
    return headings


def _captions(rev, files, headings):
    labels = pkg.rows(files)
    del files[pkg.CSV]
    bread = "mod/Data/Text/V2_Bread.tsv"
    docs = pkg.snapshot(rev, ["mod/" + CARD, TEXT, bread])
    pkg.bind_quote(files, CARD, docs["mod/" + CARD], pkg.fallback_labels(docs[TEXT]))
    links = ET.fromstring(files[pkg.CONFIG])
    (objects,) = links.findall("ModConfig/AdditionalGameObjectXMLFiles")
    ET.SubElement(objects, "Entry").text = Path(BREAD).name
    files[pkg.CONFIG] = pkg.xml_bytes(links)
    card = pkg.rows(files)
    pkg.require(card[0] == labels[0])
    extra = pkg.rows({pkg.CSV: pkg.english_table(pkg.fallback_labels(docs[bread]))})
    pkg.require(extra[0] == labels[0])
    fields = pkg.rows({pkg.CSV: pkg.english_table(headings)})
    pkg.require(fields[0] == labels[0])
    combined = labels + card[1:] + extra[1:] + fields[1:]
    pkg.require(len({row[0].casefold() for row in combined}) == len(combined))
    files[pkg.CSV] = pkg.encode_rows(combined)


def _allied(rev, files):
    # Allied Main calls the campaign observer, which alone starts stock. Never
    # install Bread on the other seat or let the loader run the stock entry twice.
    entry = march.SCRIPTS + "V2_Bread.lua"
    hooks = pkg.LUA + "V2/Hooks.lua"
    names = [
        BREAD,
        entry,
        hooks,
        *(pkg.LUA + "V2/Mechanics/" + n for n in ("bread.lua", "breadData.lua", "luxury.lua")),
    ]
    pkg.require(files.keys() & set(names) == {hooks})
    blobs = pkg.snapshot(rev, ["mod/" + name for name in names])

    # Bread needs briefing() from today's Hooks. Preserve the played tactical listener.
    def battle(script):
        return script.split(b"function hooks.battle(", 1)[1].split(b"\nend\n", 1)[0]

    pkg.require(battle(files[hooks]) == battle(blobs["mod/" + hooks]))
    files.update({name: blobs["mod/" + name] for name in names})
    stock = b"require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')"
    for seat in (entry, march.SCRIPTS + "V2_Guided_German.lua"):
        pkg.require(files[seat].count(stock) == 1)
        files[seat] = files[seat].replace(
            stock, b"require('MapScripts.V2_MarchLaunch')\nrequire('MapScripts.V2_FieldPost')"
        )


def _skirmish_stems(files):
    fields = ET.fromstring(files[pkg.FIELDS])
    for entry in fields:
        stem = entry.get("Name")
        if entry.tag == "Instance" and stem in SKIRMISH_STEMS:
            pkg.require(entry.findtext("PassabilityFilePrefix") == stem + "_SHARED")
            yield stem


def _drop_unused_skirmish_passability(files):
    # Skirmish instances bind PassabilityFilePrefix to *_SHARED; the four *_ALLIED_CTRL.{cpd,gpd}
    # sidecars saved by the editor are never read by the game.
    for stem in _skirmish_stems(files):
        for ext in ("cpd", "gpd"):
            shared = f"Data/Art/Maps/Passability/{stem}_SHARED.{ext}"
            unused = f"Data/Art/Maps/Passability/{stem}_ALLIED_CTRL.{ext}"
            pkg.require(shared in files and unused in files)
            del files[unused]
    pkg.require(all(key.casefold() not in _UNUSED_SKIRMISH_PASSABILITY_CF for key in files))


def _check_skirmish_passability(files):
    pkg.require(all(key.casefold() not in _UNUSED_SKIRMISH_PASSABILITY_CF for key in files))
    for stem in _skirmish_stems(files):
        for ext in ("cpd", "gpd"):
            pkg.require(f"Data/Art/Maps/Passability/{stem}_SHARED.{ext}" in files)


def _pack_sobs(files):
    # Convert every signed text SOB (sectors, both pilots, both skirmishes) in memory at the
    # packaging boundary, verifying readback equivalence against the signed text for every member.
    sob_pack = import_module("tools.maps.mapformat.sob_pack")
    for key in sorted(files):
        if not key.lower().endswith(".sob"):
            continue
        raw = pkg._member(files[key])
        pkg.require(not sob_pack.is_binary(raw))
        packed = sob_pack.pack_sob(raw, verify=False)
        sob_pack.verify_sob(raw, packed)
        pkg.require(sob_pack.is_binary(packed))
        files[key] = packed


def _check_packed_sobs(files):
    sob_pack = import_module("tools.maps.mapformat.sob_pack")
    for key in sorted(files):
        if not key.lower().endswith(".sob"):
            continue
        raw = pkg._member(files[key])
        pkg.require(sob_pack.is_binary(raw))
        sob_pack.parse_binary_sob(key, raw)


def _check_skirmish_sobs(files, pair):
    sob_pack = import_module("tools.maps.mapformat.sob_pack")
    for key, text in sorted(pair.items()):
        if not key.lower().endswith(".sob"):
            continue
        pkg.require(key in files and not sob_pack.is_binary(text))
        packed = pkg._member(files[key])
        pkg.require(sob_pack.is_binary(packed))
        sob_pack.verify_sob(text, packed)
        pkg.require(packed == sob_pack.pack_sob(text, verify=False))


def check_player(files):
    """Keep the ordinary no-engine ban on every other file, including the skirmishes."""
    rest = files.copy()
    for key, pin in ADAPTERS.items():
        pkg.require(pkg.digest(rest.pop(march.SCRIPTS + key + ".lua")) == pin)
    player_mod_settings.verify_and_strip(rest)
    pkg.player_only(rest)
    # The authenticated Relief listener observes a stock Continue choice. It
    # does not send any choice. Require its exact passive comparison once.
    hooks = pkg.LUA + "V2/Hooks.lua"
    choice = b"or script == 'HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue'"
    pkg.require(files[hooks].count(choice) == 1)
    march.check_player(files | {hooks: files[hooks].replace(choice, b"")})
    pkg.reject_shortcuts(rest, b"remove_structure", b"clear_native_recreate_rules", b"camera")
    pkg._observer_flags(files[pilot.CONFIG], enabled=True, receipt=False)
    pkg.require(len({key.casefold() for key in files}) == len(files))
    pkg.require(not any(key.lower().endswith((".dll", ".exe")) for key in files))
    game_data.unique_scripts([Path(key) for key in files if key.lower().endswith(".lua")])
    _check_skirmish_passability(files)
    _check_packed_sobs(files)


def _tactical_objects(rev, files):
    static_paths = (BOMBERS, SPECIALIST_AUDIO, LEGION_SAPPERS)
    generated = {
        TANK_ARMOR_SUPPORT: stock_fixes.tank_armor_support_xml(),
        UNIT_OMISSIONS: stock_fixes.unit_omissions_xml(),
    }
    xml_paths = (*static_paths, *generated)
    existing = {k.casefold() for k in files}
    for xml_path in xml_paths:
        pkg.require(xml_path.casefold() not in existing)
    blobs = pkg.snapshot(rev, ["mod/" + xml_path for xml_path in static_paths])
    links = ET.fromstring(files[pkg.CONFIG])
    (objects,) = links.findall("ModConfig/AdditionalGameObjectXMLFiles")
    for xml_path in xml_paths:
        files[xml_path] = blobs["mod/" + xml_path] if xml_path in static_paths else generated[xml_path]
        ET.SubElement(objects, "Entry").text = Path(xml_path).name
    files[pkg.CONFIG] = pkg.xml_bytes(links)


def _held_ground_state(rev, files):
    pkg.require(HELD_GROUND_STATE.casefold() not in {k.casefold() for k in files})
    files[HELD_GROUND_STATE] = pkg.snapshot(rev, ["mod/" + HELD_GROUND_STATE])["mod/" + HELD_GROUND_STATE]
    links = ET.fromstring(files[pkg.CONFIG])
    config = links.find("ModConfig")
    states = config.find("AdditionalObjectStateXMLFiles")
    if states is None:
        states = ET.SubElement(config, "AdditionalObjectStateXMLFiles")
    ET.SubElement(states, "Entry").text = Path(HELD_GROUND_STATE).name
    files[pkg.CONFIG] = pkg.xml_bytes(links)


def _tactical_ai(rev, files):
    # Promote tested Stage 1+2(+3b)+5 tactical, Stage 4 personas, and Stage 6a+6b strategic AI verbatim:
    # zero TEST scripts/receipts, stock difficulty presets & weather untouched.
    ai_files = (*TACTICAL_AI_FILES, *OPTIONAL_OTT_AI_FILES, *STRATEGIC_AI_FILES)
    names = (TACTICAL_AI_XML, *ai_files)
    pkg.require(set(map(str.casefold, names)).isdisjoint(map(str.casefold, files)))
    blobs = pkg.snapshot(rev, ["mod/" + name for name in ai_files])
    files.update({name: blobs["mod/" + name] for name in ai_files})
    files[TACTICAL_AI_XML] = pkg.build_personalities_xml(
        r"lua\AI\V2_BestAI_Tactical.lua",
        r"lua\AI\V2_BestAI_Strategic.lua",
    )


def assemble(rev, pair, order, art, *, media_dir=None):
    """Start with the verified old build. Replace its one campaign binding, not Relief itself."""
    files = pkg.combine(pair, order, art)
    pkg.verify_trial(files, pair, order, art)
    _drop_unused_skirmish_passability(files)
    del files[pkg.RELIEF_XML]
    meta = ET.fromstring(files[pkg.META])
    meta.find("ModInfo/Author").text = "The Great War V2 Team"
    meta.find("ModInfo/VersionLow").text = VERSION_LOW
    meta.find("ModInfo/Description").text = FRONT
    files[pkg.META] = pkg.xml_bytes(meta)
    names = {pilot.FIELDS, GROUND, SURVEY, *(pkg.LUA + "V2/" + k + ".lua" for k in march.MODULES)}
    names.update(
        march.SCRIPTS + script for script in ("V2_Ground_Frost.lua", "V2_Ground_Painted.lua", "V2_Guided_German.lua")
    )
    targets = {"mod/" + name: name for name in names}
    targets["tools/lua/V2_FieldPost.lua"] = march.SCRIPTS + "V2_FieldPost.lua"
    targets.update(
        {f"tools/lua/return/{k}.lua": march.SCRIPTS + k + ".lua" for k in (*march.ENTRIES, "V2_ApproachOrders")}
    )
    pkg.require(files.keys() & set(targets.values()) == FRESH)
    files.update({targets[k]: data for k, data in pkg.snapshot(rev, targets).items()})
    pkg._observer_flags(files[pilot.CONFIG], enabled=False, receipt=False)
    files[pilot.CONFIG] = files[pilot.CONFIG].replace(b"enabled = false,", b"enabled = true,")
    _entries(files)
    _allied(rev, files)
    _register(files)
    headings = _sectors(rev, files)
    _ground(files)
    _captions(rev, files, headings)
    pkg.add_campaign_rules(rev, files, NATIVE)
    _tactical_objects(rev, files)
    _held_ground_state(rev, files)
    _tactical_ai(rev, files)
    for spec in (
        ("bezonvaux", "revised-bezonvaux", "revised", "salient"),
        ("ornes", "revised-ornes", "revised", "revised-lines"),
    ):
        pkg._southern_field(rev, files, spec)
    player_mod_settings.attach(rev, files)
    legal = pkg.snapshot(rev, LEGAL_FILES.values())
    existing_lower = {k.casefold() for k in files}
    for dst, src in LEGAL_FILES.items():
        pkg.require(dst.casefold() not in existing_lower)
        files[dst] = legal[src]
    presentation.attach(rev, files, media_dir)
    _pack_sobs(files)
    check_player(files)
    return files


def replay(root, stock=None):
    """Run the combined campaign and Relief adapters directly from the extraction."""
    lua, paths = pilot.replay_inputs(root, stock)
    if stock is None:
        paths.append("")
    else:
        pkg.rain_buyer(lua, root, stock)
    for script in (
        "march",
        "handover",
        "front_memory",
        "test_enemy_commander_stage2",
        "test_enemy_commander_strategic",
        "test_general_personas",
        "test_trench_siting",
        "test_unit_traits",
        "test_ott_unit_traits",
    ):
        subprocess.run([lua, "tools/lua/" + script + ".lua", *paths, "front"], cwd=pkg.ROOT, check=True)
    subprocess.run([lua, "tools/lua/test_ai_cheats.lua", str(root / pkg.LUA) + "/", "front"], cwd=pkg.ROOT, check=True)


def campaign_files(root, keep=()):
    """Retain the original pair for skirmish replay; verify other field art on demand."""
    files = {}
    for path in root.rglob("*"):
        if path.is_file():
            name = path.relative_to(root).as_posix()
            data = path.read_bytes()
            if name not in keep and name.startswith(("Data/Art/Maps/", "Data/Art/Textures/SRGB/")):
                files[name] = pkg.CampaignLayer(path, pkg.digest(data))
            else:
                files[name] = data
    return files


def validate(root, pair, stock, validate_pair, *, manifest_raw=None):
    """Check the actual combined registrations, then replay each unmodified skirmish."""
    files = campaign_files(root, pair)
    check_player(files)
    _check_skirmish_sobs(files, pair)
    for legal_name in LEGAL_FILES:
        pkg.require(legal_name in files)
    game_data.check_xml(root, stock)
    if manifest_raw is not None:
        presentation.validate_extracted(root, manifest_raw)
    pkg.rain_rule(files["Data/XML/V2_Rain.xml"])
    labels = pkg.rows(pair)
    pkg.require(pkg.rows(files)[: len(labels)] == labels)
    restored = {pkg.CONFIG, pkg.META, pkg.CSV}
    with tempfile.TemporaryDirectory(dir=pkg.WORK, prefix="player-") as tmp:
        campaign = Path(tmp) / "campaign"
        pkg.stage(campaign, {k: v for k, v in files.items() if k.endswith(".lua") and k not in pair})
        game_data.check_lua(campaign, stock, pkg.WORK / "web/manual.txt")
        fields = Path(tmp) / "V2"
        pkg.stage(
            fields,
            {
                k: v
                if (k in restored or k.casefold() in _UNUSED_SKIRMISH_PASSABILITY_CF or k.lower().endswith(".sob"))
                else files[k]
                for k, v in pair.items()
            },
        )
        validate_pair(fields)
    replay(root, stock)


def checked_stock():
    """Authenticate the same campaign inputs for the player build and its test overlays."""
    stock = pkg.WORK / "game/ModTools/src"
    # The twelve approaches inherit their control and movement files from dated parents.
    pkg.require(pkg.digest((stock / "xml/Instances.xml").read_bytes()) == pkg.UPKEEP_INSTANCES)
    pkg.front_stock(stock)
    pkg.rain_stock(stock)
    pkg.bombers_stock(stock)
    pkg.intel_stock(stock)
    pkg.railheads_stock(stock)
    pkg.check_ai_entry_stock(stock)
    for seat in (pilot.GERMAN, march.ALLIES):
        pkg._campaign_entry(seat)
    for seat in (ALLIES_1914, GERMAN_1914):
        pkg._campaign_entry(seat, regions=r"Strategic\Regions.xml")
    return stock


def seal_test(guide, name, assemble_test, exercise, art):
    """Seal a campaign TEST archive against the same checked stock as the player front."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(guide)
    stock = checked_stock()
    pair = pkg.original(pkg.PAIR_PIN)
    placeholder = art if art is not None else pkg.manager_jpeg(pkg.manager_frame()[0])
    files = assemble_test(rev, pair, pkg.original(pkg.ORDER_PIN), placeholder)
    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))
    return pkg._test_archive(rev, out, files, name, lambda root: exercise(rev, root, stock, pair))


def build(art, validate_pair, *, media_dir=None):
    """One clean revision and one checked extraction. No installer or launch path."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE, extra=tuple(sorted(LEGAL_FILES.values())))
    stock = checked_stock()
    pair = pkg.original(pkg.PAIR_PIN)
    files = assemble(rev, pair, pkg.original(pkg.ORDER_PIN), art, media_dir=media_dir)
    manifest_raw = (
        None if media_dir is None else pkg.snapshot(rev, [presentation.MANIFEST_CSV])[presentation.MANIFEST_CSV]
    )
    bundle = pkg._manifest(pkg.payload(files), rev, GUIDE)
    out = Path(tempfile.mkdtemp(prefix="integrated-", dir=pkg.WORK))
    return pkg._seal(
        bundle,
        out,
        f"V2-integrated-{rev[:12]}.zip",
        lambda root: validate(root, pair, stock, validate_pair, manifest_raw=manifest_raw),
        "V2",
    )
