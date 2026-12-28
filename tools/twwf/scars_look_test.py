"""Seal the isolated Copy 2 Battle Scars Look TEST archive over the pinned Bellicourt skirmish."""

import subprocess
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import bellicourt_grid_test, march, pilot, player_front, stock_fixes
from tools.twwf import package as pkg

GUIDE = "docs/tests/scars-look.md"
HELPER = "V2_TESTScarsLook.lua"
SURFACE_FX_XML = "Data/XML/V2_TESTScarsSurfaceFX.xml"
EFFECTS_XML = "Data/XML/V2_TESTScarsEffects.xml"
OBJECTS_XML = "Data/XML/V2_TESTScarsObjects.xml"
# Exact standalone skirmish tactical AI bundle (lead 28 Dec 04:43):
# TACTICAL_AI_FILES + V2/{Core,Store,Util}.lua; no strategic AI, cheats bridge, campaigns, or OTT.
SKIRMISH_AI_CORE = tuple(f"{pkg.LUA}V2/{name}.lua" for name in ("Core", "Store", "Util"))
SKIRMISH_AI_FILES = (*player_front.TACTICAL_AI_FILES, *SKIRMISH_AI_CORE)
TACTICAL_REPLAY_SUITES = (
    "test_enemy_commander_stage2",
    "test_trench_siting",
    "test_unit_traits",
)

EXPECTED_FILES = tuple(
    sorted(
        (
            *bellicourt_grid_test.BASE_FILES,
            EFFECTS_XML,
            OBJECTS_XML,
            SURFACE_FX_XML,
            player_front.TANK_ARMOR_SUPPORT,
            player_front.TACTICAL_AI_XML,
            march.SCRIPTS + HELPER,
            *SKIRMISH_AI_FILES,
        )
    )
)

# Stock barrage overrides (Q1: lasting in-battle marks) + 4 silent stock-material patches (Q2/Q3).
STOCK_LASTING_FX = (
    "SURFACEFX_Alt_Generic_Artillrey",
    "SURFACEFX_Alt_Muddy_Artillery",
    "SURFACEFX_Artillrey_Suppressed",
    "SURFACEFX_Artillrey_Suppressed_Muddy",
    "SURFACEFX_GENERIC_ARTILLERY_HIT_MD",
    "SURFACEFX_ROLLING_BARRAGE_HIT",
)

SCAR_PATCH_SPECS = (
    ("Belt", "V2_TEST_SCAR_BELT", "Shadowblob_Strategic_Map_Frontline_Craters", "0.85", "900", "100"),
    ("Mud", "V2_TEST_SCAR_MUD", "Shadowblob_Bump_Crater_Mud_00", "0.85", "520", "80"),
    ("Crater", "V2_TEST_SCAR_CRATER", "Shadowblob_Bump_Crater_01", "0.8", "420", "80"),
    ("Scorch", "V2_TEST_SCAR_SCORCH", "Shadowblob_Generic_Scortch_Mark", "0.75", "650", "80"),
)

# Lightweight Attachment props (TrackPassability=False; never Decoration) for the showcase scene.
SCENE_PROP_SPECS = (
    (
        "V2_TEST_Scar_Tree_Live",
        "p_tree_Cluster_03.alo",
        "2",
        (
            ("Summer", "p_tree_Cluster_03.alo"),
            ("Winter", "p_tree_Cluster_03_Winter.alo"),
            ("Fall", "p_tree_Cluster_03.alo"),
        ),
    ),
    ("V2_TEST_Scar_Wood_Stage2", "p_tree_Cluster_03_Destroyed_01.alo", "2", ()),
    ("V2_TEST_Scar_Wood_Stage3", "p_tree_Cluster_03_Destroyed_02.alo", "2", ()),
    ("V2_TEST_Scar_Dead_Group", "p_tree_Dead_Group_00.alo", "3", ()),
    ("V2_TEST_Scar_Dead_Trunk", "p_tree_Dead_01.alo", "2", ()),
    ("V2_TEST_Scar_Corpse_GE_00", "Death_German_Inf00.ALO", "1.0", ()),
    ("V2_TEST_Scar_Corpse_GE_01", "Death_German_Inf01.ALO", "1.0", ()),
    ("V2_TEST_Scar_Corpse_GE_02", "Death_German_Inf02.ALO", "1.0", ()),
    ("V2_TEST_Scar_Corpse_AL_00", "Death_Belgian_Inf00.ALO", "1.0", ()),
    ("V2_TEST_Scar_Corpse_AL_01", "Death_Belgian_Inf01.ALO", "1.0", ()),
    ("V2_TEST_Scar_Wreck_Tank", "p_wrecks_GE_Tank_00.alo", "1.6", ()),
    ("V2_TEST_Scar_Cases", "p_casepile_00.alo", "0.55", ()),
    ("V2_TEST_Scar_Pole", "p_Telephone_Pole_01_Broken_A.alo", "2", ()),
)


