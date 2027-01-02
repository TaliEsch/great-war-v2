"""Read-only reference checks with luacheck. Never execute game code."""

import argparse
import csv
import graphlib
import os
import re
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path

from . import crew_rules, package
from .validation import require

# Namespaces, not one bag of strings. The CI boundary lists only dependencies
# already named by the project; private runs derive their evidence independently.
OBJECT = "ObjectTypeClass"
STATE = "ObjectStateTypeClass"
GENERATOR = "EffectGeneratorTypeClass"
EFFECT = "EffectTypeClass"
ROOTS = {
    "Instances": {"Instance"},
    "ObjectTypeList": {OBJECT, GENERATOR, EFFECT},
    "Effects": {OBJECT, GENERATOR, EFFECT},
    "ObjectStates": {STATE},
    "EffectClasses": {"EffectClassClass"},
    "ModConfigs": {"ModConfig"},
    "GreatWarMods": {"ModInfo"},
    "GameConstants": {"GameConstantsClass"},
    "AI_Personalities": {"AIPersonalityTypeClass"},
    "MusicEvents": {"MusicEvent"},
    "SurfaceEffects": {"SurfaceFXEventClass"},
    "Shadow_Blob_Materials": {"ShadowBlobMtl"},
    "WeatherScenarios": {"WeatherScenarioClass"},
}
DIFFICULTY_GROUPS = {"ProgressiveCampaignDifficultyInfo", "SkirmishDifficultyInfo", "HistoricDifficultyInfo"}
DIFFICULTY_KEYS = {"VeryEasy", "Easy", "Normal", "Hard", "VeryHard"}
SURFACE_FX_KEYS = {"DEFAULT"}
ENVIRONMENT_KEYS = {"Summer", "Winter", "Fall"}
SCALARS = {
    "Key": "StandardAttribute",
    "Attribute": "StandardAttribute",
    "attribute": "SettableAttribute",
    "Faction": "Faction",
    "MPSkirmishAttackerFaction": "Faction",
    "MPSkirmishDefenderFaction": "Faction",
    "ObjectType": OBJECT,
    "ObjectTypeName": OBJECT,
    "CompanyReferenceType": OBJECT,
    "AbilityType": OBJECT,
    "StartingStrategicRegion": OBJECT,
    "UpgradesTo": OBJECT,
    "ObjectState": STATE,
    "state": STATE,
    "EffectName": EFFECT,
    "EffectGeneratorName": GENERATOR,
    "EffectType": GENERATOR,
    "Class": "EffectClassClass",
    "SurfaceFXName": "SurfaceFXEventClass",
    "BlobMaterial": "ShadowBlobMtl",
    "text_id": "text",
    **{f"Choice0{i}{field}TextID": "text" for i in (1, 2) for field in ("Title", "Description", "Button", "Result")},
    "Objective01TextID": "text",
    "ResultCompleteTextID": "text",
    "ResultExpiredTextID": "text",
    "ResultFailedTextID": "text",
    "ObjectNameTextID": "text",
    "ObjectDescriptionTextID": "text",
    "EncyclopediaDescriptionTextID": "text",
    "LocationNameTextID": "text",
    "LocationDescriptionTextID": "text",
    "BattleLoadStrategicTitleTextID": "text",
    "BattleLoadStrategicDescriptionTextID": "text",
    "BattleLoadStrategicDateTextID": "text",
    "TextID": "text",
    "LuaMapScriptName": "script",
    "LuaVictoryConditionsScriptName": "script",
    "LuaFilename": "script",
    "StrategicRegionsFileName": "regions",
}
LISTS = {
    "ObjectTypes": OBJECT,
    "UpgradesIntoList": OBJECT,
    "BuildableStrategicStructureObjects": OBJECT,
    "BlocksStructureTypes": OBJECT,
    "Types": OBJECT,
    "AffectsFactions": "Faction",
    "AffectsFactionTypes": "Faction",
    "PlayerTacticalModifierStates": STATE,
    "DefaultProperties": STATE,
    "IncludedStates": STATE,
    "ExcludedStates": STATE,
    "StartingGeneratorSet": GENERATOR,
    "AuraGenerators": GENERATOR,
    "StrategicMapList": "Instance",
    "RandomLoadingTextIDs": "text",
    "AdditionalInstancesXMLFiles": "file:Instances",
    "AdditionalGameObjectXMLFiles": "file:ObjectTypeList",
    "AdditionalGameConstantsXMLFiles": "file:GameConstants",
    "AdditionalObjectStateXMLFiles": "file:ObjectStates",
    "AdditionalMusicEventXMLFiles": "file:MusicEvents",
    "AdditionalSurfaceFXXMLFiles": "file:SurfaceEffects",
}
# Unknown vocabulary is not implicitly a scalar. Extend alongside new features.
STRUCTURE = {
    "Name",
    "Description",
    "Author",
    "VersionHigh",
    "VersionLow",
    "ModTypeText",
    "IsDeveloper",
    "AvailableInSkirmish",
    "Personality",
    "IsMultiplayerMap",
    "MapFileName",
    "ServerObjectFileName",
    "ArtServerObjectFileName",
    "PassabilityFilePrefix",
    "MPSkirmishTechLevel",
    "PreviewLoadingTextureName",
    "LoadingTextureNames",
    "MapFlagPosition",
    "X",
    "Y",
    "CorpsComponent",
    "EncyclopediaComponent",
    "DefaultIcons",
    "SmallIconName",
    "LargeIconName",
    "StrategicEventComponent",
    "GUIEventStartPaneType",
    "GUIEventCompletePaneType",
    "GUIImageName",
    "CompletionType",
    "CanBeFailed",
    "DisplayFromUnreadQueue",
    "TrackWithCompletedEvents",
    "DurationTurns",
    "TacticalModeScriptSettings",
    "OnHardChoicePaneChoice01",
    "OnHardChoicePaneChoice02",
    "OnHardChoiceCompletionPaneChoice01Continue",
    "OnHardChoiceCompletionPaneChoice02Continue",
    "FactionChoiceRewards01",
    "FactionChoiceRewards02",
    "Objectives",
    "ObjectiveType",
    "ObjectAmount",
    "FactionRewards",
    "Rewards",
    "RewardType",
    "CurrencyType",
    "Amount",
    "Faction01StrategicEventInfo",
    "StrategicStructureComponent",
    "StructureComponent",
    "StructureConstructionComponent",
    "InitialPrice",
    "AttributeDirectoryComponent",
    "DynamicBaseValues",
    "Value",
    "OverrideValue",
    "TurnsToBuild",
    "Level",
    "RegionSupplyCapModifier",
    "RegionEffectGenerators",
    "EnemyEspionageTheftSupplyReduction",
    "FactionComponent",
    "TechTreeNodeComponent",
    "SetPlayerAttributes",
    "modifier_value",
    "FactionBuildableTypesUnlocked",
    "FactionCorpsTypesSpawned",
    "StrategicRegionEffectComponent",
    "Limiters",
    "IsPermanentEffect",
    "IsEventEffect",
    "EffectSystemComponent",
    "ActivationTrackingUndoDirective",
    "TargetReevaluationFrequency",
    "ReevaluationAlwaysChecksActivationConditions",
    "StartsActive",
    "GeneratorEntryTypes",
    "TargetGatheringMask",
    "TargetFilter",
    "DurationFormula",
    "ModifierCategory",
    "ModifierEffectFormula",
    "DamageModification",
    "AmountFormula",
    "AmountIsMultiplier",
    "AffectedDamageTypes",
    "ModificationType",
    "ActivationType",
    "PrecedenceLevel",
    "ObjectStateChecks",
    "CheckStateType",
    "ShouldClientBeAware",
    "ComponentTypes",
    "IsAdditive",
    "ModifierValue",
    "ModCampaigns",
    "BattleAgeBattleCountMultiplier",
    "IsRefCounted",
    "StrategicRegionEffectStatesToTextIDs",
    "StrategicPurchaseSupplyCostResources",
    "StrategicPurchaseCarePackageCostResources",
    "StrategicPurchaseCarePackageBonusCorpsMovements",
    "TacticalSkirmishMPStartingPlayerStates",
    "ProgressiveCampaignDifficultyInfo",
    "SkirmishDifficultyInfo",
    "HistoricDifficultyInfo",
    "Key",
    "HumanVsAIDamageMultiplier",
    "HumanVsAIAutoResolveDamageMultiplier",
    "HumanStrategicResourceMultiplier",
    "HumanStrategicSupplyCorpsMultiplier",
    "HumanStrategicSupplyBaseMultiplier",
    "HumanStrategicSupplyConvertMultiplier",
    "HumanStrategicSupplyDepotMultiplier",
    "HumanMaxHealthMultiplier",
    "AIVsHumanDamageMultiplier",
    "AIStrategicResourceMultiplier",
    "AIStrategicSupplyCorpsMultiplier",
    "AIStrategicSupplyBaseMultiplier",
    "AIStrategicSupplyConvertMultiplier",
    "AIStrategicSupplyDepotMultiplier",
    "AIMaxHealthMultiplier",
    "AITacticalSkirmishSupplyMultiplier",
    "HumanTacticalSkirmishSupplyMultiplier",
    "HumanTacticalHistoricalSupplyMultiplier",
    "NumObjectivesCanAchieve",
    "WeaponAbilityComponent",
    "VolleySpreadRandomOffset",
    "VolleySpreadRandomDice",
    "ObjectStateComponent",
    "PositionComponent",
    "Extent",
    "Z",
    "PlaceableByEditor",
    "TrackPassability",
    "TrackInBrush",
    "ActorAnimationComponent",
    "EnvironmentAssetNames",
    "SelfDestructComponent",
    "Delay",
    "SurfaceFXComponent",
    "Settings",
    "ParticlesList",
    "ParticleMinEnergy",
    "TerrainBlob",
    "Intensity",
    "Size",
    "SizeVariation",
    "IsRandomlyRotated",
    "FadeoutTime",
    "IgnoreFOW",
    "UseTeamColor",
    "RandomlyRotateTransform",
    "AssetName",
    "Scale",
    "IsOpaqueNonOccluding",
    "RendersWhenOccluded",
    "AllowAllyStatusColor",
    "AnimTemplateName",
    "UpdateFOWVisibilityDuringPreBattle",
    "SelectComponent",
    "SelectedAbilityFiringArcs",
    "FireArcDegrees",
    "RotateDegrees",
    "Offset",
    "Color",
    "RadarColor",
    "R",
    "G",
    "B",
    "A",
    "Texture",
    "DrawInnerOutline",
    "AlphaBlendedLines",
    "IsSelectable",
    "ObjectTooltipProviderComponent",
    "FogOfWarComponent",
    "StartsPreviouslyRevealed",
    "ShowLastSeenState",
    "AllowFoggedModelCollision",
    "RadarMapComponent",
    "ShowMode",
    "ShowTooltip",
    "ShowTooltipWhenFogged",
    "IconName",
    "IconSize",
    "AffectsPassability",
    "AffectsDirectFireTargeting",
    "AffectsDirectFireTargetingForAllTeams",
    "CanBeSoldFlags",
    "CanBeRepaired",
    "IsPowerSource",
    "RequiresPower",
    "PlaceableOnRollouts",
    "RolloutData",
    "RolloutRegionOriginOffset",
    "RolloutCircleRadius",
    "UseRolloutType",
    "ChecksTerrain",
    "RolloutAppliesOnlyAfterPlacement",
    "StartingHealthPercentage",
    "BattleLoadStrategicImageName",
    "LoadingScreenHintTextIDs",
    "ImageName",
    "InspirationalQuoteImages",
    "PlayList",
    "list_entry",
    "GapDelayMinSeconds",
    "GapDelayMaxSeconds",
    "RandomizePlayList",
    "AudioComponent",
    "SFXMap",
    "key",
    "value",
    "Entry",
    "entry",
}
# Build 17044257: only these three campaign families have painted ground.
# Include the undated defaults, the dated leaves and both directions of each alias.
PAINTED = (
    *(
        f"FAR_20x25_MAP_0{number}_000_{army}{year}"
        for number in (4, 5, 6)
        for army in ("ALLIED", "GERMAN")
        for year in ("", "_1916", "_1918")
    ),
    *(f"FAR_MAP_{letter}_{order}_SIDE_{side}" for letter in "KLM" for order in ("NORMAL", "REVERSED") for side in "AB"),
)
# Build 17044257: all 195 instantiable stock campaign battlefields (FAR_20x22_MAP_03.lua),
# excluding multiplayer (*_MP) and POC test maps. Verified against Instances.xml when stock is present.
_CAMPAIGN_FAMILIES = (
    ("FAR_20x22_MAP_03", ("1916", "1918")),
    ("FAR_20x22_MAP_04", ("1915", "1917")),
    ("FAR_20x22_MAP_05", ("1916", "1918")),
    ("FAR_20x22_MAP_06", ("1916", "1918")),
    ("FAR_20x25_MAP_01", ("1916", "1918")),
    ("FAR_20x25_MAP_02", ("1916", "1918")),
    ("FAR_20x25_MAP_02_V1", ("1916", "1918")),
    ("FAR_20x25_MAP_03", ("1916", "1918")),
    ("FAR_20x25_MAP_03_V1", ("1916", "1918")),
    ("FAR_20x25_MAP_04", ("1916", "1918")),
    ("FAR_20x25_MAP_05", ("1916", "1918")),
    ("FAR_20x25_MAP_06", ("1916", "1918")),
    ("FAR_22x25_MAP_01", ("1916", "1918")),
    ("FAR_25x22_MAP_01", ("1916", "1918")),
    ("FAR_30x22_MAP_01", ("1916", "1918")),
)
CAMPAIGN_BATTLEFIELDS = (
    *(
        name
        for fam, yrs in _CAMPAIGN_FAMILIES
        for name in (
            fam,
            *(f"{fam}_{y}" for y in yrs),
            *(f"{fam}_000_{army}" for army in ("ALLIED", "GERMAN")),
            *(f"{fam}_000_{army}_{y}" for army in ("ALLIED", "GERMAN") for y in yrs),
        )
    ),
    *(f"FAR_20x22_MAP_{n}" for n in ("07", "08", "09", "10")),
    *(
        f"FAR_MAP_{letter}_{order}_SIDE_{side}"
        for letter in (*"ABCDEFGHIJKLM", "I_V1")
        for order in ("NORMAL", "REVERSED")
        for side in "AB"
    ),
)
GROUND_AURAS = {
    **{
        f"Capturable_Region_{army}_{flag}": f"Capture_Point_{army}_01_Aura_Effect_Generator"
        for army in ("Allied", "German")
        for flag in ("Home", "01", "02", "03")
    },
    "Region_Cover_00": "Add_Cover_Bonus_Terrain_Region_Aura_Effect_Generator",
    "Region_Water_00": "Muddy_Terrain_Region_Aura_Effect_Generator",
}
EXTERNAL = {
    GENERATOR: " ".join(
        sorted(
            {
                *GROUND_AURAS.values(),
                "Armor_Support_Bonus_Aura_Radius_From_Tech_Effect_Generator",
                "Universal_Weather_Sight_Reduction_Effect_Generator",
                "American_Tank_Morale_Bonus_Effect_Generator",
                "Ammo_Dump_Ability_Cost_Reduction_Aura_Effect_Generator",
                "British_Tank_Morale_Bonus_Effect_Generator",
                "French_Tank_Morale_Bonus_Effect_Generator",
                "German_Tank_Morale_Bonus_Effect_Generator",
                "TranspExplosives_3_Grenade_Range_Bonus_Effect_Generator",
            }
        )
    ),
    OBJECT: "Faction1 Faction2 Faction1_Strategic Faction2_Strategic Discipline_Default AI_Avatar Firing_Trench_Basic "
    "TECH_NODE_Recruitment_Drive_1 CORPS_British_Base CORPS_French_Base CORPS_German_Base "
    "Strategic_Region_35 Strategic_Region_61 "
    "CORPS_Allied_Siege_Artillery_Base CORPS_CP_Siege_Artillery_Base "
    "EVENT_OBJ_F1_200 EVENT_OBJ_F2_201 COMPANY_Infantry_French COMPANY_Infantry_German "
    "Firing_Trench_Basic_03 Strategic_Region_Effect_Rainy_Season STRATEGIC_STRUCTURE_Air_Field_01 "
    "TECH_NODE_Care_Packages_1 TECH_NODE_Care_Packages_2 TECH_NODE_Intelligence_Warfare_1 "
    "TECH_NODE_Intelligence_Warfare_2 TECH_NODE_Regional_Espionage_1 "
    "TECH_NODE_Controlled_Sobriety_1 STRATEGIC_STRUCTURE_Canteen_01 STRATEGIC_STRUCTURE_Canteen_02 "
    "STRATEGIC_STRUCTURE_Supply_Depot_02 STRATEGIC_STRUCTURE_Supply_Depot_03 "
    "STRATEGIC_STRUCTURE_Supply_Depot_04 STRATEGIC_STRUCTURE_Supply_Depot_05 "
    "STRATEGIC_STRUCTURE_Canteen_03 STRATEGIC_STRUCTURE_Supply_Depot_01 TECH_NODE_Storage_And_Preservation_1 "
    "Bomber_Anti_Structure_Attack_Ability German_Bomber_Anti_Structure_Attack_Ability "
    "COMPANY_Infantry_American_Raider COMPANY_Infantry_British_Flamethrower COMPANY_Infantry_British_Raider "
    "COMPANY_Infantry_Canadian_Raider COMPANY_Infantry_French_Flamethrower COMPANY_Infantry_French_Raider "
    "COMPANY_Infantry_German_Grenadier COMPANY_Infantry_German_Stormtrooper COMPANY_Infantry_Indian "
    "COMPANY_Infantry_Indian_Raider COMPANY_Tank_British_Whippet "
    "Unit_VEH_Tank_American_FT_00 Unit_VEH_Tank_American_FT_01 Unit_VEH_Tank_British_MkI_00 "
    "Unit_VEH_Tank_British_MkI_01 Unit_VEH_Tank_French_FT_00 Unit_VEH_Tank_French_FT_01 "
    "Unit_VEH_Tank_French_Heavy_00 Unit_VEH_Tank_German_Captured_MkIV_01 "
    "Unit_VEH_Tank_German_FlakpanzerA7V_00 Tank_British_MkIV_Cannon_Attack_Ability "
    "Tank_British_MkI_Cannon_Attack_Ability Tank_FrenchFT_Attack_Ability "
    "Tank_French_Heavy_Tank_Cannon_Attack_Ability "
    "Structure_AmmoDump_British_Brush_Proxy "
    "Structure_AmmoDump_German Structure_AmmoDump_German_Brush_Proxy Trench_Spur_AmmoDump_German "
    "Trench_Spur_AmmoDump_German_01 Trench_Spur_AmmoDump_German_02 Trench_Spur_AmmoDump_German_03 "
    "Trench_Spur_AmmoDump_German_04 Trench_Spur_AmmoDump_German_05 "
    "Turret_AntiAir_British_Brush_Proxy Turret_AntiAir_American_Brush_Proxy Turret_AntiAir_French_Brush_Proxy "
    "Turret_AntiAir_German_Brush_Proxy "
    "AA_Turret_Attack_Ability German_AA_Nest_Attack_Ability "
    "Turret_Mortar_Concrete_Allies Turret_Mortar_Concrete_American Turret_Mortar_Concrete_Australian "
    "Turret_Mortar_Concrete_Belgian Turret_Mortar_Concrete_Canadian Turret_Mortar_Concrete_French "
    "Turret_Mortar_Concrete_Indian Turret_Mortar_Concrete_German Turret_Mortar_Concrete_German_Brush_Proxy "
    "Mortar_Concrete_Attack_Ability Mortar_Min_Range_Dummy_Attack_Ability "
    "COMPANY_Aircraft_German COMPANY_Infantry_German_Elite COMPANY_Infantry_Jaeger_Elite "
    "COMPANY_Infantry_Legion_Elite "
    "Unit_ARTY_Heavy_British_Variant_00 Unit_ARTY_Light_British_Variant_00 "
    "COMPANY_ARTY_British_Heavy COMPANY_ARTY_British_Light "
    "Corpse_INF_Jaeger_Elite_00 Corpse_INF_Jaeger_Elite_01 Corpse_INF_Jaeger_Elite_02 "
    "Base_Structure_Object EVENT_CAMPAIGN_INTRO_F1_1916 EVENT_CAMPAIGN_INTRO_F2_1916",
    "MusicEvent": "Music_Main_Menu Music_Strategic_Map_Theme Music_Tactical_Pre_Battle_Theme "
    "Music_Faction_01_Pre_Battle Music_Faction_02_Pre_Battle Music_Faction_01_Battle Music_Faction_02_Battle",
    "SurfaceFXEventClass": "SURFACEFX_Alt_Generic_Artillrey SURFACEFX_Alt_Muddy_Artillery "
    "SURFACEFX_Artillrey_Suppressed SURFACEFX_Artillrey_Suppressed_Muddy "
    "SURFACEFX_GENERIC_ARTILLERY_HIT_MD SURFACEFX_ROLLING_BARRAGE_HIT "
    "SurfaceFX_Tank_Track_Generic SurfaceFX_Tank_Track_Generic_SM",
    "ShadowBlobMtl": "Shadowblob_Strategic_Map_Frontline_Craters Shadowblob_Bump_Crater_01 "
    "Shadowblob_Bump_Crater_Mud_00 Shadowblob_Generic_Scortch_Mark Shadowblob_Bump_Test",
    STATE: "Insignificant Structure DamageInvulnerable NotTargetable AirPatrolCompany Veteran",
    "StandardAttribute": "TacticalPrice StrategicPrice MaxHealth AreaOfEffectValue1",
    "SettableAttribute": "MaxStartNewEspionageMissionsPerTurn",
    "Faction": "Faction1 Faction2 Faction1_Strategic Faction2_Strategic",
    "Instance": "Base_SimpleRTS_Skirmish_Instance Base_SimpleRTS_Campaign_Region_Instance "
    "CAMPAIGN_STRATEGIC_ALLIES_00 CAMPAIGN_STRATEGIC_ALLIES_01 "
    "CAMPAIGN_STRATEGIC_CENTRAL_POWERS_00 CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01 " + " ".join(CAMPAIGN_BATTLEFIELDS),
    "Classification": "StrategicRegionEffect Faction StrategicStructure Corps StrategicEvent Building "
    "Company SpellObject Attachment",
    "EffectClassClass": "AlwaysEffectClass",
    "GeneratorEntryTypes": "EffectGeneratorEntryTypeClass",
    "ComponentTypes": "ModifyPlayerObjectPriceEffectComponentTypeClass "
    "AttributeModifierEffectComponentTypeClass AddDamageModificationEffectComponentTypeClass "
    "SurfaceFXEffectComponentTypeClass",
    "script": "AI/TGWStrategicAI.lua",
    "text": " ".join(f"TEXT_LOADING_SCREEN_HINT_{i:02d}" for i in range(16)),
}
PROJECT_NETWORK_ATTRS = {
    ("Instance", "Instance", "LocationDescriptionTextID"): "client",
    ("Instance", "Instance", "MapFlagPosition"): "client",
    ("Instance", "Instance", "BattleLoadStrategicTitleTextID"): "client",
    ("Instance", "Instance", "BattleLoadStrategicDescriptionTextID"): "client",
    ("Instance", "Instance", "RegionEffectGenerators"): "server",
    ("GameConstantsClass", "GameConstantsClass", "StrategicRegionEffectStatesToTextIDs"): "client",
    ("GameConstantsClass", "GameConstantsClass", "LoadingScreenHintTextIDs"): "client",
    ("ObjectTypeClass", "CompanyComponent", "TrenchMoraleDamagePerSecond"): "server",
    ("ObjectTypeClass", "SelectComponent", "SelectedAbilityFiringArcs"): "client",
}
SKIRMISH_INSTANCE_TAGS = ("MPSkirmishAttackerFaction", "MPSkirmishDefenderFaction", "MPSkirmishTechLevel")
PROJECT_SKIRMISH_BASES = frozenset({"base_simplerts_skirmish_instance", "base_simplerts_instance"})
PROJECT_CONCRETE_INSTANCES = frozenset(
    name.casefold()
    for name in EXTERNAL["Instance"].split()
    if name.casefold().startswith(("far_", "v2_")) or name in PAINTED
)


