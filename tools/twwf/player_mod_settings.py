"""Standalone Mod Settings + AI Cheats player-front assembly and verification.

Composes Mod Settings UI, Server/MapRelay, AI Cheats, the single-key pinned KV adapter
(`tools/lua/V2_AICheatsKV.lua` staged as `ModSettings/AICheatsKV.lua`), and additive
`Data/XML/V2_ModSettingsRelay.xml` bindings onto `player_front` without modifying any of
the four pinned March adapters (`V2_FirstField`, `V2_MarchLaunch`, `V2_MarchOrders`,
`V2_Return`), any stock difficulty presets, or the two unmodified skirmishes.
"""

from pathlib import Path
from xml.etree import ElementTree as ET

from tools.twwf import ai_cheats, game_data, march
from tools.twwf import package as pkg
from tools.twwf.validation import require

KV_ADAPTER_SRC = ai_cheats.KV_ADAPTER_SRC
KV_ADAPTER_PATH = ai_cheats.KV_ADAPTER_PATH
KV_ADAPTER_PIN = ai_cheats.KV_ADAPTER_PIN
XML_PATH = ai_cheats.XML_PATH
TEXT_SRC = "mod/" + ai_cheats.TEXT_PATH
RELAY_XML_PATH = "Data/XML/V2_ModSettingsRelay.xml"
STRAT_RELAY_SCRIPT = ai_cheats.STRAT_RELAY_SCRIPT
TAC_RELAY_SCRIPT = ai_cheats.TAC_RELAY_SCRIPT
MARCH_RELAY_SCRIPT = r"lua\MapScripts\V2_ModSettingsMarchRelay.lua"
APPROACH_RELAY_SCRIPT = r"lua\MapScripts\V2_ModSettingsApproachRelay.lua"
PAINTED_RELAY_SCRIPT = r"lua\MapScripts\V2_ModSettingsPaintedRelay.lua"

STRATEGIC_SEATS = (
    "CAMPAIGN_STRATEGIC_ALLIES_00",
    "CAMPAIGN_STRATEGIC_ALLIES_01",
    "CAMPAIGN_STRATEGIC_CENTRAL_POWERS_00",
    "CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01",
)

SCRIPT_WRAPPERS = {
    r"lua\MapScripts\V2_MarchOrders.lua".casefold(): MARCH_RELAY_SCRIPT,
    r"lua\MapScripts\V2_ApproachOrders.lua".casefold(): APPROACH_RELAY_SCRIPT,
    r"lua\MapScripts\V2_Ground_Painted.lua".casefold(): PAINTED_RELAY_SCRIPT,
}

# Player-clean Lua modules from mod/ (strictly excludes V2_DllModsUI and all TEST files).
MOD_LUA = (
    pkg.LUA + "SetupEmptyUI.lua",
    pkg.LUA + "ModSettings/Registry.lua",
    pkg.LUA + "ModSettings/ModStore.lua",
    pkg.LUA + "ModSettings/Server.lua",
    pkg.LUA + "ModSettings/AICheatsBridge.lua",
    pkg.LUA + "ModSettings/MapRelay.lua",
    pkg.LUA + "ModSettings/Specs/Index.lua",
    pkg.LUA + "ModSettings/Specs/V2_AICheatsSpec.lua",
    pkg.LUA + "UI/V2_UiCommon.lua",
    pkg.LUA + "UI/V2_ModSettingsUI.lua",
    pkg.LUA + "V2/Mechanics/ai_cheats.lua",
    pkg.LUA + "V2/Mechanics/ai_cheatsData.lua",
    march.SCRIPTS + "V2_ModSettingsStratRelay.lua",
    march.SCRIPTS + "V2_ModSettingsTacRelay.lua",
    march.SCRIPTS + "V2_ModSettingsPaintedRelay.lua",
)