def _surface_fx_xml():
    root = ET.Element("SurfaceEffects")
    for stock_name in STOCK_LASTING_FX:
        ev = ET.SubElement(root, "SurfaceFXEventClass", Name=stock_name, Modify="")
        entry = ET.SubElement(ET.SubElement(ev, "Settings"), "Entry")
        ET.SubElement(entry, "Key").text = "DEFAULT"
        val = ET.SubElement(entry, "Value")
        ET.SubElement(ET.SubElement(val, "TerrainBlob"), "FadeoutTime").text = "0"
    for _, fx_name, mtl, intensity, size, var in SCAR_PATCH_SPECS:
        ev = ET.SubElement(root, "SurfaceFXEventClass", Name=fx_name)
        entry = ET.SubElement(ET.SubElement(ev, "Settings"), "Entry")
        ET.SubElement(entry, "Key").text = "DEFAULT"
        val = ET.SubElement(entry, "Value")
        ET.SubElement(val, "ParticleMinEnergy").text = "1"
        blob = ET.SubElement(val, "TerrainBlob")
        ET.SubElement(blob, "BlobMaterial").text = mtl
        ET.SubElement(blob, "Intensity").text = intensity
        ET.SubElement(blob, "Size").text = size
        ET.SubElement(blob, "SizeVariation").text = var
        ET.SubElement(blob, "IsRandomlyRotated").text = "true"
        ET.SubElement(blob, "FadeoutTime").text = "0"
        ET.SubElement(val, "IgnoreFOW").text = "true"
    return pkg.xml_bytes(root)


def _effects_xml():
    root = ET.Element("ObjectTypeList")
    for tag, fx_name, *_ in SCAR_PATCH_SPECS:
        eff_name = f"V2_TEST_Scar_{tag}_Effect"
        gen_name = f"V2_TEST_Scar_{tag}_Generator"
        spell_name = f"V2_TEST_Scar_Spell_{tag}"

        eff = ET.SubElement(root, "EffectTypeClass", Name=eff_name)
        ET.SubElement(eff, "Class").text = "AlwaysEffectClass"
        ET.SubElement(eff, "ShouldClientBeAware").text = "True"
        comp = ET.SubElement(
            ET.SubElement(eff, "ComponentTypes"),
            "Entry",
            network="client",
            type="SurfaceFXEffectComponentTypeClass",
        )
        ET.SubElement(comp, "SurfaceFXName").text = fx_name
        ET.SubElement(comp, "UseTeamColor").text = "false"
        ET.SubElement(comp, "RandomlyRotateTransform").text = "true"

        gen = ET.SubElement(root, "EffectGeneratorTypeClass", Name=gen_name)
        ET.SubElement(gen, "StartsActive").text = "True"
        ge = ET.SubElement(
            ET.SubElement(gen, "GeneratorEntryTypes"),
            "entry",
            Name="Entry1",
            type="EffectGeneratorEntryTypeClass",
        )
        ET.SubElement(ge, "EffectName").text = eff_name
        ET.SubElement(ge, "DurationFormula").text = "1.0"
        ET.SubElement(ge, "TargetGatheringMask").text = "SourcePosition"

        obj = ET.SubElement(root, "ObjectTypeClass", Name=spell_name, Classification="SpellObject")
        ET.SubElement(obj, "AttributeDirectoryComponent")
        ET.SubElement(ET.SubElement(obj, "PositionComponent"), "TrackPassability").text = "False"
        ET.SubElement(
            ET.SubElement(ET.SubElement(obj, "EffectSystemComponent"), "StartingGeneratorSet"), "Entry"
        ).text = gen_name
        anim = ET.SubElement(obj, "ActorAnimationComponent")
        ET.SubElement(anim, "AssetName").text = "Null_Hardpoint_00.alo"
        ET.SubElement(anim, "Scale").text = "1"
        ET.SubElement(ET.SubElement(obj, "SelfDestructComponent"), "Delay").text = "1.5"
    return pkg.xml_bytes(root)