@dataclass(frozen=True)
class _StockParity:
    strict_network: dict[tuple[str, str, str], str]
    never_network: frozenset[tuple[str, str, str]]
    skirmish_bases: frozenset[str]
    concrete_instances: frozenset[str]


@dataclass
class _StockIndex:
    names: set[tuple[str, str]]
    net_seen: dict[tuple[str, str, str], set[str | None]]
    skirmish_bases: set[str]
    concrete_instances: set[str]
    instance_variants: dict[str, str]


def files(root, suffix, *, required=True):
    """Find inputs regardless of extension case, with deterministic diagnostics."""
    paths = sorted(p for p in root.rglob("*") if p.suffix.lower() == suffix and p.is_file())
    require(paths or not required, f"{root}: missing {suffix} inputs")
    return paths


def parse(path):
    """Read an XML root, retaining the filename on syntax errors."""
    try:
        return ET.parse(path).getroot()
    except ET.ParseError as exc:
        raise ValueError(f"{path}: {exc}") from exc


def symbol(kind, name):
    """Normalize a case-insensitive ID within its own namespace."""
    return kind, name.casefold()


def add_definition(names, node, name):
    """Register a definition and any narrower faction identity."""
    names.add(symbol(node.tag, name))
    if node.tag == OBJECT and node.get("Classification") == "Faction":
        names.add(symbol("Faction", name))


