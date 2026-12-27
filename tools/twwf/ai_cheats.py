"""Expand additive V2_AICheats.xml templates and seal the isolated --TEST ai-cheats kit."""

import os
import re
import subprocess
import tempfile
from copy import deepcopy
from pathlib import Path
from xml.etree import ElementTree as ET

from . import game_data, package, pilot
from .validation import require

GUIDE = "docs/tests/ai-cheats.md"
TEMPLATE_ELEMENTS = 4
XML_PATH = "Data/XML/V2_AICheats.xml"
RELAY_XML_PATH = "Data/XML/V2_AICheatsRelay.xml"
TEXT_PATH = "Data/Text/V2_ModSettings.tsv"
WITNESS_SRC = "tools/lua/V2_TESTAiCheats.lua"
WITNESS_DEST = package.LUA + "AI/V2_TESTAiCheats.lua"
KV_ADAPTER_SRC = "tools/lua/V2_AICheatsKV.lua"
KV_ADAPTER_PATH = package.LUA + "ModSettings/AICheatsKV.lua"
# Pin the exact reviewed single-key KV adapter bytes; tamper or absence fails kit sealing.
KV_ADAPTER_PIN = "9bd7296dc4d8ab64d9eccefce76292004a2cff612e87337334eebb293c920db8"
STRAT_RELAY_INSTANCE = "CAMPAIGN_STRATEGIC_ALLIES_01"
STRAT_RELAY_SCRIPT = r"lua\MapScripts\V2_ModSettingsStratRelay.lua"
TAC_RELAY_INSTANCE = "FAR_20x25_MAP_02_000_ALLIED_1916"
TAC_RELAY_SCRIPT = r"lua\MapScripts\V2_ModSettingsTacRelay.lua"

# Exact delta-on-stock variants (chosen_mult / stock_mult - 1) matching ai_cheatsData.lua.
HEALTH_VARIANTS = (
    ("P25", "0.25"),
    ("P20", "0.20"),
    ("M17", "-0.1667"),
    ("M20", "-0.20"),
    ("M33", "-0.3333"),
)

DAMAGE_VARIANTS = (
    ("P25", "0.25", "Increase"),
    ("M17", "0.1667", "Reduce"),
    ("M33", "0.3333", "Reduce"),
)
EXPECTED_GENERATORS = 2 + len(HEALTH_VARIANTS) + len(DAMAGE_VARIANTS)

KIT_MOD_LUA = (
    package.LUA + "SetupEmptyUI.lua",
    package.LUA + "ModSettings/Registry.lua",
    package.LUA + "ModSettings/ModStore.lua",
    package.LUA + "ModSettings/Server.lua",
    package.LUA + "ModSettings/AICheatsBridge.lua",
    package.LUA + "ModSettings/MapRelay.lua",
    package.LUA + "ModSettings/Specs/Index.lua",
    package.LUA + "ModSettings/Specs/V2_AICheatsSpec.lua",
    package.LUA + "MapScripts/V2_ModSettingsStratRelay.lua",
    package.LUA + "MapScripts/V2_ModSettingsTacRelay.lua",
    package.LUA + "UI/V2_UiCommon.lua",
    package.LUA + "UI/V2_ModSettingsUI.lua",
    package.LUA + "UI/V2_DllModsUI.lua",
    package.AI_ENTRY,
    package.AI_STRATEGIC_ENTRY,
    *(f"{package.LUA}V2/{m}.lua" for m in ("Core", "Store", "Util")),
    *(f"{package.LUA}V2/Mechanics/ai_cheats{s}.lua" for s in ("", "Data")),
    *(
        f"{package.LUA}V2/Mechanics/enemy_commander{s}.lua"
        for s in ("", "Data", "_attack", "_attackData", "_strategic", "_strategicData")
    ),
    *(f"{package.LUA}V2/Mechanics/general_personas{s}.lua" for s in ("", "Data")),
    *(f"{package.LUA}V2/Mechanics/trench_siting{s}.lua" for s in ("", "Data")),
    *(
        f"{package.LUA}AI/V2_Strategies/V2_AI_{n}.lua"
        for n in ("Fortify", "Defense", "Attack", "TrenchSiting", "Strategic")
    ),
)

