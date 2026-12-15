#!/usr/bin/env python3
"""Private V2 contract check. Execute trusted project + local game Lua, not a sandbox."""
import csv
import ctypes as c
import os
from pathlib import Path
import xml.etree.ElementTree as xml

os.chdir(Path(__file__).resolve().parents[2])
assert __debug__, 'Assertions must be enabled'
mod = Path('mod/Data')
source = Path('work/game/ModTools/src')
assert xml.parse('mod/TheGreatWar_Mod.xml').findtext('ModInfo/Name') == 'The Great War V2'
with (mod / 'Text/V2.csv').open(encoding='utf-16', newline='') as f:
    header, *rows = csv.reader(f)
assert len(header) == 23 and all(len(r) == len(header) and r[3] for r in rows)
tags = {r[0] for r in rows}
assert len(tags) == len(rows)
base = xml.parse(source / 'xml/Instances.xml')
instances = {i.get('Name').upper(): i for i in base.findall('Instance')}
config = xml.parse(mod / 'XML/ModConfig.xml')
linked = config.findall('ModConfig/AdditionalInstancesXMLFiles/Entry')
assert linked
for entry in linked:
    for i in xml.parse(mod / 'XML' / entry.text).findall('Instance'):
        name = i.get('Name').upper()
        assert name not in instances and i.get('Variant').upper() in instances
        assert i.findtext('IsMultiplayerMap') == 'false'
        instances[name] = i
        for field in ['LocationNameTextID', 'LocationDescriptionTextID']:
            assert i.findtext(field) in tags
        script = i.findtext('LuaMapScriptName').replace('\\', '/')
        assert (mod / 'luaversions/current' / script).is_file(), script
for key, terrain, period in [('BELLEAU', '04', '_1917'), ('CAMBRAI', '05', '_1918')]:
    b = instances['V2_' + key]
    for field in ['MapFileName', 'ServerObjectFileName', 'ArtServerObjectFileName',
                  'PassabilityFilePrefix', 'PreviewLoadingTextureName']:
        original = [instances['FAR_20X22_MAP_' + terrain + suffix] for suffix in (period, '')]
        assert b.findtext(field) == next(i.findtext(field).strip() for i in original if i.find(field) is not None)

# Use the distro LuaJIT runtime without requiring an interpreter executable or headers.
lib = c.CDLL('libluajit-5.1.so.2')
lib.luaL_newstate.restype = c.c_void_p
vm = c.c_void_p(lib.luaL_newstate())
if not vm: raise MemoryError()
try:
    lib.luaL_openlibs(vm)
    if lib.luaL_loadfile(vm, b'tools/lua/replay.lua') or lib.lua_pcall(vm, 0, 0, 0):
        lib.lua_tolstring.restype = c.c_char_p
        raise SystemExit(lib.lua_tolstring(vm, -1, None).decode(errors='replace'))
finally:
    lib.lua_close(vm)