def _stock_scripts(stock):
    stock_lua = stock / "lua/lua"
    if not stock_lua.is_dir():
        return set()
    return {symbol("script", p.relative_to(stock_lua).as_posix()) for p in files(stock_lua, ".lua", required=False)}


def _stock_extra_symbols(root):
    """Collect non-root stock IDs (classifications and active loading hint text IDs)."""
    if root.tag == "ObjectClassifications":
        return {symbol("Classification", n.text.strip()) for n in root.iter("Key") if n.text}
    if root.tag == "GameConstants":
        return {
            symbol("text", n.text.strip()) for n in root.findall(".//LoadingScreenHintTextIDs/Entry/TextID") if n.text
        }
    return set()


def _iter_descendants(parent):
    for child in parent:
        yield parent.tag, child
        yield from _iter_descendants(child)


def _record_stock_parity(node, index):
    if node.tag == "Instance" and node.get("Name"):
        folded = node.get("Name").casefold()
        variant = node.get("Variant")
        if variant:
            index.instance_variants[folded] = variant.casefold()
        is_concrete = node.find("MapFileName") is not None or node.find("AlternatesByDate") is not None
        if is_concrete:
            index.concrete_instances.add(folded)
        elif (node.findtext("IsSkirmishMap") or "").strip().casefold() == "true":
            index.skirmish_bases.add(folded)
    for parent_tag, child in _iter_descendants(node):
        index.net_seen.setdefault((node.tag, parent_tag, child.tag), set()).add(child.get("network"))


def _propagate_concrete_instances(concrete, variants):
    resolved = set(concrete)
    for name in variants:
        seen = set()
        cur = name
        while cur and cur not in seen:
            if cur in resolved:
                resolved.add(name)
                break
            seen.add(cur)
            cur = variants.get(cur)
    return frozenset(resolved)


def _stock_data(stock):
    """Index stock symbols and XML attribute/Variant parity in a single XML walk."""
    if stock is None:
        names = {symbol(k, n) for k, v in EXTERNAL.items() for n in v.split()}
        parity = _StockParity(
            strict_network=dict(PROJECT_NETWORK_ATTRS),
            never_network=frozenset(),
            skirmish_bases=PROJECT_SKIRMISH_BASES,
            concrete_instances=PROJECT_CONCRETE_INSTANCES,
        )
        return names, parity
    index = _StockIndex(names=set(), net_seen={}, skirmish_bases=set(), concrete_instances=set(), instance_variants={})
    for path in files(stock / "xml", ".xml"):
        # Vendor Enum includes numeric element names, not XML or object records.
        if "Enum" in path.relative_to(stock / "xml").parts:
            continue
        _index_stock_root(parse(path), path, index)
    index.names.update(_stock_scripts(stock))
    require(index.names, f"{stock}/xml: no stock IDs")
    strict_network = {k: next(iter(v)) for k, v in index.net_seen.items() if len(v) == 1 and None not in v}
    never_network = frozenset(k for k, v in index.net_seen.items() if v == {None})
    parity = _StockParity(
        strict_network=strict_network,
        never_network=never_network,
        skirmish_bases=frozenset(index.skirmish_bases) or PROJECT_SKIRMISH_BASES,
        concrete_instances=_propagate_concrete_instances(index.concrete_instances, index.instance_variants),
    )
    return index.names, parity


def _index_stock_root(root, path, index):
    if root.tag == "Attributes":
        for node in root.findall("AttributeDefinitionClass[@Name]"):
            if node.get("Type") == "Standard":
                index.names.add(symbol("StandardAttribute", node.get("Name")))
            if node.findtext("Settable", "").strip().casefold() == "true":
                index.names.add(symbol("SettableAttribute", node.get("Name")))
    index.names.update(_stock_extra_symbols(root))
    for node in root:
        if node.tag in ROOTS.get(root.tag, ()):
            name = node.get("Name")
            if name:
                require(symbol(node.tag, name) not in index.names, f"{path}: ambiguous stock {node.tag} {name}")
                add_definition(index.names, node, name)
            _record_stock_parity(node, index)
    for kind in ("ComponentTypes", "GeneratorEntryTypes"):
        index.names.update(symbol(kind, n.get("type")) for group in root.iter(kind) for n in group if n.get("type"))


def check_ground(node, path):
    """Require one complete server replacement, not a partial or doubled capture list."""
    require(node.attrib == {"network": "server", "overwrite": ""}, f"{path}: server region replacement required")
    expected = GROUND_AURAS.copy()
    for row in node:
        require(
            row.tag == "Entry" and [item.tag for item in row] == ["Name", "AuraGenerators"],
            f"{path}: invalid region entry",
        )
        name, auras = row
        require(not len(name) and name.text in expected, f"{path}: invalid or repeated region {name.text}")
        require(
            len(auras) == 1 and auras[0].tag == "Entry" and auras[0].text == expected.pop(name.text),
            f"{path}: wrong aura for {name.text}",
        )
    require(not expected, f"{path}: missing ground regions {list(expected)}")


def attributes(node, path, parent):
    """Yield typed attribute references and reject unknown attributes."""
    allowed = {"append", "network"}
    if node.tag in {"AIPersonalityTypeClass", "WeatherScenarioClass"} and parent is None:
        allowed = {"name"}
    if node.tag in {
        "FactionBuildableTypesUnlocked",
        "FactionCorpsTypesSpawned",
        "StrategicPurchaseCarePackageCostResources",
        "StrategicPurchaseCarePackageBonusCorpsMovements",
        "TacticalSkirmishMPStartingPlayerStates",
        "Objectives",
        "FactionRewards",
        "UpgradesIntoList",
        "PlayList",
        "LoadingScreenHintTextIDs",
        "InspirationalQuoteImages",
        "SelectedAbilityFiringArcs",
    }:
        allowed.add("overwrite")
    if parent is None and node.tag not in {"AIPersonalityTypeClass", "WeatherScenarioClass"}:
        allowed.update(("Name", "Variant", "Modify"))
    if node.tag == "Instance" and "CanInstantiate" in node.attrib:
        require(
            parent is None and node.get("CanInstantiate") == "false" and "Variant" in node.attrib,
            f"{path}: expected abstract instance variant",
        )
        allowed.add("CanInstantiate")
    if node.tag == "RegionEffectGenerators":
        require(parent == "Instance", f"{path}: invalid region list parent")
        check_ground(node, path)
        allowed.add("overwrite")
    if node.tag == OBJECT:
        allowed.add("Classification")
        if "Classification" in node.attrib:
            yield "Classification", node.get("Classification")
    if parent in {"GeneratorEntryTypes", "ComponentTypes"}:
        allowed.update(("Name", "type"))
        yield parent, node.get("type", "")
    if node.tag == "DamageModification":
        allowed.add("ModificationName")
    for key in node.attrib.keys() - allowed:
        raise ValueError(f"{path}: unsupported {key}={node.get(key)} on {node.tag}")


def _mortar_health(node, path):
    """Only the German concrete gun and its inherited brush may override health."""
    require(
        node.tag == OBJECT
        and node.get("Modify") == ""
        and node.get("Name") in {"Turret_Mortar_Concrete_German", "Turret_Mortar_Concrete_German_Brush_Proxy"}
        and len(node.findall("DamageableComponent")) == 1,
        f"{path}: unexpected DamageableComponent",
    )
    part = node.find("DamageableComponent")
    for tag in ("MaxHealth", "OverrideValue"):
        require(not part.attrib and not (part.text or "").strip() and len(part) == 1, f"{path}: expected only {tag}")
        part = part[0]
        require(part.tag == tag and not (part.tail or "").strip(), f"{path}: invalid {tag}")
    require(not part.attrib and not len(part) and part.text == "600", f"{path}: expected 600 health")


def check_trench_shock(root):
    """The trial overrides a single server value on British Raiders, never physical damage."""
    require(root.tag == "ObjectTypeList" and not root.attrib, "unexpected Raider trial root")
    (obj,) = root
    (comp,) = obj
    (rate,) = comp
    require(
        obj.tag == OBJECT
        and obj.attrib == {"Name": "COMPANY_Infantry_British_Raider", "Modify": ""}
        and comp.tag == "CompanyComponent"
        and not comp.attrib
        and rate.tag == "TrenchMoraleDamagePerSecond"
        and rate.attrib == {"network": "server"}
        and not len(rate)
        and (rate.text or "").strip() == "1",
        "expected only British Raider trench morale damage of one per second",
    )
    for part in (root, obj, comp, rate):
        require(
            not (part.tail or "").strip() and (part is rate or not (part.text or "").strip()),
            "unexpected Raider trial text",
        )


def _weather_record(node, path):
    """The private weather override has its own closed vocabulary, not new object tags."""
    shape = ["RandomizePatternSelection", "Patterns"]
    if node.get("name") != "Default_Always_Clear":
        shape.insert(0, "EmitterName")
    require([c.tag for c in node] == shape, f"{path}: unexpected weather scenario fields")
    phases = node[-1]
    require(len(phases) > 0, f"{path}: missing weather phases")
    fields = ["Weather", "EmitterIntensity", "LightningIntensity", "Duration", "EaseOutDuration"]
    for phase in phases:
        require(phase.tag == "Phase", f"{path}: unexpected weather pattern")
        row = [c.tag for c in phase]
        require(row in (fields, [*fields, "FogPlaneInterpolationAlpha"]), f"{path}: invalid weather phase")
    for child in node.iter():
        require(child is node or not child.attrib, f"{path}: unexpected weather attribute")
        require(not (child.tail or "").strip(), f"{path}: text after {child.tag}")
        text = (child.text or "").strip()
        if child.tag in {"WeatherScenarioClass", "Patterns", "Phase"}:
            require(not text, f"{path}: text in weather group")
        else:
            require(text and not len(child), f"{path}: expected literal {child.tag}")


def _registration_groups(node, path):
    if node.tag == "ModConfig":
        # A second loader list can replace the first instead of extending it.
        groups = [child.tag for child in node if child.tag in LISTS]
        require(len(groups) == len(set(groups)), f"{path}: duplicate registration group")
    if node.tag in LISTS:
        require(len(node) and not (node.text or "").strip(), f"{path}: expected entries in {node.tag}: {node.text}")