def _objects_xml():
    root = ET.Element("ObjectTypeList")
    for name, asset, scale, env_assets in SCENE_PROP_SPECS:
        obj = ET.SubElement(root, "ObjectTypeClass", Name=name, Classification="Attachment")
        pos = ET.SubElement(obj, "PositionComponent")
        ET.SubElement(pos, "TrackPassability").text = "False"
        ET.SubElement(pos, "PlaceableByEditor").text = "False"
        anim = ET.SubElement(obj, "ActorAnimationComponent")
        ET.SubElement(anim, "AssetName").text = asset
        ET.SubElement(anim, "Scale").text = scale
        if env_assets:
            envs = ET.SubElement(anim, "EnvironmentAssetNames")
            for season, seasonal_asset in env_assets:
                entry = ET.SubElement(envs, "Entry")
                ET.SubElement(entry, "Key").text = season
                ET.SubElement(entry, "Value").text = seasonal_asset
        ET.SubElement(anim, "IsOpaqueNonOccluding", network="client").text = "True"
    return pkg.xml_bytes(root)


def payload(rev, bellicourt):
    """Wrap Bellicourt with scars look XMLs/Lua, stock_fixes armor XML, and standalone tactical AI."""
    files = dict(bellicourt)
    helper_path = march.SCRIPTS + HELPER
    added = (
        helper_path,
        SURFACE_FX_XML,
        EFFECTS_XML,
        OBJECTS_XML,
        player_front.TANK_ARMOR_SUPPORT,
        player_front.TACTICAL_AI_XML,
        *SKIRMISH_AI_FILES,
    )
    pkg.require(set(map(str.casefold, added)).isdisjoint(map(str.casefold, files)))
    blobs = pkg.snapshot(rev, ["tools/lua/" + HELPER, *("mod/" + name for name in SKIRMISH_AI_FILES)])
    files[helper_path] = blobs["tools/lua/" + HELPER]
    for name in SKIRMISH_AI_FILES:
        files[name] = blobs["mod/" + name]
    files[SURFACE_FX_XML] = _surface_fx_xml()
    files[EFFECTS_XML] = _effects_xml()
    files[OBJECTS_XML] = _objects_xml()
    files[player_front.TANK_ARMOR_SUPPORT] = stock_fixes.tank_armor_support_xml()

    # Bind Balanced to V2_BestAI_Tactical.lua while keeping stock BalancedStrategic untouched.
    pers = pkg._personalities(silent=True)
    pkg.require(pers.count(b"V2_TESTSilent.lua") == 1 and b"TGWStrategicAI.lua" in pers)
    files[player_front.TACTICAL_AI_XML] = pers.replace(b"V2_TESTSilent.lua", b"V2_BestAI_Tactical.lua")

    config = ET.fromstring(files[pkg.CONFIG])
    mod_cfg = config.find("ModConfig")
    pkg.require(mod_cfg is not None)
    bellicourt_grid_test.add_modconfig_entry(mod_cfg, "AdditionalSurfaceFXXMLFiles", Path(SURFACE_FX_XML).name)
    for xml_path in (EFFECTS_XML, OBJECTS_XML, player_front.TANK_ARMOR_SUPPORT):
        bellicourt_grid_test.add_modconfig_entry(mod_cfg, "AdditionalGameObjectXMLFiles", Path(xml_path).name)
    files[pkg.CONFIG] = pkg.xml_bytes(config)
    bellicourt_grid_test.retarget_bellicourt_script(files, HELPER)

    pkg._test_identity(
        files,
        "scars-look",
        "Bellicourt late-war look: scars scene, tank tracks/weather fix, tactical AI traits, and FPS tiers.",
        "SCARS LOOK",
        "BELLICOURT / P240A LOOK",
    )
    pkg.require(tuple(sorted(files)) == EXPECTED_FILES)
    return files


def rehearse_tactical_ai(root, stock, lua=None, paths=None):
    """Boot and exercise V2_BestAI_Tactical + V2 Core/Store/Util directly from the extracted archive."""
    if lua is None or paths is None:
        lua, paths = pilot.replay_inputs(root, stock)
    args = [*paths, ""] if stock is None else list(paths)
    for suite in TACTICAL_REPLAY_SUITES:
        subprocess.run([lua, f"tools/lua/{suite}.lua", *args, "front"], cwd=pkg.ROOT, check=True)


def build():
    """Seal V2-TEST-scars-look-<rev>.zip from one clean commit. No install or launch."""
    return bellicourt_grid_test.build_bellicourt_kit(
        (GUIDE, "scars-look"),
        payload,
        EXPECTED_FILES,
        (HELPER, "tools/lua/test_scars_look_kit.lua"),
        rehearse_tactical_ai,
    )