STRAT_HOOK = b"\nV2_BestAI_Strat_AttachWitness(require('AI.V2_TESTAiCheats').create())\n"
TAC_HOOK = b"\nV2_BestAI_AttachWitness(require('AI.V2_TESTAiCheats').create())\n"
STRAT_RELAY_ENTRY = package.LUA + "MapScripts/V2_ModSettingsStratRelay.lua"
TAC_RELAY_ENTRY = package.LUA + "MapScripts/V2_ModSettingsTacRelay.lua"
STRAT_RELAY_HOOK = b"\nrequire('AI.V2_TESTAiCheats').log_relay_alive('strategic')\n"
TAC_RELAY_HOOK = b"\nrequire('AI.V2_TESTAiCheats').log_relay_alive('tactical')\n"


def relay_xml():
    """Build additive Instance bindings for the two P234b MapScript Mod Settings relays."""
    root = ET.Element("Instances")
    strat = ET.SubElement(root, "Instance", {"Name": STRAT_RELAY_INSTANCE, "Modify": ""})
    ET.SubElement(strat, "LuaVictoryConditionsScriptName").text = STRAT_RELAY_SCRIPT
    tac = ET.SubElement(root, "Instance", {"Name": TAC_RELAY_INSTANCE, "Modify": ""})
    ET.SubElement(tac, "LuaMapScriptName").text = TAC_RELAY_SCRIPT
    return package.xml_bytes(root)


def expand_xml(source):
    """Expand the two canonical P50 templates in V2_AICheats.xml into all 10 delta generators."""
    root = ET.fromstring(source)
    require(root.tag == "ObjectTypeList", "V2_AICheats.xml root must be ObjectTypeList")
    require(
        len(root) == TEMPLATE_ELEMENTS,
        f"expected {TEMPLATE_ELEMENTS} template elements in V2_AICheats.xml, got {len(root)}",
    )
    hp_gen, hp_eff, dmg_gen, dmg_eff = list(root)
    require(hp_gen.get("Name") == "V2_AI_Cheat_Health_P50", "missing V2_AI_Cheat_Health_P50 template")
    require(hp_eff.get("Name") == "V2_AI_Cheat_Health_P50_Effect", "missing V2_AI_Cheat_Health_P50_Effect template")
    require(dmg_gen.get("Name") == "V2_AI_Cheat_Damage_P50", "missing V2_AI_Cheat_Damage_P50 template")
    require(dmg_eff.get("Name") == "V2_AI_Cheat_Damage_P50_Effect", "missing V2_AI_Cheat_Damage_P50_Effect template")

    for tag, formula in HEALTH_VARIANTS:
        gen = deepcopy(hp_gen)
        eff = deepcopy(hp_eff)
        gen.set("Name", f"V2_AI_Cheat_Health_{tag}")
        entry = gen.find("GeneratorEntryTypes/Entry")
        require(entry is not None, "missing Health GeneratorEntryTypes/Entry")
        entry.set("Name", f"Health{tag}")
        entry.find("EffectName").text = f"V2_AI_Cheat_Health_{tag}_Effect"
        eff.set("Name", f"V2_AI_Cheat_Health_{tag}_Effect")
        eff.find("ComponentTypes/Entry/ModifierEffectFormula").text = formula
        root.append(gen)
        root.append(eff)

    for tag, amount, mod_type in DAMAGE_VARIANTS:
        gen = deepcopy(dmg_gen)
        eff = deepcopy(dmg_eff)
        gen.set("Name", f"V2_AI_Cheat_Damage_{tag}")
        entry = gen.find("GeneratorEntryTypes/Entry")
        require(entry is not None, "missing Damage GeneratorEntryTypes/Entry")
        entry.set("Name", f"Damage{tag}")
        entry.find("EffectName").text = f"V2_AI_Cheat_Damage_{tag}_Effect"
        eff.set("Name", f"V2_AI_Cheat_Damage_{tag}_Effect")
        mod = eff.find("ComponentTypes/Entry/DamageModification")
        require(mod is not None, "missing DamageModification element")
        mod.set("ModificationName", f"V2_AI_Cheat_Damage_{tag}_Mod")
        mod.find("AmountFormula").text = amount
        mod.find("ModificationType").text = mod_type
        root.append(gen)
        root.append(eff)

    return package.xml_bytes(root)