def references(node, path, parent=None):
    """Walk only the supported dialect; reject unknown attributes and empty references."""
    yield from attributes(node, path, parent)
    if parent is None and node.tag == "WeatherScenarioClass":
        _weather_record(node, path)
        return
    _registration_groups(node, path)
    entries = set()
    for child in node:
        tag = child.tag
        require(not (child.tail or "").strip(), f"{path}: unexpected text after {tag}: {child.tail}")
        if "Name" in child.attrib:
            name = child.get("Name")
            require(name.strip() and name.casefold() not in entries, f"{path}: duplicate or empty {tag} {name}")
            entries.add(name.casefold())
        if tag == "DamageableComponent":
            _mortar_health(node, path)
            continue
        if node.tag in LISTS:
            require(tag.lower() == "entry", f"{path}: expected Entry in {node.tag}: {tag}")
            kind = LISTS[node.tag]
        elif parent in DIFFICULTY_GROUPS and node.tag == "Entry" and tag == "Key":
            require(
                not len(child) and (child.text or "").strip() in DIFFICULTY_KEYS,
                f"{path}: invalid difficulty Key {child.text!r}",
            )
            kind = None
        elif parent == "Settings" and node.tag == "Entry" and tag == "Key":
            require(
                not len(child) and (child.text or "").strip() in SURFACE_FX_KEYS,
                f"{path}: invalid SurfaceFX Key {child.text!r}",
            )
            kind = None
        elif parent == "EnvironmentAssetNames" and node.tag == "Entry" and tag == "Key":
            require(
                not len(child) and (child.text or "").strip() in ENVIRONMENT_KEYS,
                f"{path}: invalid EnvironmentAssetNames Key {child.text!r}",
            )
            kind = None
        else:
            kind = SCALARS.get(tag)
        if kind:
            require(not len(child), f"{path}: expected literal {tag}")
            yield kind, (child.text or "").strip()
        else:
            require(
                tag in STRUCTURE
                or tag in LISTS
                or (parent in (*DIFFICULTY_GROUPS, "Settings", "EnvironmentAssetNames") and tag == "Key"),
                f"{path}: unsupported tag {tag}",
            )
        yield from references(child, path, node.tag)


def records(path, root):
    """Validate the root and yield each top-level record with its optional ID."""
    require(root.tag in ROOTS and len(root), f"{path}: unknown/empty root {root.tag}")
    require(not root.attrib, f"{path}: unsupported attributes on {root.tag}")
    named = set()
    for node in root:
        require(node.tag in ROOTS[root.tag], f"{path}: unexpected {node.tag}")
        if node.tag in {"AIPersonalityTypeClass", "WeatherScenarioClass"}:
            require(set(node.attrib) == {"name"}, f"{path}: unsupported attributes on {node.tag}")
            name = node.get("name", "")
            require(
                name.strip() and name == name.strip() and name.casefold() not in named,
                f"{path}: missing/duplicate {node.tag} name {name!r}",
            )
            named.add(name.casefold())
            yield node, None
        elif node.tag not in {"ModInfo", "ModConfig", "GameConstantsClass"}:
            name = node.get("Name", "")
            require(
                name.strip() and name == name.strip(),
                f"{path}: missing/invalid {node.tag} Name",
            )
            yield node, name
        else:
            require(not node.attrib, f"{path}: unexpected attributes on {node.tag}")
            yield node, None


def text_ids(mod):
    """Combine generated package text IDs with unique translation keys."""
    ids = set()
    for group in (
        package.MEMORY_TEXT,
        package.REBUILD_TEXT,
        package.RECEIPT_TEXT,
        package.DEPOT_TEXT,
        package.SITE_TEXT,
    ):
        ids.update(symbol("text", n) for n in group)
    for path in files(mod, ".tsv", required=False):
        for name in package.tsv_keys(path.read_bytes()):
            key = symbol("text", name)
            require(key not in ids, f"{path}: duplicate text {name}")
            ids.add(key)
    for path in files(mod, ".csv", required=False):
        with path.open(encoding="utf-16", newline="") as stream:
            rows = csv.reader(stream)
            require(next(rows, [])[:1] == ["TEXT ID"], f"{path}: expected TEXT ID")
            for row in rows:
                require(row and row[0].strip(), f"{path}: empty text ID")
                key = symbol("text", row[0])
                require(key not in ids, f"{path}: duplicate text {row[0]}")
                ids.add(key)
    return ids


def links(path, node):
    """Yield normalized references including inheritance and script paths."""
    if "Variant" in node.attrib:
        base = node.get("Variant")
        require("Modify" not in node.attrib, f"{path}: Modify and Variant {base}")
        require(base.casefold() != node.get("Name").casefold(), f"{path}: self Variant {base}")
        yield node.tag, base
    if Path(path).name == crew_rules.FILENAME:
        # _xml_group validates the exact schema before collecting the named references.
        yield from attributes(node, path, None)
        for unit in node.findall("CompanyComponent/StartingUnitCounts/entry/key"):
            yield OBJECT, unit.text
        for row in node.findall("BrushComponent/CompaniesByNationalityState/Entry"):
            yield STATE, row.findtext("State")
            yield OBJECT, row.findtext("AlternativeTypes/Entry")
        return
    if path.name == "V2_TrenchShock.xml":
        # _xml_group checks the exact record; no new Company tags in the general dialect.
        yield from attributes(node, path, None)
        return
    for kind, value in references(node, path):
        if kind == "script":
            script = value.replace("\\", "/")
            require(script.startswith("lua/"), f"{path}: invalid script {value}")
            yield kind, script.removeprefix("lua/")
        else:
            yield kind, value


def _check_record_parity(path, node, parity):
    for parent_tag, child in _iter_descendants(node):
        key = (node.tag, parent_tag, child.tag)
        label = f"{node.tag}/{child.tag}" if parent_tag == node.tag else f"{node.tag}/{parent_tag}/{child.tag}"
        expected = parity.strict_network.get(key)
        actual = child.get("network")
        if expected is not None:
            require(actual == expected, f"{path}: {label} requires network={expected!r}, got {actual!r}")
        elif actual is not None and key in parity.never_network:
            raise ValueError(f"{path}: {label} has unexpected network={actual!r}")
    if node.tag == "Instance" and "Modify" not in node.attrib:
        name = node.get("Name", "")
        variant = node.get("Variant")
        folded = variant.casefold() if variant else ""
        if any(node.find(tag) is not None for tag in SKIRMISH_INSTANCE_TAGS):
            require(
                folded in parity.skirmish_bases,
                f"{path}: skirmish Instance {name} Variant={variant!r} must inherit a stock skirmish base",
            )
        if variant and node.find("MapFileName") is not None:
            require(
                folded not in parity.concrete_instances,
                f"{path}: Instance {name} with MapFileName cannot inherit concrete map Variant={variant!r}",
            )


def check_xml(mod, stock):
    """Resolve forward references, reject collisions and cycles, enforce stock XML parity, and count links."""
    stock_names, parity = _stock_data(stock)
    names = stock_names | text_ids(mod)
    scripts = mod / package.LUA
    names.update(symbol("script", p.relative_to(scripts).as_posix()) for p in files(scripts, ".lua", required=False))
    paths = files(mod, ".xml")
    # These source sets edit the same native records. Never accept their combination in a ZIP.
    if mod.resolve() == (package.ROOT / "mod").resolve():
        folder = mod / "Data/XML"
        works = {folder / "V2_Commission.xml", folder / "V2_Works.xml"}
        require(works <= set(paths), "missing depot source")
        upkeep = folder / "V2_Quartermaster.xml"
        require(upkeep in paths, "missing upkeep source")
        shared = [p for p in paths if p not in works and p != upkeep]
        return (
            _xml_group(shared, names.copy(), parity)
            + _xml_group(sorted(works), names.copy(), parity)
            + _xml_group([upkeep], names, parity)
        )
    return _xml_group(paths, names, parity)


def _xml_group(paths, names, parity):
    seen = {}
    variants = graphlib.TopologicalSorter()
    refs = []
    for path in paths:
        root = parse(path)
        if path.name == crew_rules.FILENAME:
            crew_rules.check(root, routed=root.find("ObjectTypeClass/BrushComponent") is not None)
        if path.name == "V2_TrenchShock.xml":
            check_trench_shock(root)
        file_key = symbol("file:" + root.tag, path.name)
        require(file_key not in names, f"{path}: ambiguous XML registration {path.name}")
        names.add(file_key)
        for node, name in records(path, root):
            if name:
                key = symbol(node.tag, name)
                require(key not in seen, f"{path}: duplicate {node.tag} {name}")
                seen[key] = path
                if "Variant" in node.attrib:
                    variants.add(key, symbol(node.tag, node.get("Variant")))
                modify = "Modify" in node.attrib
                require(
                    modify == (key in names),
                    f"{path}: collision or missing Modify target {name}",
                )
                add_definition(names, node, name)
            _check_record_parity(path, node, parity)
            refs.extend((path, k, v) for k, v in links(path, node))
    for path, kind, value in refs:
        require(
            value and symbol(kind, value) in names,
            f"{path}: unresolved {kind} {value!r}",
        )
    try:
        variants.prepare()
    except graphlib.CycleError as exc:
        cycle = exc.args[1]
        raise ValueError(f"{seen[cycle[0]]}: cyclic Variant {cycle}") from exc
    return len(refs)


