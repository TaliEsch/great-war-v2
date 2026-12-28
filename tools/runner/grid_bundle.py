"""Validate one reviewed skirmish ZIP and its live Held Ground loader together, before staging."""

import io
import re
import zipfile

from tools.runner.bridge_baseline import (
    BRIDGE_ENTRY,
    BRIDGE_FIELDS,
    BRIDGE_MODULES,
    NEUTRAL_TABLE,
    bridge_directory,
    bridge_names,
    bridge_order,
    bridge_read,
    bridge_spec,
)
from tools.runner.guard_files import digest, regular, require

GRID_MOD = "V2_TEST"
GRID_LIMIT = 256 << 20
GRID_MEMBER = 64 << 20
GRID_META = {"SHA256SUMS", "REVISION.txt", "INSTALL.md"}
GRID_SPEC = "client_held_ground.spec"
GRID_LIBRARY = "TGWV2_ClientHeldGround.dll"
GRID_FILES = (
    "V2_TEST/Data/Art/Maps/Passability/V2_BELLICOURT_00_ALLIED_CTRL.cpd",
    "V2_TEST/Data/Art/Maps/Passability/V2_BELLICOURT_00_ALLIED_CTRL.gpd",
    "V2_TEST/Data/Art/Maps/Passability/V2_BELLICOURT_00_SHARED.cpd",
    "V2_TEST/Data/Art/Maps/Passability/V2_BELLICOURT_00_SHARED.gpd",
    "V2_TEST/Data/Art/Maps/ServerObjects/V2_BELLICOURT_00_ALLIED_CTRL.sob",
    "V2_TEST/Data/Art/Maps/ServerObjects/V2_BELLICOURT_00_SHARED.sob",
    "V2_TEST/Data/Art/Maps/V2_BELLICOURT_00.ted",
    "V2_TEST/Data/Art/Textures/SRGB/V2_BELLICOURT_00.tga",
    "V2_TEST/Data/Text/V2.csv",
    "V2_TEST/Data/XML/ModConfig.xml",
    "V2_TEST/Data/XML/V2_Fields.xml",
    "V2_TEST/Data/XML/V2_HeldGroundState.xml",
    "V2_TEST/Data/luaversions/current/lua/MapScripts/V2_BELLICOURT_00.lua",
    "V2_TEST/Data/luaversions/current/lua/MapScripts/V2_TESTBellicourtGrid.lua",
    "V2_TEST/Data/luaversions/current/lua/TrenchTemplates/V2_BELLICOURT_00_TMP_NORTH_000.lua",
    "V2_TEST/Data/luaversions/current/lua/TrenchTemplates/V2_BELLICOURT_00_TMP_NORTH_000_PLAYER.lua",
    "V2_TEST/Data/luaversions/current/lua/TrenchTemplates/V2_BELLICOURT_00_TMP_SOUTH_000.lua",
    "V2_TEST/Data/luaversions/current/lua/TrenchTemplates/V2_BELLICOURT_00_TMP_SOUTH_000_PLAYER.lua",
    "V2_TEST/TheGreatWar_Mod.jpg",
    "V2_TEST/TheGreatWar_Mod.xml",
)


def grid_order(server):
    return (*bridge_order(server), f"{BRIDGE_MODULES}/{GRID_LIBRARY}", f"{BRIDGE_MODULES}/{GRID_SPEC}")


def grid_fields():
    fields = {name: dict(values) for name, values in BRIDGE_FIELDS.items()}
    fields[GRID_SPEC] = {"schema": "1", "log_only": "0"}
    fields["client_host.spec"]["enable_held_ground"] = "1"
    for values in fields.values():
        if "log_only" in values:
            values["log_only"] = "0"
    return fields


def grid_pin(run, archive, hashes):
    require(re.fullmatch(r"P[1-9][0-9]*[a-z]?", run) and re.fullmatch("[0-9a-f]{64}", archive))
    return (f"{run} {archive}\n" + "".join(f"{sha}  {path}\n" for path, sha in hashes.items())).encode("ascii")


def grid_loader(root, server, run, archive, approved):
    order = grid_order(server)
    bridge_directory(root, {BRIDGE_MODULES, BRIDGE_ENTRY, "pin"})
    bridge_directory(root / BRIDGE_MODULES, bridge_names(order))
    payload = {path: bridge_read(root / path) for path in order}
    require(all(data.startswith(b"MZ") for path, data in payload.items() if path.endswith(".dll")))
    require(digest(payload[f"{BRIDGE_MODULES}/step2.maps"]) == NEUTRAL_TABLE)
    for name, values in grid_fields().items():
        bridge_spec(payload[f"{BRIDGE_MODULES}/{name}"], values)
    pin = bridge_read(root / "pin", 0o400)
    require(digest(pin) == approved and pin == grid_pin(run, archive, {k: digest(v) for k, v in payload.items()}))
    return payload


def grid_unpack(raw):
    # Read only the already hashed bytes. No reopen and no extraction of archive-chosen paths.
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        infos = archive.infolist()
        names = [item.filename for item in infos]
        require(names == sorted((*GRID_FILES, *GRID_META)))
        require(sum(info.file_size for info in infos) <= GRID_LIMIT)
        for item in infos:
            require(item.filename == item.orig_filename and item.external_attr == 0o100600 << 16)
            require(item.file_size <= GRID_MEMBER and not item.is_dir())
        parts = {name: archive.read(name) for name in names}
    manifest = parts.pop("SHA256SUMS")
    require(manifest == "".join(f"{digest(v)}  {k}\n" for k, v in parts.items()).encode("ascii"))
    require(re.fullmatch(rb"[0-9a-f]{40}\n", parts["REVISION.txt"]))
    require(f"{GRID_MOD}/Data/XML/ModConfig.xml" in parts)
    require(b"V2_TEST " in parts[f"{GRID_MOD}/TheGreatWar_Mod.xml"])
    return {k: v for k, v in parts.items() if k not in GRID_META}


def grid_archive(path, approved):
    require(path.resolve(strict=True) == path)
    raw = regular(path, GRID_LIMIT)
    require(digest(raw) == approved)
    return grid_unpack(raw)


def grid_mod_tree(folder, hashes):
    """Compare every child, including empty directories; never walk a link."""
    require(sorted(hashes) == list(GRID_FILES))
    pending = [(folder, GRID_MOD)]
    while pending:
        root, name = pending.pop()
        leaves = {path[len(name) + 1 :].split("/")[0] for path in hashes if path.startswith(name + "/")}
        bridge_directory(root, leaves)
        for leaf in leaves:
            child = f"{name}/{leaf}"
            if child in hashes:
                require(digest(regular(root / leaf, GRID_MEMBER)) == hashes[child])
            else:
                pending.append((root / leaf, child))