# Pure-require composition wrappers staged from tools/lua/ (zero V2Engine, zero edits to return/).
WRAPPER_LUA = {
    "tools/lua/V2_ModSettingsMarchRelay.lua": march.SCRIPTS + "V2_ModSettingsMarchRelay.lua",
    "tools/lua/V2_ModSettingsApproachRelay.lua": march.SCRIPTS + "V2_ModSettingsApproachRelay.lua",
}

SKIRMISH_XML = Path(pkg.FIELDS).name.casefold()
SEAT_SET_CF = {s.casefold() for s in STRATEGIC_SEATS}


def _rewrite_existing_xmls(files):
    """Wrap existing V2 campaign/tactical Instance entries in place (zero duplicate Instances)."""
    links = ET.fromstring(files[pkg.CONFIG])
    xml_names = [el.text for el in links.findall("ModConfig/AdditionalInstancesXMLFiles/Entry") if el.text]
    declared_cf = set()
    seats_bound_cf = set()
    for name in xml_names:
        if name.casefold() == SKIRMISH_XML:
            continue
        path = "Data/XML/" + name
        if path not in files:
            continue
        root = ET.fromstring(files[path])
        changed = False
        for inst in root:
            if inst.tag != "Instance":
                continue
            inst_name = inst.get("Name")
            if not inst_name:
                continue
            cf = inst_name.casefold()
            declared_cf.add(cf)
            if cf in SEAT_SET_CF:
                vc = inst.find("LuaVictoryConditionsScriptName")
                if vc is None:
                    vc = ET.SubElement(inst, "LuaVictoryConditionsScriptName")
                vc.text = STRAT_RELAY_SCRIPT
                seats_bound_cf.add(cf)
                changed = True
                continue
            script_el = inst.find("LuaMapScriptName")
            if script_el is not None and script_el.text:
                wrapper = SCRIPT_WRAPPERS.get(script_el.text.strip().casefold())
                if wrapper is not None:
                    script_el.text = wrapper
                    changed = True
        if changed:
            files[path] = pkg.xml_bytes(root)
    return declared_cf, seats_bound_cf


def _build_remaining_relay_xml(declared_cf, seats_bound_cf):
    """Build Data/XML/V2_ModSettingsRelay.xml for stock seats and stock campaign battlefields."""
    root = ET.Element("Instances")
    for seat in STRATEGIC_SEATS:
        if seat.casefold() in seats_bound_cf:
            continue
        inst = ET.SubElement(root, "Instance", {"Name": seat, "Modify": ""})
        ET.SubElement(inst, "LuaVictoryConditionsScriptName").text = STRAT_RELAY_SCRIPT
    for stock_name in game_data.CAMPAIGN_BATTLEFIELDS:
        if stock_name.casefold() in declared_cf:
            continue
        inst = ET.SubElement(root, "Instance", {"Name": stock_name, "Modify": ""})
        ET.SubElement(inst, "LuaMapScriptName").text = TAC_RELAY_SCRIPT
    return pkg.xml_bytes(root)


def _merge_labels(files, tsv_bytes):
    """Append V2_ModSettings.tsv rows to Data/Text/V2.csv with zero key collisions."""
    base_rows = pkg.rows(files)
    extra_rows = pkg.rows({pkg.CSV: pkg.english_table(pkg.fallback_labels(tsv_bytes))})
    require(extra_rows[0] == base_rows[0], "ModSettings CSV header mismatch")
    combined = base_rows + extra_rows[1:]
    require(len({row[0].casefold() for row in combined}) == len(combined), "duplicate ModSettings text key")
    files[pkg.CSV] = pkg.encode_rows(combined)