# Keep the AST on the parser side. Only names/locations cross the pipe, not
# source, comments or diagnostic excerpts. Input files are never executed.
_LUA = r"""
local function parse(path)
    local file = assert(io.open(path, 'rb'))
    local s = require('luacheck.check_state').new(file:read('*a'))
    file:close()
    for _,stage in ipairs({'parse', 'unwrap_parens', 'linearize'}) do
        local ok,err = pcall(require('luacheck.stages.'..stage).run, s)
        if not ok then error(path..':'..tostring(err.line)..': invalid Lua ('..stage..')') end
    end
    return s.ast
end
local function emit(path, node, kind, name)
    assert(not path:find('%c') and not name:find('%c'), path..': invalid symbol')
    io.write(path, ':', node.line or 1, '\t', kind, '\t', name, '\n')
end
local function literal(node)
    return node and node.tag=='String' and node[1] or '?'
end
local function spelling(node)
    if not node then return end
    if node.tag=='Id' then return node[1] end
    if node.tag=='Index' and node[2].tag=='String' then
        local base=spelling(node[1])
        if base then return base..'.'..node[2][1] end
    end
end
-- PG libraries expose a bindings table and an array of public names. Neither
-- a string in a comment nor an internal helper establishes a callable export.
local function exports(path, ast)
    local funcs,lib,returned = {},nil,nil
    for _,n in ipairs(ast) do
        if n.tag=='Local' or n.tag=='Set' or n.tag=='Localrec' then
            for i,lhs in ipairs(n[1]) do
                local key,rhs=spelling(lhs),n[2] and n[2][i]
                if key and rhs and rhs.tag=='Function' then funcs[key]=true end
                if key=='lib' and rhs and rhs.tag=='Table' then lib=rhs end
                if key=='sandbox_accessible_globals' and rhs and rhs.tag=='Table' then
                    for _,pair in ipairs(rhs) do
                        if pair.tag=='Pair' and literal(pair[1])=='PG' and pair[2].tag=='Table' then
                            for _,field in ipairs(pair[2]) do
                                if field.tag=='String' then emit(path,field,'field',field[1]) end
                            end
                        end
                    end
                end
            end
        elseif n.tag=='Return' then returned=spelling(n[1]) end
    end
    if not lib or returned~='lib' then return end
    local public,bindings={},{}
    for _,entry in ipairs(lib) do
        if entry.tag=='Table' then
            for _,field in ipairs(entry) do
                if field.tag=='String' then public[field[1]]=true end
            end
        elseif entry.tag=='Pair' and entry[1].tag=='String' then bindings[entry[1][1]]=entry[2] end
    end
    for key,value in pairs(bindings) do
        if public[key] and (value.tag=='Function' or funcs[spelling(value)]) then
            emit(path,value,'export',key)
        end
    end
    for _,n in ipairs(ast) do
        if n.tag=='Call' and spelling(n[1])=='PG_Merge_Lib_Tables' and spelling(n[2])=='lib'
            and n[3] and n[3].tag=='Call' and spelling(n[3][1])=='PG_Require' then
            emit(path,n,'merge',literal(n[3][2]))
        end
    end
end
-- Linearize assigns a distinct var to every lexical binding (including
-- parameters). Trace aliases, including the guarded PGServer or {} idiom.
local function origin(n,seen)
    if not n or seen[n] then return end
    seen[n]=true
    if n.tag=='Id' then
        if not n.var then return n[1] end
        local result
        for _,v in ipairs(n.var.values) do
            local name=origin(v.node,seen)
            if name and (name:match('^PG') or name:match('^Misc') or name=='require'
                or name:match('^@frames') or name:match('^@lazy')
                or name:match('^V2Engine') or name=='pcall' or name=='xpcall') then
                if #n.var.values~=1 then return name..'.?' end
                result=name
            end
        end
        return result
    elseif n.tag=='Call' and n[1].tag=='Id' and not n[1].var and n[1][1]=='PG_Import' then
        return (#n==2 and literal(n[2])=='Utils.LazyAPI') and '@lazy' or '@frames'
    elseif n.tag=='Index' or n.tag=='Invoke' then
        local base=origin(n[1],seen)
        if base then
            local field=literal(n[2])
            if not field:match('^[%a_][%w_]*$') then field='?' end
            return base..'.'..field
        end
    elseif n.tag=='Paren' then return origin(n[1],seen)
    elseif n.tag=='Op' and (n[1]=='and' or n[1]=='or') then
        local a,b=origin(n[2],seen),origin(n[3],seen)
        if a and b and a~=b then return a..'.?' end
        return a or b
    end
end
-- The skirmish adapter copies the full table before overriding two functions.
-- Only accept that exact forwarding loop, not arbitrary dynamic member writes.
local function copies_misc(node)
    local vars,iter,body=node[1],node[2][1],node[3]
    if #vars~=2 or #node[2]~=1 or iter.tag~='Call' or #iter~=2
        or iter[1].tag~='Id' or origin(iter[1],{})~='pairs'
        or iter[2].tag~='Id' or origin(iter[2],{})~='Misc'
        or #body~=1 or body[1].tag~='Set' then return false end
    local lhs,rhs=body[1][1],body[1][2]
    return #lhs==1 and #rhs==1 and lhs[1].tag=='Index' and lhs[1][1].tag=='Id'
        and origin(lhs[1][1],{})=='Misc'
        and lhs[1][2].var==vars[1].var and rhs[1].var==vars[2].var
end
local function inspect(path,node,mode)
    if type(node)~='table' then return end
    local tag=node.tag
    if tag=='Forin' and copies_misc(node) then return end
    if tag=='Pair' and literal(node[1])=='mesh' and path:match('/V2/Mechanics/cratersData%.lua$') then
        emit(path,node,'crater',literal(node[2]))
    end
    if tag=='Id' or tag=='Index' or tag=='Invoke' then
        local name=origin(node,{})
        if name then emit(path,node,tag=='Invoke' and 'call' or mode or 'read',name) end
        if tag~='Id' then
            -- Also visit nested expressions in a computed receiver: resolving
            -- (probe() and PGServer).Go must not swallow probe().
            if not name or node[1].tag~='Id' then inspect(path,node[1],'alias') end
            inspect(path,node[2])
            for i=3,#node do inspect(path,node[i]) end
        end
    elseif tag=='Call' then
        local callee=origin(node[1],{})
        if callee=='require' then emit(path,node,'import',#node==2 and literal(node[2]) or '?') end
        if callee=='PG_Import' then
            local plain=node[1].tag=='Id' and not node[1].var and #node==2
            local lib=plain and literal(node[2]) or '?'
            emit(path,node,'library',lib)
            if mode~='alias' then emit(path,node,mode or 'read',lib=='Utils.LazyAPI' and '@lazy' or '@frames') end
        else inspect(path,node[1],'call') end
        for i=2,#node do
            local callback=i==2 and (callee=='pcall' or callee=='xpcall') or i==3 and callee=='xpcall'
            if callback and origin(node[i],{})=='require' then emit(path,node,'import','?') end
            local argmode=callee=='type' and 'type' or 'read'
            inspect(path,node[i],callback and 'call' or argmode)
        end
    elseif tag=='Set' or tag=='Local' or tag=='Localrec' then
        for i,lhs in ipairs(node[1]) do
            local rhs=node[2] and node[2][i]
            if tag=='Set' then inspect(path,lhs,'write') end
            local alias=lhs.tag=='Id' and lhs.var
            inspect(path,rhs,alias and 'alias' or 'read')
        end
        for i=#node[1]+1,#(node[2] or {}) do inspect(path,node[2][i]) end
    elseif tag=='Op' and (node[1]=='and' or node[1]=='or') then
        inspect(path,node[2],mode)
        inspect(path,node[3],mode)
    elseif tag=='Paren' then inspect(path,node[1],mode)
    else
        for _,child in ipairs(node) do inspect(path,child) end
    end
end
for i=2,#arg do
    local path=arg[i]
    local ast=parse(path)
    if arg[1]=='stock' then exports(path,ast)
    elseif arg[1]=='map' then
        for _,n in ipairs(ast) do
            if n.tag=='Set' and n[2][1].tag=='Function' then
                local lhs=n[1][1]
                if lhs.tag=='Id' and not lhs.var then emit(path,n,'callback',lhs[1])
                elseif lhs.tag=='Index' and lhs[1].tag=='Id' and not lhs[1].var and lhs[2].tag=='String' then
                    emit(path,n,'callback',lhs[1][1]..'.'..lhs[2][1])
                end
            end
        end
    else inspect(path,ast) end
end
"""


def facts(paths, mode):
    """Return source locations and names from a read-only luacheck AST walk."""
    checks = Path(os.environ.get("TWWF_CHECK_ENV", "work/checks")) / "usr"
    modules = checks / "share/lua/5.1"
    result = subprocess.run(
        [checks / "bin/lua5.1", "-", mode, *paths],
        input=_LUA,
        text=True,
        capture_output=True,
        check=False,
        env={"LUA_PATH": f"{modules}/?.lua;{modules}/?/init.lua"},
    )
    require(result.returncode == 0, result.stderr.strip())
    return [line.split("\t") for line in result.stdout.splitlines()]