def check_kit(files):
    """Verify the pinned single-key KV adapter, passive witness, and zero GameConstants override."""
    require(KV_ADAPTER_PATH in files, "missing pinned ModSettings/AICheatsKV.lua adapter")
    require(package.digest(files[KV_ADAPTER_PATH]) == KV_ADAPTER_PIN, "AICheatsKV.lua pin mismatch")
    require(WITNESS_DEST in files, "missing passive V2_TESTAiCheats.lua witness")
    require(XML_PATH in files, "missing expanded Data/XML/V2_AICheats.xml")
    require(RELAY_XML_PATH in files, "missing additive Data/XML/V2_AICheatsRelay.xml")
    require(
        not any("gameconstants" in k.lower() for k in files),
        "AI Cheats kit must not ship GameConstants overrides",
    )
    require(len({k.casefold() for k in files}) == len(files), "case-insensitive path collision")
    require(not any(k.lower().endswith((".dll", ".exe")) for k in files), "forbidden binary in kit")

    # Witness may call V2Engine.Log ONLY (never KV, tactical-return, or bridge wiring).
    witness_text = files[WITNESS_DEST].decode("utf-8", errors="replace")
    witness_low = witness_text.lower()
    require("set_kv_bridge" not in witness_low, "passive TEST witness must never wire KV")
    for forbidden in ("kv_get", "kv_set", "kv_del", "kv_clear", "is_tactical_return", "consume_tactical_return"):
        require(forbidden not in witness_low, f"passive TEST witness must never touch V2Engine.{forbidden}")
    for field in re.findall(r"v2engine\s*\.\s*([a-z0-9_]+)", witness_low):
        require(field == "log", f"passive TEST witness may only call V2Engine.Log, found V2Engine.{field}")

    rest = {k: v for k, v in files.items() if k not in {KV_ADAPTER_PATH, WITNESS_DEST, package.META, package.ART}}
    for entry, hook in (
        (package.AI_STRATEGIC_ENTRY, STRAT_HOOK),
        (package.AI_ENTRY, TAC_HOOK),
        (STRAT_RELAY_ENTRY, STRAT_RELAY_HOOK),
        (TAC_RELAY_ENTRY, TAC_RELAY_HOOK),
    ):
        require(entry in rest and rest[entry].endswith(hook), f"missing passive witness hook on {entry}")
        rest[entry] = rest[entry][: -len(hook)]
    package.player_only(rest)

    cfg_root = ET.fromstring(files[package.CONFIG])
    entries = [el.text for el in cfg_root.findall("ModConfig/AdditionalGameObjectXMLFiles/Entry")]
    require("V2_AICheats.xml" in entries, "ModConfig.xml must register V2_AICheats.xml")
    inst_entries = [el.text for el in cfg_root.findall("ModConfig/AdditionalInstancesXMLFiles/Entry")]
    require("V2_AICheatsRelay.xml" in inst_entries, "ModConfig.xml must register V2_AICheatsRelay.xml")
    relay_root = ET.fromstring(files[RELAY_XML_PATH])
    relay_nodes = {node.get("Name"): node for node in relay_root if node.tag == "Instance"}
    require(
        STRAT_RELAY_INSTANCE in relay_nodes
        and relay_nodes[STRAT_RELAY_INSTANCE].get("Modify") == ""
        and relay_nodes[STRAT_RELAY_INSTANCE].findtext("LuaVictoryConditionsScriptName") == STRAT_RELAY_SCRIPT,
        "V2_AICheatsRelay.xml must bind CAMPAIGN_STRATEGIC_ALLIES_01 to V2_ModSettingsStratRelay.lua",
    )
    require(
        TAC_RELAY_INSTANCE in relay_nodes
        and relay_nodes[TAC_RELAY_INSTANCE].get("Modify") == ""
        and relay_nodes[TAC_RELAY_INSTANCE].findtext("LuaMapScriptName") == TAC_RELAY_SCRIPT,
        "V2_AICheatsRelay.xml must bind FAR_20x25_MAP_02_000_ALLIED_1916 to V2_ModSettingsTacRelay.lua",
    )
    xml_root = ET.fromstring(files[XML_PATH])
    gen_count = sum(1 for node in xml_root if node.tag == "EffectGeneratorTypeClass")
    require(
        gen_count == EXPECTED_GENERATORS,
        f"expected {EXPECTED_GENERATORS} expanded EffectGenerators in V2_AICheats.xml, got {gen_count}",
    )
    game_data.unique_scripts([Path(k) for k in files if k.lower().endswith(".lua")])


