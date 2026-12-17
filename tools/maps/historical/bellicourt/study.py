"""Check the overlay against local read-only XML and Lua sources. No engine loading."""

import re
import xml.etree.ElementTree as ET

from . import field, stage
from .field import require

HISTORIC_COUNT = 7
START_LAYERS = 2
SHIPPED_COUNT = 6
OBSERVER_TYPES = 7


STUDY = stage.PRIVATE / "study"
SRC = "ModTools/src/"
SAMPLE = "SampleMods/HistoricVimyRidge/Data/"


def read(name):
    path = STUDY / name
    require(
        path.resolve(strict=True) == path
        and path.is_file()
        and path.stat().st_nlink == 1
        and not path.stat().st_mode & 0o222,
        "need read-only study file: " + name,
    )
    return path.read_text(encoding="utf-8-sig")


def main():
    with stage.directory(STUDY):
        require(not STUDY.stat().st_mode & 0o077, "private study only")
    sources = {n: (stage.HERE / n).read_bytes() for n in (stage.FRAGMENT, stage.FIELD, stage.LIST, stage.SCRIPT)}
    stage.registration(sources)
    official = ET.fromstring(read(SAMPLE + "XML/ModConfig.xml"))[0]
    extra = ET.fromstring(sources[stage.FRAGMENT])[0]
    for group in extra:
        require(official.find(group.tag + "/Entry") is not None, "unsupported additional list")
    sample = ET.fromstring(read(SAMPLE + "XML/" + official.findtext("AdditionalInstancesXMLFiles/Entry").strip()))[0]
    sample_list = ET.fromstring(
        read(SAMPLE + "XML/" + official.findtext("AdditionalGameConstantsXMLFiles/Entry").strip())
    )[0][0]
    listing = ET.fromstring(sources[stage.LIST])[0][0]
    require(
        sample.get("Variant") == stage.BASE
        and sample_list.tag == listing.tag
        and sample_list.attrib == listing.attrib
        and [n.tag for n in sample_list[0]] == [n.tag for n in listing[0]],
        "sample entry schema changed",
    )
    instances = ET.fromstring(read(SRC + "xml/Instances.xml"))
    base = instances.find(f'Instance[@Name="{stage.BASE}"]')
    ancestor = instances.find('Instance[@Name="Base_SimpleRTS_Instance"]')
    flags = dict(
        IgnoreSkirmishSettings="true",
        IsHistoricMap="true",
        IsMultiplayerMap="false",
        IsSkirmishMap="false",
        IsPvE="true",
        MaxPlayers="2",
        AIPlayersStartDisabled="false",
        InitialGamePhase="Game_Phase_Tactical_Pre_Battle_Init",
    )
    require(
        base.get("Variant") == ancestor.get("Name") and all(base.findtext(k).strip() == v for k, v in flags.items()),
        "historical inheritance changed",
    )
    require(
        ancestor.findtext("LuaMapClientScriptName").strip() == r"lua\SetupEmptyClient.lua"
        and read(SRC + "lua/lua/SetupEmptyClient.lua"),
        "client script",
    )
    regions = {e.text.strip() for e in base.findall("RegionEffectGenerators/Entry/Name")}
    require(set(field.REGIONS) <= regions, "missing region effects")
    historic = {n.get("Name"): n for n in instances.findall(f'Instance[@Variant="{stage.BASE}"]')}
    require(
        len(historic) == HISTORIC_COUNT
        and all(
            len(n.findall("StartMarkerTypes/Entry/StartingObjectsSOB")) == START_LAYERS
            and all(e.text.strip() for e in n.findall("StartMarkerTypes/Entry/StartingObjectsSOB"))
            for n in [*historic.values(), sample]
        ),
        "review marker-only risk again",
    )
    shipped = ET.fromstring(read(SRC + "xml/GameConstants.xml")).findall("GameConstantsClass/HistoricBattlesData/entry")
    menu = {n.findtext("InstanceName").strip(): n for n in shipped}
    require(
        len(shipped) == len(menu) == SHIPPED_COUNT
        and menu.keys() <= historic.keys()
        and all(
            historic[n].find("TacticalSkirmishMPStartingPlayerStatesByFaction") is not None
            and historic[n].findtext("LuaMapScriptName")
            for n in menu
        ),
        "listed loadout baseline",
    )
    require(
        stage.INSTANCE not in {n.get("Name", "").upper() for n in instances}
        and listing[0].findtext("ListEntryYearTextID") in {n.findtext("ListEntryYearTextID").strip() for n in shipped},
        "name collision or unrecognised year",
    )
    verdun = "FAR_HSTY_1916_Battle_Verdun"
    mission = ET.fromstring(sources[stage.FIELD])[0]
    for ours, theirs in zip(mission.find("StartMarkerTypes"), historic[verdun].find("StartMarkerTypes"), strict=True):
        for path in ("Names/Entry", "Faction", "TeamID", "AI", "AIName"):
            require(ours.findtext(path, "") == theirs.findtext(path, "").strip(), "seat mismatch " + path)
    for path in (
        "ListEntryFactionIconName",
        "PlayerFaction",
        "FactionNameTextID",
        "FactionTintColor/R",
        "FactionTintColor/G",
        "FactionTintColor/B",
        "FactionLogoBigBackgroundImage",
        "FactionLogoObjectivesIconImage",
        "ObjectivesHeaderTextID",
        "ObjectivesData/entry/IconQuadName",
    ):
        require(listing[0].findtext(path) == menu[verdun].findtext(path).strip(), "Central UI mismatch " + path)
    types = {}
    for name in (
        "Misc/Markers",
        "Misc/Reinforcement_Marker_Objects",
        "Prototype_Test/Trench_HQ_Triangle",
        "Structures/Capturable/Capturable_Strategic_Location_Marker",
    ):
        doc = ET.fromstring(read(SRC + "xml/Objects/" + name + ".xml"))
        types.update({n.get("Name").upper(): n for n in doc.findall("ObjectTypeClass")})
    script = sources[stage.SCRIPT].decode()
    kinds = {match[2] for match in re.finditer(r"""\{\s*(['"])(\w+)\1\s*,\s*\d+""", script)}
    require(len(kinds) == OBSERVER_TYPES and kinds <= types.keys(), "unknown observer type")
    for idx, faction in ((7, "Faction1"), (14, "Faction2"), (17, "Faction2")):
        obj = types[field.ROLES[field.CTRL][idx][0][:-4]]
        require(obj.findtext(".//StartingFactionOverrideType") == faction, "override changed")
    public = set()
    for lib in (
        "Libs/PGGame",
        "Libs/PGGame/ObjectManipulation",
        "Libs/PGGame/Players",
        "Libs/PGGame/TerrainRegions",
        "Utils/GameSignals",
    ):
        body = read(SRC + "lua/pglua/" + lib + ".lua")
        public.update(re.findall(r'^\s*,?\s*"(\w+)"\s*$', body.split("local lib = {")[-1], re.M))
    calls = set(re.findall(r"\bgame\.(\w+)", script))
    require(calls <= public, "not public: " + str(calls - public))
    print(
        f"BLOCKED: {len(historic)} historical variants, {len(menu)} listed, 2 start SOBs each; "
        f"{len(kinds)} types, {len(calls)} public Lua symbols; sample append and Central seat matched"
    )


if __name__ == "__main__":
    main()