CALLS = {
    "PGGame.Get_Instance_Name",
    "PGGame.Get_Campaign_Game_Round",
    "PGServer.Get_Current_Front_Age",
    "PGServer.Get_Current_Front_Battle_Count",
    "PGServer.Get_Current_Defender_Strategic_Region",
    "Misc.ListBoxText_Add_Text",
    "Misc.ListBoxText_Set_Text",
    "Misc.ListBoxText_Set_Hidden",
    "Misc.TextControl_Set_Hidden",
    "Misc.DialogBox_Display_Popup",
    "Create_Timer",
    "Start_Timer",
    "Stop_Timer",
    "Get_Timer_Remaining_Time",
    "Get_Capture_Point_Owning_Team",
    "Register_Global_Signal",
    "Unregister_Global_Signal",
    "Get_Instance_Name",
}
# Public CI has no engine files. Declare extra observations per
# named entry only; the private check still requires actual exported names.
CRATER_CALLS = {
    "PGServer.Create_Object",
    "PGGame.Get_Is_Campaign",
    "PGGame.Get_Environment_Player",
    "PGGame.Create_ObjectSet",
    "PGGame.Collect_Objects_In_Range_Of_Point",
    "PGGame.ObjectSet_Values",
    "PGGame.Is_Object_Valid",
    "PGGame.Get_Object_ID",
    "PGGame.Get_Object_By_ID",
    "PGGame.Get_Object_Owner_Player",
    "PGGame.Get_Object_Classification",
    "PGGame.Get_Object_Type_Name",
    "PGGame.Get_Object_X",
    "PGGame.Get_Object_Y",
    "PGGame.Get_Object_Facing",
}
BREAD_CALLS = {
    "PGGame.Get_Object_ID",
    "PGGame.Is_Object_Valid",
    "Is_Player_Human",
    "PGGame.Get_Player_Faction",
    "PGGame.Get_Player_Currency",
    "PGGame.Get_Player_Strategic_Currency",
    "PGGame.Get_Campaign_Date_Month",
    "PGGame.Get_Campaign_Date_Year",
    "PGServer.Server_Register_Strategic_Event_Popped_Up",
    "PGServer.Server_Register_Strategic_Event_Closed",
    "PGServer.Start_Strategic_Event",
}
JOINT_CALLS = {
    "PGGame.Get_Object_By_ID",
    "PGGame.Get_Object_Type_Name",
    "PGGame.Get_Object_ID",
    "PGGame.Is_Object_Valid",
    "PGGame.Create_ObjectSet",
    "PGGame.ObjectSet_Values",
    "PGGame.Collect_Trench_Objects_Connected_To_Point",
}
HANDOVER_CALLS = {
    "Get_Is_Campaign",
    "Get_Is_Human_Attacker",
    "Is_Player_Human",
    "Is_Timer_Active",
    "PGGame.Get_Object_By_Name",
    "PGGame.Get_Object_By_ID",
    "PGGame.Is_Object_Valid",
    "PGGame.Get_Object_ID",
    "PGGame.Get_Object_Name",
    "PGGame.Get_Capture_Point_Owning_Team",
    "PGGame.Get_Object_Owner_Player",
    "PGGame.Get_Company_Health",
    "PGGame.Is_Object_In_State",
    "PGGame.Get_Trench_Occupation",
    "PGGame.Get_Trench_Occupied_By_Company",
    "PGGame.Get_Companies_Occupying_Trench",
    "PGGame.Create_ObjectSet",
    "PGGame.ObjectSet_Values",
}
AI_TACTICAL_CALLS = {
    "PGGame.Get_Is_Campaign",
    "PGGame.Is_Object_Valid",
    "PGGame.Get_Object_ID",
    "PGGame.Get_Object_Owner_Player",
    "PGGame.Get_Player_Faction",
    "PGGame.Get_Object_Type_Name",
    "PGGame.Get_Object_Classification",
    "PGGame.Get_Object_By_ID",
    "PGGame.Get_Object_X",
    "PGGame.Get_Object_Y",
    "PGGame.Get_Player_Currency",
    "PGGame.Get_Object_Attribute_Value",
    "PGGame.Get_Company_From_Object",
    "PGGame.Get_Company_Health",
    "PGGame.Is_Object_In_State",
    "PGGame.Register_Object_Signal",
    "PGGame.Unregister_Object_Signal",
    "PGGame.Create_ObjectSet",
    "PGGame.ObjectSet_Values",
    "PGGame.Get_Companies_Occupying_Trench",
    "PGGame.Get_Trench_Occupied_By_Company",
    "PGServer.Get_Current_Front_Battle_Count",
    "PGServer.Can_See_Position",
    "PGServer.Order_Company_Garrison_Trench",
    "PGServer.Order_Company_Ungarrison",
    "PGServer.Order_Company_With_Target_Position",
    "PGServer.Order_Company_With_Target_Object",
    "PGServer.Set_Company_Formation",
    "PGServer.Retreat_Company",
    "PGServer.Can_Ability_Target_Position",
    "PGServer.Use_Ability_Item_With_Target_Position",
    "Misc.GetObjectsInRadius",
    "Misc.IsObjectValid",
    "PGGame.Create_Timer",
    "PGGame.Start_Timer",
    "PGGame.Is_Timer_Active",
    "PGGame.Stop_Timer",
}
AI_TACTICAL_WRITES = {
    "LoadGameplayData",
    "V2_BestAI_State",
    "PreBattleManager.PurchaseTrenches",
    "PreBattleManager.Supplement",
    "OffenseManager.Init",
    "OffenseManager.Director",
    "OffenseManager.ScoutCheck",
    "OffenseManager.ReinforcementsAvailable",
    "OffenseManager.Attack",
    "OffenseManager.CoordinateAttackers",
    "DefenseManager.Init",
    "DefenseManager.SpawnDefenders",
    "DefenseManager.AllocateDefenses",
    "DefenseManager.AllocateTrenches",
    "DefenseManager.DefenseTick",
    "AbilityManager.LaunchAirMission",
    "AbilityManager.RequestArtillery",
    "AbilityManager.SortArtilleryTargets",
    "AIData.OffensiveMode",
    "AIData.MaxActiveTanks",
    "AIData.DefensePulse",
}
AI_TACTICAL_READS = {
    "PGGame",
    "PGServer",
    "Misc",
    "InitializeAI",
    "LoadGameplayData",
    "ModCompanyData",
    "AIData.AIPlayer",
    "AIData",
    "AIData.GamePhase",
    "AIData.IsNotHistorical",
    "AIData.TutorialActive",
    "AIData.OffensiveMode",
    "AIData.MaxActiveTanks",
    "AIData.DefensePulse",
    "V2_BestAI_State",
    "PreBattleManager",
    "PreBattleManager.PurchaseTrenches",
    "PreBattleManager.Supplement",
    "OffenseManager",
    "OffenseManager.Init",
    "OffenseManager.Director",
    "OffenseManager.ScoutCheck",
    "OffenseManager.ReinforcementsAvailable",
    "OffenseManager.Attack",
    "OffenseManager.CoordinateAttackers",
    "DefenseManager",
    "DefenseManager.GamePhaseStarted",
    "DefenseManager.Init",
    "DefenseManager.SpawnDefenders",
    "DefenseManager.AllocateDefenses",
    "DefenseManager.AllocateTrenches",
    "DefenseManager.DefenseTick",
    "CompanyBehaviors",
    "CompanyBehaviors.SetBehaviors",
    "CompanyBehaviors.GetEngageCombat",
    "CompanyBehaviors.GetControlArea",
    "AbilityManager",
    "AbilityManager.LaunchAirMission",
    "AbilityManager.RequestArtillery",
    "AbilityManager.SortArtilleryTargets",
}
AI_STRATEGIC_CALLS = {
    "PGAI.AIUtilStrategic_Convert_Resources_To_Supply",
    "PGAI.AIUtilStrategic_Build_Object",
    "PGAI.AIUtilStrategic_Get_Espionage_Mission_Resource_Cost",
    "PGGame.Register_Global_Signal",
    "PGGame.Get_Campaign_Date_Year",
    "PGGame.Get_Campaign_Date_Month",
    "PGGame.Client_Send_Network_Message",
}
AI_STRATEGIC_WRITES = {
    "InitializeAI",
    "V2_BestAI_StratState",
}
AI_STRATEGIC_READS = {
    "PGGame",
    "PGAI",
    "TGWStrategicAI",
    "InitializeAI",
    "V2_BestAI_StratState",
}
AI_BATTLECMD_CALLS = {
    "PGAI.Get_Local_Player",
    "PGGame.Create_ObjectSet",
    "PGGame.Collect_Player_Objects",
    "PGGame.Collect_Objects_By_Type",
    "PGGame.Collect_Objects_By_Classification",
    "PGGame.ObjectSet_Values",
    "PGGame.Is_Object_Valid",
    "PGGame.Is_Object_In_State",
    "PGGame.Is_Object_State_String_Valid",
    "PGGame.Get_Object_ID",
    "PGGame.Get_Object_By_ID",
    "PGGame.Get_Object_Owner_Player",
    "PGGame.Get_Object_Classification",
    "PGGame.Get_Object_Type_Name",
    "PGGame.Get_Object_X",
    "PGGame.Get_Object_Y",
    "PGGame.Get_Object_Facing",
    "PGGame.Get_Capture_Point_Owning_Team",
    "PGGame.Get_Company_Health",
    "PGGame.Get_Company_Max_Health",
    "PGGame.Get_Trench_Occupied_By_Company",
    "PGGame.Get_Trench_Max_Occupation",
    "PGGame.Get_Trench_Occupation",
    "PGGame.Get_First_Player_Of_Faction",
    "PGGame.Get_Players",
    "PGGame.Get_Player_Team_ID",
    "PGGame.Get_Player_Currency",
    "PGGame.Get_Player_Population",
    "PGGame.Get_Player_Max_Population",
    "PGGame.Get_Player_Faction",
    "PGGame.Get_Object_Attribute_Value",
    "PGGame.Get_Is_Campaign",
    "PGGame.Get_Nearest_Passable_Point",
    "PGGame.Create_Timer",
    "PGGame.Start_Timer",
    "PGGame.Stop_Timer",
    "PGGame.Register_Global_Signal",
    "PGGame.Register_Object_Signal",
    "PGServer.Can_See_Position",
    "PGServer.Order_Company_Garrison_Trench",
    "PGServer.Order_Company_Ungarrison",
    "PGServer.Order_Company_With_Target_Position",
    "PGServer.Order_Company_With_Target_Object",
    "PGServer.Set_Company_Formation",
    "PGServer.Retreat_Company",
    "PGServer.Can_Ability_Target_Position",
    "PGServer.Use_Ability_Item_With_Target_Position",
    "PGServer.Use_Ability_Item_With_No_Target",
    "PGServer.Queue_Pre_Battle_Artillery_Event",
    "PGServer.Create_Reinforcement",
    "PGServer.Get_Company_Reinforcement_Limit",
    "Misc.StartTacticalStrategicGameEvent",
}
AI_BATTLECMD_WRITES = {
    "InitializeAI",
    "V2_BattleCmd_State",
    "AIReturnToDefense",
    "AIContinueAttacking",
    "AIRallyUnits",
    "AISendAttack",
    "AISetEventEnabled",
    "AISetTargetingPriorities",
    "AIDisableSurrender",
}
AI_BATTLECMD_READS = {
    "PGGame",
    "PGServer",
    "PGAI",
    "PGAI.Get_Local_Player",
    "TGWAI",
    "TGWAI.Print",
    "InitializeAI",
    "V2_BattleCmd_State",
    "AIReturnToDefense",
    "AIContinueAttacking",
    "AIRallyUnits",
    "AISendAttack",
    "AISetEventEnabled",
    "AISetTargetingPriorities",
    "AIDisableSurrender",
    "AIData",
    "ModCompanyData",
    "AIData.AIPlayer",
    "AIData.HumanPlayer",
    "AIData.OffensiveMode",
    "AIData.GamePhase",
    "Companies",
    "PreBattleManager",
    "PreBattleManager.Print",
    "DefenseManager",
    "DefenseManager.Print",
    "OffenseManager",
    "AbilityManager",
    "EventManager",
    "TrenchManager",
    "CompanyBehaviors",
    "CompanyBehaviors.SetBehaviors",
    "PGGame.Get_Object_By_ID",
    "PGGame.Is_Object_State_String_Valid",
    "PGGame.Collect_Objects_By_Type",
    "PGGame.Collect_Objects_By_Classification",
    "PGGame.Get_Object_Facing",
    "PGGame.Get_Company_Max_Health",
    "PGGame.Get_First_Player_Of_Faction",
    "PGGame.Get_Players",
    "PGGame.Get_Player_Team_ID",
    "PGGame.Get_Is_Campaign",
    "PGGame.Get_Nearest_Passable_Point",
    "PGGame.Stop_Timer",
    "PGServer.Order_Company_Ungarrison",
    "PGServer.Order_Company_With_Target_Object",
    "PGServer.Set_Company_Formation",
    "PGServer.Retreat_Company",
    "PGServer.Can_Ability_Target_Position",
    "PGServer.Create_Reinforcement",
    "PGServer.Get_Company_Reinforcement_Limit",
    "Misc",
    "Misc.StartTacticalStrategicGameEvent",
}
LIBRARIES = {
    "Libs.AI.PGAI": "PGAI",
    "Libs.PGGame": "PGGame",
    "Libs.PGServer": "PGServer",
    "Libs.PGClient": "PGClient",
    "Design.Misc": "Misc",
    "Utils.Sandbox": "PG",
}
BUILTINS = {
    "assert",
    "error",
    "ipairs",
    "next",
    "pairs",
    "pcall",
    "print",
    "require",
    "select",
    "tonumber",
    "tostring",
    "type",
    "unpack",
    "xpcall",
    "math",
    "string",
    "table",
}
MAP_DATA = {
    "InstanceInfo",
    "MapData",
    "VictoryData",
    "Phase01_ObjectiveObjects",
    "Faction1Control",
    "Faction2Control",
    "TGWStrategicEventManager",
    "TGWStrategicAI",
}
FORT_IMPORTS = {
    f"TrenchTemplates.FAR_20x25_MAP_{family}_0{variant}"
    for family in ("02_TMP_FORT_A", "02_TMP_FORT_B", "02_TMP_FORT_C", "06_TMP_FORT")
    for variant in (1, 2)
}
# Staged optional AI Cheats / Star Recovery modules loaded via pcall;
# permitted absent only in partial archives before player_front bundles ModSettings.
OPTIONAL_AI_CHEATS_IMPORTS = {
    "V2.Mechanics.ai_cheats",
    "V2.Mechanics.ai_cheatsData",
    "ModSettings.AICheatsBridge",
}
OPTIONAL_STAR_RECOVERY_IMPORT = "V2.Mechanics.star_recovery"
OPTIONAL_KV_ADAPTER_IMPORT = "ModSettings.AICheatsKV"
OPTIONAL_UI_IMPORTS = {"UI.V2_DllModsUI", "UI.V2_StarRecoveryUI"}
MAP_IMPORTS = {
    "AI.TGWAI": {"InitializeAI", "LoadGameplayData"},
    "AI.TGWStrategicAI": {"InitializeAI", "UpdateAI"},
    "MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01": {"Main"},
    "MapScripts.TGW_Strategic_Victory_Conditions": {"Main", "Main_Common"},
    "MapScripts.FAR_20x22_MAP_03": {
        "Main",
        "GamePhaseStarted_Handler",
        "VictoryCPCheck",
        "MainObjectiveTimerComplete",
        "SetObjectiveText",
        "ServerTacticalStrategicScriptEvent_Handler",
    },
}


def library_facts(base):
    """Follow each merge once per importing namespace, batching shared paths."""
    paths = {".".join(p.relative_to(base).with_suffix("").parts): p for p in files(base, ".lua")}
    todo = {paths[k]: {v} for k, v in LIBRARIES.items() if k in paths}
    require(todo, f"{base}: missing pglua libraries")
    seen = set()
    while todo:
        batch, todo = todo, {}
        seen.update((path, prefix) for path, prefixes in batch.items() for prefix in prefixes)
        for loc, kind, name in facts(sorted(batch), "stock"):
            prefixes = batch[Path(loc.rsplit(":", 1)[0])]
            if kind == "merge":
                require(name in paths, f"{loc}: missing merged library {name}")
                for prefix in prefixes:
                    if (paths[name], prefix) not in seen:
                        todo.setdefault(paths[name], set()).add(prefix)
            else:
                for prefix in prefixes:
                    yield loc, kind, prefix, name


def documented(stock, manual):
    """Separate callable API names from read-only sandbox fields."""
    if stock is None:
        return CALLS, {"PG.IsLoad"}
    text = manual.read_text(encoding="utf-8")
    # Manual function headings, never examples or prose mentions.
    calls = set(re.findall(r"^ {3}([A-Z]\w*(?:\.\w+)?) \([^()\n]*\) *$", text, re.M))
    require(calls, f"{manual}: missing function headings")
    fields = set()
    for loc, kind, prefix, name in library_facts(stock / "lua/pglua"):
        require(re.fullmatch(r"[A-Za-z_]\w*", name, re.ASCII), f"{loc}: invalid API identifier {name!r}")
        if kind == "field":
            fields.add("PG." + name)
        else:
            calls.add(prefix + "." + name)
            if prefix.startswith("PG"):
                calls.add(name)
    return calls, fields