def attach(rev, files):
    """Attach Mod Settings, AI Cheats, pinned AICheatsKV, and additive relays to player_front files."""
    sources = [*(f"mod/{p}" for p in MOD_LUA), *WRAPPER_LUA, KV_ADAPTER_SRC, "mod/" + XML_PATH, TEXT_SRC]
    dests = {
        *MOD_LUA,
        *WRAPPER_LUA.values(),
        KV_ADAPTER_PATH,
        XML_PATH,
        RELAY_XML_PATH,
    }
    require(set(map(str.casefold, dests)).isdisjoint(map(str.casefold, files)), "ModSettings path collision")
    blobs = pkg.snapshot(rev, sources)

    kv_bytes = blobs[KV_ADAPTER_SRC]
    require(pkg.digest(kv_bytes) == KV_ADAPTER_PIN, "AICheatsKV.lua pin mismatch")

    for path in MOD_LUA:
        files[path] = blobs["mod/" + path]
    for src, dst in WRAPPER_LUA.items():
        files[dst] = blobs[src]
    files[KV_ADAPTER_PATH] = kv_bytes
    files[XML_PATH] = ai_cheats.expand_xml(blobs["mod/" + XML_PATH])

    declared_cf, seats_bound_cf = _rewrite_existing_xmls(files)
    files[RELAY_XML_PATH] = _build_remaining_relay_xml(declared_cf, seats_bound_cf)
    _merge_labels(files, blobs[TEXT_SRC])

    links = ET.fromstring(files[pkg.CONFIG])
    (objects,) = links.findall("ModConfig/AdditionalGameObjectXMLFiles")
    ET.SubElement(objects, "Entry").text = Path(XML_PATH).name
    (instances,) = links.findall("ModConfig/AdditionalInstancesXMLFiles")
    ET.SubElement(instances, "Entry").text = Path(RELAY_XML_PATH).name
    files[pkg.CONFIG] = pkg.xml_bytes(links)


def verify_and_strip(rest):
    """Verify the 5th pinned adapter (AICheatsKV.lua) and pop it before pkg.player_only(rest)."""
    require(KV_ADAPTER_PATH in rest, "missing pinned ModSettings/AICheatsKV.lua adapter")
    require(pkg.digest(rest.pop(KV_ADAPTER_PATH)) == KV_ADAPTER_PIN, "AICheatsKV.lua pin mismatch")
    require(XML_PATH in rest, "missing expanded Data/XML/V2_AICheats.xml")
    gen_count = sum(1 for el in ET.fromstring(rest[XML_PATH]) if el.tag == "EffectGeneratorTypeClass")
    require(
        gen_count == ai_cheats.EXPECTED_GENERATORS,
        f"expected {ai_cheats.EXPECTED_GENERATORS} expanded EffectGenerators in {XML_PATH}, got {gen_count}",
    )
    require(RELAY_XML_PATH in rest, "missing additive Data/XML/V2_ModSettingsRelay.xml")
    require(
        not any("gameconstants" in k.lower() for k in rest),
        "player build must not ship GameConstants overrides",
    )
    require(
        not any("v2_dllmodsui" in k.lower() for k in rest),
        "player build must not ship unfinished DLL Mods UI",
    )
    relay_root = ET.fromstring(rest[RELAY_XML_PATH])
    names_cf = {(el.get("Name") or "").casefold() for el in relay_root if el.tag == "Instance"}
    skirmish_names_cf = {"v2_belleau", "v2_cambrai"}
    if pkg.FIELDS in rest:
        skirmish_names_cf |= {
            (el.get("Name") or "").casefold() for el in ET.fromstring(rest[pkg.FIELDS]) if el.tag == "Instance"
        }
    skirmish_names_cf.discard("")
    require(names_cf.isdisjoint(skirmish_names_cf), "skirmishes must stay isolated")
    # Every strategic seat must have V2_ModSettingsStratRelay bound (either in V2_March.xml or V2_ModSettingsRelay.xml).
    bound_seats = set()
    for xml_path in (march.CAMPAIGN, RELAY_XML_PATH):
        if xml_path not in rest:
            continue
        for el in ET.fromstring(rest[xml_path]):
            if el.tag == "Instance" and el.findtext("LuaVictoryConditionsScriptName") == STRAT_RELAY_SCRIPT:
                bound_seats.add((el.get("Name") or "").casefold())
    for seat in STRATEGIC_SEATS:
        require(seat.casefold() in bound_seats, f"missing strategic relay binding for {seat}")
