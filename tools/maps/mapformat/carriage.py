"""Rehearse a terminal map edit in the private Skirmish sample, never a daily."""

import os
import stat
from xml.etree import ElementTree as ET

from tools.maps import mapio
from tools.twwf import package
from tools.twwf.validation import require

from . import quartet, reopen

LABELS = 6
STEM = reopen.STEM
INSTANCES = 'Data/XML/' + STEM + '_Instances.xml'
STOCK = {
    'Data/Art/Textures/SRGB/PUB_20x25_MAP_01_00.tga': 'c9a68d726517fbe8165815df32317a2c44c2b48e9f0726673b60c06de235cc60',
    'Data/XML/ModConfig.xml': '5c832de6f30729dea57469cd34acb9ea5ba0e793b6e7787d7207bca5d897cdb2',
    'Data/XML/PUB_20x25_MAP_01_00_Instances.xml': 'ab717ed411d19d2d3245fec55b69eb5766d0c8d5dbeca8450cf7d5793f5aefd2',
    'Data/luaversions/current/lua/MapScripts/PUB_20x25_MAP_01_00.lua': 'f0d6704f32cce2cd7da8f97898840432f6f2fd6d2e314c69aa58023e7b5f175b',
    'Data/luaversions/current/lua/TrenchTemplates/PUB_20x25_MAP_01_00_TMP_NORTH_000.lua': '5c701e4c32306d369633941e23b04053087f74835a01bce853d01486fc1f6408',
    'Data/luaversions/current/lua/TrenchTemplates/PUB_20x25_MAP_01_00_TMP_NORTH_000_PLAYER.lua': '5c701e4c32306d369633941e23b04053087f74835a01bce853d01486fc1f6408',
    'Data/luaversions/current/lua/TrenchTemplates/PUB_20x25_MAP_01_00_TMP_SOUTH_000.lua': '3e027eed8f58e77a18ca8cee0d3c53c79ba97b2e5bf70d16da3c04c027f4eb61',
    'Data/luaversions/current/lua/TrenchTemplates/PUB_20x25_MAP_01_00_TMP_SOUTH_000_PLAYER.lua': '3e027eed8f58e77a18ca8cee0d3c53c79ba97b2e5bf70d16da3c04c027f4eb61',
}


def source(folder, pins):
    """Read only a closed list of local, independently authenticated sample members."""
    files = {}
    for name, pin in pins.items():
        path = folder / name
        require(folder.is_absolute() and path.resolve(strict=True) == path and path.stat().st_uid == os.getuid() and stat.S_ISREG(path.lstat().st_mode) and path.stat().st_nlink == 1, 'unsafe sample member')
        data = path.read_bytes()
        require(package.digest(data) == pin, 'sample drift: ' + name)
        files[name] = data
    return files


def labels(xml):
    """Keep date selection and filenames intact, but label the map at every date."""
    xml = ET.fromstring(xml)
    base = xml.find('Instance')
    require(base is not None and base.get('Name') == STEM and base.findtext('PassabilityFilePrefix').strip() == STEM + '_SHARED', 'unexpected pathing binding')
    strings = {}
    for instance, era in zip(xml, ('Clean', 'Damaged', 'Scarred'), strict=True):
        strings[instance.findtext('LocationNameTextID').strip()] = 'V2 TEST FOUR LAYERS'
        strings[instance.findtext('LocationDescriptionTextID').strip()] = era + ' / Private terminal map test.'
    require(len(strings) == LABELS, 'incomplete sample labels')
    return package.english_table(strings)


def card():
    """No stock localized manager aliases or original sample thumbnail."""
    info = ET.Element('GreatWarMods')
    mod = ET.SubElement(info, 'ModInfo')
    for tag, value in dict(Name='V2_TEST Layers',Description='TEST ONLY. Four edits to the Petroglyph skirmish sample.',Author='V2 TEST',VersionLow='1',VersionHigh='0',ModTypeText='TEXT_MOD_MANAGER_MOD_TYPE_SKIRMISH').items():
        ET.SubElement(mod, tag).text = value
    image, _, caption = package.manager_frame()
    caption(80,330,92,'TEST ONLY','#e9bc75')
    caption(80,470,56,'FOUR LAYERS   /   SAMPLE')
    return {package.META:package.xml_bytes(info),'TheGreatWar_Mod.jpg':package.manager_jpeg(image)}


def files(game):
    """Bind changed CTRL and SHARED navigation; do not add or alter a Lua statement."""
    mapio.private(game, exact=True)
    folder = game / 'SampleMods/SkirmishTestMap'
    data = source(folder, STOCK)
    prefix = mapio.MODEL["files"]["sample"]
    for name, body in reopen.marker(game,"shared").items():
        require(name.startswith(prefix), "wrong overlay stem")
        data[mapio.asset(STEM+name.removeprefix(prefix))] = body
    data[package.CSV] = labels(data[INSTANCES])
    return data | card()


def check(root):
    """Authenticate the installed names and independently recheck both signed zeros."""
    pins = reopen.pins("shared",edited=True)
    layers = {s:mapio.asset(STEM+s) for s in pins}
    data = source(root,STOCK | {layers[s]:pin for s,pin in pins.items()})
    quartet.verify("shared", {s:data[layers[s]] for s in quartet.pins("shared")})
    require(package.readback(root)==data | {package.CSV:labels(data[INSTANCES])} | card(), "wrong layer package")