def _map_callbacks(mod, source, name):
    """Expose extra stock hooks only to the entry point that calls them."""
    offered = MAP_IMPORTS[name]
    if name == "MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01" and source == str(
        mod / package.LUA / "MapScripts/V2_Upkeep.lua"
    ):
        offered = offered | {"TGWStrategicEventManager.StartStrategicEvent"}
    if name == "MapScripts.FAR_20x22_MAP_03":
        if source == str(mod / package.LUA / "MapScripts/V2_FirstField.lua"):
            offered = offered | {
                "CTrenchPauseTimer",
                "FillTrenchDataByInstance",
                "SpawnPlayerAssetsCount",
                "Check_Weather",
                "Main_Load",
            }
        elif source == str(mod / package.LUA / "MapScripts/V2_Ground_Painted.lua"):
            offered = offered | {"Check_Weather"}
    return offered


def _optional_import_callers(mod, name):
    """Return the exact allowed Lua caller paths for a staged optional module, or None."""
    lua = mod / package.LUA
    if name in OPTIONAL_AI_CHEATS_IMPORTS:
        return {str(lua / "AI/V2_BestAI_Strategic.lua"), str(lua / "AI/V2_BestAI_Tactical.lua")}
    if name == OPTIONAL_STAR_RECOVERY_IMPORT:
        return {str(lua / "AI/V2_BestAI_Strategic.lua")}
    if name in OPTIONAL_UI_IMPORTS:
        return {str(lua / "SetupEmptyUI.lua")}
    return None


def imports(mod, scripts, rows, stock):
    """Resolve literal modules and scope stock callbacks to their importing scripts."""
    callbacks = set()
    modules = {
        ".".join(p.relative_to(mod / package.LUA).with_suffix("").parts)
        for p in scripts
        if p.is_relative_to(mod / package.LUA)
    }
    for loc, kind, name in rows:
        if kind != "import":
            continue
        if name in FORT_IMPORTS:
            observer = mod / package.LUA / "MapScripts/V2_FirstField.lua"
            require(name not in modules and loc.rsplit(":", 1)[0] == str(observer), f"{loc}: unexpected fort {name}")
            if stock is not None:
                path = stock / "lua/lua" / Path(*name.split(".")).with_suffix(".lua")
                require(path.is_file(), f"{loc}: unresolved require {name}")
            continue
        if name in modules:
            require(name not in MAP_IMPORTS, f"{loc}: shadowed map {name}")
            if name == "MapScripts.V2_Ground_Frost":
                # Check_Weather is captured when the hook loads. A later import is too late.
                source = loc.rsplit(":", 1)[0]
                require((source, "Check_Weather") in callbacks, f"{loc}: no stock weather")
                callbacks.add((str(mod / package.LUA / "MapScripts/V2_Ground_Frost.lua"), "Check_Weather"))
            continue
        optional_callers = _optional_import_callers(mod, name)
        if optional_callers is not None:
            require(loc.rsplit(":", 1)[0] in optional_callers, f"{loc}: unexpected optional import {name}")
            repo_mod = package.ROOT / "mod" / package.LUA / Path(*name.split(".")).with_suffix(".lua")
            require(repo_mod.is_file(), f"{loc}: unresolved require {name}")
            continue
        if name == OPTIONAL_KV_ADAPTER_IMPORT:
            bridge = str(mod / package.LUA / "ModSettings/AICheatsBridge.lua")
            require(loc.rsplit(":", 1)[0] == bridge, f"{loc}: unexpected optional KV adapter import {name}")
            require((package.ROOT / "tools/lua/V2_AICheatsKV.lua").is_file(), f"{loc}: unresolved require {name}")
            continue
        require(name in MAP_IMPORTS, f"{loc}: unresolved require {name}")
        source = loc.rsplit(":", 1)[0]
        offered = _map_callbacks(mod, source, name)
        if stock is None:
            callbacks.update((source, k) for k in offered)
        else:
            path = stock / "lua/lua" / Path(*name.split(".")).with_suffix(".lua")
            require(path.is_file(), f"{loc}: unresolved require {name}")
            callbacks.update((source, k) for _, _, k in facts([path], "map") if k in offered)
    # A single private wrapper extends the real observer, not a second stock import.
    folder = mod / package.LUA / "MapScripts"
    orders, observer = str(folder / "V2_MarchOrders.lua"), str(folder / "V2_FirstField.lua")
    if any(
        kind == "import" and name == "MapScripts.V2_FirstField" and loc.rsplit(":", 1)[0] == orders
        for loc, kind, name in rows
    ):
        callbacks.update(
            (orders, signal)
            for signal in (
                "ServerTacticalStrategicScriptEvent_Handler",
                "MainObjectiveTimerComplete",
                "Main_Load",
                "GamePhaseStarted_Handler",
                "CTrenchPauseTimer",
            )
            if (observer, signal) in callbacks
        )
    _player_campaigns(folder, rows, callbacks)
    return callbacks


def _player_campaigns(folder, rows, callbacks):
    # Both player entries start March through their real import chain. Do not let a
    # similarly named script, or a missing link to the stock manager, grant Main.
    imports_by_file = {(loc.rsplit(":", 1)[0], name) for loc, kind, name in rows if kind == "import"}
    if (str(folder / "V2_Return.lua"), "Main") in callbacks and (
        str(folder / "V2_MarchLaunch.lua"),
        "MapScripts.V2_Return",
    ) in imports_by_file:
        for leaf in ("V2_Bread.lua", "V2_Guided_German.lua"):
            entry = str(folder / leaf)
            if (entry, "MapScripts.V2_MarchLaunch") in imports_by_file:
                callbacks.add((entry, "Main"))
                if (entry, "MapScripts.V2_FieldPost") in imports_by_file:
                    callbacks.add((str(folder / "V2_FieldPost.lua"), "V2_ReturnRoute"))


def _check_craters(rows, stock):
    # Lua data is parsed, not executed. Never accept an arbitrary object as scenery.
    expected = {"pr_ob_craterMesh_02", "pr_ob_craterMesh_04", "pr_ob_craterMesh_06"}
    meshes = [name for _, kind, name in rows if kind == "crater"]
    require(sorted(meshes) == sorted(expected), "invalid crater decoration names")
    if stock is not None:
        path = stock / "xml/Objects/Props/Props_Test.xml"
        names = {n.get("Name") for n in parse(path).findall("ObjectTypeClass[@Classification='Decoration']")}
        require(expected <= names, f"{path}: missing crater decoration")


FIELD_CALLS = {
    "Get_Is_Campaign",
    "Get_Is_Human_Attacker",
    "Is_Player_Human",
    "PGGame.Is_Object_Valid",
    "PGGame.Get_Object_ID",
    "PGGame.Get_Player_Faction",
    "PGGame.Get_Object_By_Name",
    "PGGame.Is_Object_In_State",
    "PGGame.Get_Object_Owner_Player",
    "PGGame.Get_Object_X",
    "PGGame.Get_Object_Y",
    "PGGame.Get_Object_Facing",
    "PGGame.Get_Object_Type_Name",
    "PGGame.Create_ObjectSet",
    "PGGame.ObjectSet_Values",
    "PGGame.Collect_Objects_By_Classification",
}
FIELD_LINK = {
    "Log",
    "KV_Get",
    "KV_Set",
    "KV_Del",
    "On_Before_Cache_Tactical",
    "Get_Object_Health",
    "Get_Trench_Links",
    "Get_Trench_Occupied",
}
RETURN_LINK = {"Get_Info", "Log", "KV_Get", "KV_Set", "KV_Del", "Is_Tactical_Return", "Consume_Tactical_Return"}
FRAME_CALLS = {"@frames." + k for k in ("Register_Function", "Unregister_Function", "Get_Registered_Funcs")}


def _observer_calls(mod, stock, rows):
    """Per-entry, named imports only. Bridge fields are not stock API exports."""
    folder = mod / package.LUA / "MapScripts"
    campaign = str(folder / "V2_Return.lua")
    allowed = {campaign: {"V2Engine." + field for field in RETURN_LINK}}
    allowed[str(folder / "V2_FirstField.lua")] = {"V2Engine." + name for name in FIELD_LINK}
    receipt = "V2Engine.Get_Native_Recreate_Suppressed"
    allowed[str(folder / "V2_MarchLaunch.lua")] = {
        receipt,
        "V2Engine.Set_Native_Recreate",
        "V2Engine.Set_Native_Recreate_Rule",
        "V2Engine.Clear_Native_Recreate_Rules",
        "V2Engine.Get_Region_State",
    }
    allowed[str(folder / "V2_MarchOrders.lua")] = {
        receipt,
        "V2Engine.Check_Structure_Placement",
        "V2Engine.Clear_Work_Veto_Circles",
        "V2Engine.Add_Work_Veto_Circle",
        "V2Engine.Remove_Structure",
        "V2Engine.Set_Object_Health",
    }
    allowed[str(mod / package.LUA / "ModSettings/AICheatsKV.lua")] = {
        "V2Engine",
        "V2Engine.KV_Get",
        "V2Engine.KV_Set",
        "V2Engine.Is_Tactical_Return",
    }
    allowed[str(mod / package.LUA / "AI/V2_TESTAiCheats.lua")] = {
        "V2Engine",
        "V2Engine.Log",
    }
    frames = set()
    setup_ui = str(mod / package.LUA / "SetupEmptyUI.lua")
    allowed[setup_ui] = {"PG_Import", "@lazy"}
    for loc, kind, name in rows:
        if kind == "library":
            path = loc.rsplit(":", 1)[0]
            if path == setup_ui and name == "Utils.LazyAPI":
                continue
            require(path == campaign and name == "Libs.FrameUpdate", f"{loc}: unexpected library {name}")
            frames.add(path)
    if frames:
        exports = FRAME_CALLS
        if stock is not None:
            path = stock / "lua/pglua/Libs/FrameUpdate.lua"
            require(path.is_file(), f"{path}: missing frame library")
            exports = exports & {"@frames." + n for _, k, n in facts([path], "stock") if k == "export"}
        allowed[campaign].update(exports)
    return allowed


def unique_scripts(scripts):
    """Reject ambiguous native lookups even with distinct Lua import paths."""
    leaves = {}
    for script in scripts:
        other = leaves.setdefault(script.name.casefold(), script)
        require(other == script, f"{script}: ambiguous Lua filename, also {other}")


def _is_ai_entry_ref(path, ai_entries, kind, name):
    spec = ai_entries.get(path)
    if spec is None:
        return False
    reads, writes = spec
    return name in (writes if kind == "write" else reads)


SETUP_UI_WRITES = {"Lazy", "Load_User_UI_File", "SaveLoad_Init", "Main_NoLoad", "Main_Load", "Main_Common", "Main"}
SETUP_UI_READS = {
    "Lazy",
    "loadfile",
    "ScriptRootPath",
    "PG.IsLoad",
    "Main_NoLoad",
    "Main_Load",
    "Main_Common",
}
MODSETTINGS_UI_COMMON_READS = {
    "Register_GUI_Event_Signal",
    "Client_Start_SFX_Event_2D",
}
MODSETTINGS_UI_WRITES = {"ModSettings", "ModSettings._store", "ModSettingsPending"}
MODSETTINGS_UI_READS = {
    "ModSettings",
    "ModSettings._store",
    "ModSettingsPending",
    "PGGame",
    "PGGame.Register_Network_Message_Handler",
    "PGGame.Server_Send_Network_Message",
}
MODSETTINGS_DLL_UI_READS = {
    "GUI_Construct_Dialog_Params",
    "GUI_Display_Dialog_Box",
}
MODSETTINGS_STAR_UI_READS = {"PGGame"}
MODSETTINGS_STORE_READS = {
    "TGWV2",
    "TGWV2.Settings_Read",
    "TGWV2.Settings_Write",
    "TGWV2.DLL_State_Read",
    "TGWV2.DLL_List_Write",
    "TGWV2.Request_Restart",
    "TGWV2.Core_Reset_Crash_Stop",
    "TGWV2.Mod_Call",
}
MODSETTINGS_SRV_WRITES = {
    "ModSettingsServer",
    "ModSettingsServer.mods",
    "ModSettingsServer.values",
    "ModSettingsServer.order",
    "ModSettingsServer.handler_id",
    "ModSettingsServer.dispatch_seq",
    "ModSettingsServer.last_change",
    "ModSettingsServer.vm_claim_tag",
    "ModSettingsServer.vm_claim_seq",
    "ModSettingsServer.meta",
}
MODSETTINGS_SRV_READS = {
    "ModSettingsServer",
    "ModSettingsServer.mods",
    "ModSettingsServer.values",
    "ModSettingsServer.order",
    "ModSettingsServer.handler_id",
    "ModSettingsServer.dispatch_seq",
    "ModSettingsServer.last_change",
    "ModSettingsServer.vm_claim_tag",
    "ModSettingsServer.vm_claim_seq",
    "ModSettingsServer.meta",
    "PGGame",
    "PGGame.Register_Network_Message_Handler",
    "PGGame.Client_Send_Network_Message",
}
MODSETTINGS_MAP_RELAY_READS = {
    "PGServer",
    "PGServer.Send_AI_Function_Call",
}
MODSETTINGS_AI_CHEATS_READS = {
    "Misc",
    "Misc.GetDifficulty",
    "PGGame",
    "PGGame.Get_Object_Attribute_Value",
    "PGGame.Get_Player_Currency",
    "PGServer",
    "PGServer.Set_Object_Attribute",
    "PGServer.Create_EffectApplicationStruct",
    "PGServer.Activate_Effect_Generator",
    "PGServer.Deactivate_Effect_Generator",
    "PGServer.Modify_Player_Currency",
}