def payload(rev):
    """Assemble the isolated --TEST ai-cheats payload from a clean git revision."""
    wanted = [
        "mod/" + package.META,
        "mod/" + TEXT_PATH,
        "mod/" + XML_PATH,
        *("mod/" + p for p in KIT_MOD_LUA),
        KV_ADAPTER_SRC,
        WITNESS_SRC,
    ]
    source = package.snapshot(rev, wanted)
    labels = package.fallback_labels(source["mod/" + TEXT_PATH])
    links = ET.Element("ModConfigs")
    cfg = ET.SubElement(links, "ModConfig")
    ET.SubElement(ET.SubElement(cfg, "AdditionalGameObjectXMLFiles"), "Entry").text = "V2_AICheats.xml"
    ET.SubElement(ET.SubElement(cfg, "AdditionalInstancesXMLFiles"), "Entry").text = "V2_AICheatsRelay.xml"
    pers = package._personalities(silent=False)
    require(
        pers.count(b"V2_TESTTactical.lua") == 1 and pers.count(b"V2_TESTStrategic.lua") == 1,
        "unexpected stock personalities template",
    )
    personalities = pers.replace(b"V2_TESTTactical.lua", b"V2_BestAI_Tactical.lua").replace(
        b"V2_TESTStrategic.lua", b"V2_BestAI_Strategic.lua"
    )
    files = {
        package.META: source["mod/" + package.META],
        package.CONFIG: package.xml_bytes(links),
        package.CSV: package.english_table(labels),
        XML_PATH: expand_xml(source["mod/" + XML_PATH]),
        RELAY_XML_PATH: relay_xml(),
        "Data/XML/AIDefaultPersonalities.xml": personalities,
        **{p: source["mod/" + p] for p in KIT_MOD_LUA},
        KV_ADAPTER_PATH: source[KV_ADAPTER_SRC],
        WITNESS_DEST: source[WITNESS_SRC],
    }
    files[package.AI_STRATEGIC_ENTRY] = files[package.AI_STRATEGIC_ENTRY].rstrip(b"\n") + STRAT_HOOK
    files[package.AI_ENTRY] = files[package.AI_ENTRY].rstrip(b"\n") + TAC_HOOK
    files[STRAT_RELAY_ENTRY] = files[STRAT_RELAY_ENTRY].rstrip(b"\n") + STRAT_RELAY_HOOK
    files[TAC_RELAY_ENTRY] = files[TAC_RELAY_ENTRY].rstrip(b"\n") + TAC_RELAY_HOOK
    package._test_identity(
        files,
        "ai-cheats",
        "P234b AI Cheat Settings check: MapScript->ServerAI relay + two-VM KV handoff + loader-log witness.",
        "AI CHEATS",
        "P234B   /   MOD SETTINGS",
    )
    check_kit(files)
    return files


def _validate(root, src):
    files = package.readback(root)
    check_kit(files)
    game_data.check_xml(root, src)
    with tempfile.TemporaryDirectory(dir=package.WORK, prefix="ai-cheats-lua-") as tmp:
        lua_stage = Path(tmp) / "lua"
        package.stage(lua_stage, {k: v for k, v in files.items() if k.endswith(".lua")})
        game_data.check_lua(lua_stage, src, package.WORK / "web/manual.txt")
    lua, paths = pilot.replay_inputs(root, src)
    subprocess.run([lua, "tools/lua/test_ai_cheats.lua", paths[0]], cwd=package.ROOT, check=True)


def build():
    """Seal V2-TEST-ai-cheats-<rev>.zip from one clean commit. No install or launch."""
    os.umask(0o077)
    require(__debug__ and Path.cwd() == package.ROOT, "must run from repository root with assertions enabled")
    rev = package.revision(GUIDE)
    src = package.WORK / "game/ModTools/src"
    files = payload(rev)
    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=package.WORK))
    return package._test_archive(rev, out, files, "ai-cheats", lambda root: _validate(root, src))