def _is_modsettings_ref(mod, path, kind, name):
    lua = mod / package.LUA
    rules = {
        str(lua / "SetupEmptyUI.lua"): (SETUP_UI_WRITES, SETUP_UI_READS),
        str(lua / "UI/V2_UiCommon.lua"): ((), MODSETTINGS_UI_COMMON_READS),
        str(lua / "UI/V2_ModSettingsUI.lua"): (MODSETTINGS_UI_WRITES, MODSETTINGS_UI_READS),
        str(lua / "UI/V2_DllModsUI.lua"): ((), MODSETTINGS_DLL_UI_READS),
        str(lua / "UI/V2_StarRecoveryUI.lua"): ((), MODSETTINGS_STAR_UI_READS),
        str(lua / "ModSettings/ModStore.lua"): ((), MODSETTINGS_STORE_READS),
        str(lua / "ModSettings/Server.lua"): (MODSETTINGS_SRV_WRITES, MODSETTINGS_SRV_READS),
        str(lua / "ModSettings/AICheatsBridge.lua"): ((), MODSETTINGS_AI_CHEATS_READS),
        str(lua / "ModSettings/MapRelay.lua"): ((), MODSETTINGS_MAP_RELAY_READS),
    }
    pair = rules.get(path)
    return pair is not None and name in pair[0 if kind == "write" else 1]


def _extra_local_calls(mod, calls):
    lua = mod / package.LUA
    return {
        str(lua / "MapScripts/V2_Handover.lua"): calls | HANDOVER_CALLS,
        str(lua / "MapScripts/V2_Bread.lua"): calls | BREAD_CALLS | {"PGGame.Get_Campaign_Custom_Difficulty_Endless"},
        str(lua / "MapScripts/V2_Guided_German.lua"): calls | {"PGGame.Get_Campaign_Custom_Difficulty_Endless"},
        str(lua / "MapScripts/V2_Joints.lua"): calls | JOINT_CALLS,
        str(lua / "MapScripts/V2_FirstField.lua"): calls | FIELD_CALLS,
        str(lua / "MapScripts/V2_FieldPost.lua"): calls
        | {"PGGame.Register_Network_Message_Handler", "PGGame.Client_Send_Network_Message"},
        str(lua / "MapScripts/V2_MarchOrders.lua"): calls
        | {
            "PGGame.Get_Object_By_ID",
            "PGGame.Get_Object_Classification",
            "PGGame.Get_Player_Currency",
            "PGGame.Get_Player_Supply",
            "PGGame.Collect_Objects_In_Range_Of_Point",
            "PGGame.Get_Capture_Point_Owning_Team",
            "PGGame.Get_Object_Name",
            "PGGame.Get_Terrain_Region_Bits_At_Location",
            "PGGame.Get_Terrain_Region_Name",
            "PGGame.Collect_Objects_By_Type",
            "PGGame.Get_Nearest_Passable_Point",
            "PGGame.Get_Trench_Occupation",
            "PGGame.Get_Trench_Max_Occupation",
            "PGGame.Is_Object_State_String_Valid",
            "PGServer.Request_Create_Structure",
            "PGServer.Set_Capture_Point_Owning_Team",
            "PGServer.Set_Object_Attribute",
            "PGServer.Remove_Object_State",
            "PGServer.Add_Object_State",
            "PGServer.Set_Owner_Player",
            "PGServer.Order_Company_Garrison_Trench",
            "PGServer.Order_Company_With_Target_Position",
            "PGServer.Send_AI_Function_Call",
            "PGServer.Get_Current_Defender_Strategic_Region",
            "PGServer.Get_Current_Front_Age",
            "PGServer.Get_Current_Front_Battle_Count",
            "Get_Is_Campaign",
            "Get_Instance_Name",
            "Is_Player_Human",
            "Is_Timer_Active",
            "Register_Object_Signal",
            "Unregister_Object_Signal",
            "Misc.StartTacticalStrategicGameEvent",
            "Misc.GiveTacticalSupply",
        },
        str(lua / "MapScripts/V2_Craters.lua"): calls | CRATER_CALLS,
        str(lua / "MapScripts/V2_Ground_Frost.lua"): calls
        | {
            "PGGame.Get_Is_Campaign",
            "PGGame.Is_Player_Human",
            "PGGame.Get_Environment_Player",
            "PGGame.Is_Object_In_State",
            "PGGame.Get_Object_ID",
            "PGGame.Is_Object_Valid",
            "PGServer.Add_Object_State",
        },
        str(lua / "MapScripts/V2_Upkeep.lua"): calls
        | {
            "PGGame.Get_Player_Faction",
            "PGGame.Get_Campaign_Date_Year",
            "PGGame.Get_Campaign_Date_Month",
            "PGGame.Get_Player_Currency",
            "PGGame.Get_Player_Strategic_Currency",
            "PGGame.Is_Player_Human",
            "PGGame.Get_Object_ID",
            "PGGame.Is_Object_Valid",
            "PGGame.Get_Object_Type_Name",
            "PGGame.Get_Object_Owner_Player",
            "PGGame.Get_Environment_Player",
            "PGGame.Create_ObjectSet",
            "PGGame.ObjectSet_Values",
            "PGGame.Collect_Objects_By_Classification",
            "PGServer.Modify_Player_Currency",
            "PGServer.Server_Register_Strategic_Event_Closed",
            "PGServer.Server_Register_Strategic_Event_Popped_Up",
        },
        str(lua / "MapScripts/V2_Commission.lua"): calls
        | {
            "PGServer.Add_Strategic_Region_Effect",
            "PGServer.Remove_Strategic_Region_Effect",
        },
        str(lua / "AI/V2_BestAI_Tactical.lua"): calls | AI_TACTICAL_CALLS,
        str(lua / "AI/V2_BestAI_Strategic.lua"): calls | AI_STRATEGIC_CALLS,
        str(lua / "AI/Commander/V2_BattleCmd_Entry.lua"): calls | AI_BATTLECMD_CALLS,
        str(lua / "ModSettings/AICheatsBridge.lua"): calls
        | {
            "Misc.GetDifficulty",
            "PGGame.Get_Object_Attribute_Value",
            "PGGame.Get_Player_Currency",
            "PGServer.Set_Object_Attribute",
            "PGServer.Create_EffectApplicationStruct",
            "PGServer.Activate_Effect_Generator",
            "PGServer.Deactivate_Effect_Generator",
            "PGServer.Modify_Player_Currency",
        },
        str(lua / "ModSettings/MapRelay.lua"): calls | {"PGServer.Send_AI_Function_Call"},
    }


def check_lua(mod, stock, manual):
    """Verify engine references and count distinct API symbols in mod Lua."""
    calls, fields = documented(stock, manual)
    scripts = files(mod, ".lua")
    unique_scripts(scripts)
    rows = facts(scripts, "mod")
    callbacks = imports(mod, scripts, rows, stock)
    ai_entries = {
        str(mod / package.LUA / "AI/V2_BestAI_Tactical.lua"): (AI_TACTICAL_READS, AI_TACTICAL_WRITES),
        str(mod / package.LUA / "AI/V2_BestAI_Strategic.lua"): (AI_STRATEGIC_READS, AI_STRATEGIC_WRITES),
        str(mod / package.LUA / "AI/Commander/V2_BattleCmd_Entry.lua"): (AI_BATTLECMD_READS, AI_BATTLECMD_WRITES),
    }
    craters = mod / package.LUA / "MapScripts/V2_Craters.lua"
    if craters in scripts or mod / package.LUA / "V2/Mechanics/cratersData.lua" in scripts:
        _check_craters(rows, stock)
    local_calls = _extra_local_calls(mod, calls) if stock is None else {}
    own = {
        (loc.rsplit(":", 1)[0], name)
        for loc, kind, name in rows
        if kind == "write" and name.startswith("V2_") and "." not in name
    }
    observers = _observer_calls(mod, stock, rows)
    checked = set()
    for loc, kind, name in rows:
        if kind in {"import", "crater", "library"}:
            continue
        path = loc.rsplit(":", 1)[0]
        root = name.partition(".")[0]
        if root in {"PG_Import", "V2Engine", "@frames", "@lazy"}:
            require(kind != "write" and name in observers.get(path, ()), f"{loc}: undocumented Lua {kind} {name}")
            checked.add(name)
            continue
        if root == "require":
            require(kind in {"alias", "call"} and name == root, f"{loc}: unresolved require use {name}")
        if root in BUILTINS or (path, name) in callbacks or (path, root) in own:
            continue
        if root in MAP_DATA and kind != "call":
            continue
        if kind in {"alias", "type"} and name in LIBRARIES.values():
            continue
        if kind == "write" and name == "Misc":
            continue
        if _is_ai_entry_ref(path, ai_entries, kind, name) or _is_modsettings_ref(mod, path, kind, name):
            checked.add(name)
            continue
        require(kind != "write" or name.startswith("Misc."), f"{loc}: unexpected API write {name}")
        if kind not in {"call", "write"} and name in fields:
            continue
        require(name in local_calls.get(path, calls), f"{loc}: undocumented Lua {kind} {name}")
        checked.add(name)
    return len(checked)


def check_adapters(mod, folder, stock, manual):
    """Check private scripts at their destination paths without admitting them to the ordinary mod."""
    root = mod / package.LUA
    scripts = {p.relative_to(root).as_posix(): p.read_bytes() for p in files(root, ".lua")}
    for p in files(folder, ".lua"):
        path = "MapScripts/" + p.name
        require(path not in scripts and not p.is_symlink(), f"{p}: invalid private adapter")
        scripts[path] = p.read_bytes()
    with tempfile.TemporaryDirectory() as tmp:
        target = Path(tmp) / "private"
        package.stage(target, {package.LUA + k: v for k, v in scripts.items()})
        return check_lua(target, stock, manual)


def main():
    """Check the mod using private inputs unless explicitly running project-only CI."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project-only", action="store_true")
    parser.add_argument("--stock", type=Path)
    parser.add_argument("--manual", type=Path)
    args = parser.parse_args()
    if args.project_only and (args.stock or args.manual):
        parser.error("cannot combine private inputs with --project-only")
    stock = manual = None
    if not args.project_only:
        stock = args.stock or Path("work/game/ModTools/src")
        manual = args.manual or Path("work/web/manual.txt")
    try:
        refs = check_xml(Path("mod"), stock)
        apis = check_lua(Path("mod"), stock, manual)
        joined = check_adapters(Path("mod"), Path("tools/lua/return"), stock, manual)
    except (ValueError, OSError, csv.Error) as exc:
        parser.error(str(exc))
    mode = "project contracts only" if args.project_only else "private inputs"
    print(f"game data ({mode}): {refs} XML references, {apis} Lua API symbols, {joined} with pilot")


if __name__ == "__main__":
    main()
