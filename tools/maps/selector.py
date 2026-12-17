"""Offline skirmish preview checks and campaign forecast CLI."""

import argparse
import csv
import struct
from dataclasses import dataclass
from datetime import date
from hashlib import sha256
from importlib import import_module
from io import BytesIO
from pathlib import Path
from xml.etree import ElementTree as ET

from PIL import Image

ARCHIVE_MAGIC = 0xFFFFFFFF
FILE_LIMIT = 10000
TEXT_COLUMNS = 23


def names(path):
    """Plain name table only; never read entry data or attempt encrypted formats."""
    with path.open("rb") as f:
        magic, _, offset, count, files, size = struct.unpack("<6I", f.read(24))
        if not (
            magic == ARCHIVE_MAGIC
            and 0 < count == files < FILE_LIMIT
            and count * 2 < size < 2**20
            and 24 + size < offset
        ):
            raise ValueError(f"Not a supported plaintext index: {path.name}")
        table = f.read(size)
    found = set()
    cursor = 0
    for _ in range(count):
        (length,) = struct.unpack_from("<H", table, cursor)
        cursor += 2
        found.add(table[cursor : cursor + length].decode("ascii").upper())
        cursor += length
    assert cursor == size == len(table) and len(found) == count
    return found


def card(folder):
    with Image.open(folder / "TheGreatWar_Mod.jpg") as im:
        im.load()
        return im.format, im.mode, im.size, bool(im.info.get("progressive"))


def text(path):
    with path.open("rb") as f:
        assert f.read(2) == b"\xff\xfe"
    with path.open(encoding="utf-16", newline="") as f:
        return list(csv.reader(f, strict=True))


# These match the *decoded* north-up RGBAs inspected against the reopened
# fields. A receipt for a new combination also needs separate image review.
# This does not approve either checkpoint for registration.
LOOKS = {
    ("V2_BELLICOURT_00", "46c23f83e79385a56d23bb57215adbfb6f6f265ac1756d021c37ba3191b56aca"): {
        None: "680ff5c2728a424d55763000ed6439086064fd5058bf83cd799af1f3b13baa1f"
    },
    ("V2_BELLICOURT_00", "25c42fef6fd4ea89d084f85a733f6c5b7b553300a5b9bfea32de8af59ca5959f"): {
        None: "d3c9b433e02a82d74f3d0a53c54d01281c82952d4b06aadb390b23c82361ab92"
    },
    ("V2_WAIST_00", "75712e5f5d01a26f366beef88199c51994d0f6b39593ce7b248d406e5d569aa5"): {
        True: "5082ea87aed233d0ecaf439ae3b6e5ae45951689e32075dd07075990be560513"
    },
    ("V2_BOURLON_01", "bcfeb6dc99c33165b1c193ad4b4f6f8c8499404c0c3cea05a3dbde8aa48f50ed"): {
        True: "4dd66690c499862145defd70ca47029194c62f62bfff1f48e3ac5da4d99e5efa"
    },
}


def minimap(stem, terrain, picture, sparse):
    # Match the official sample's uncompressed 32-bit 1024² TGA header,
    # including horizontal and vertical orientation, *before* decoding.
    if picture[:18] != bytes.fromhex("000002000000000000000000000400042008"):
        raise ValueError("wrong minimap format")
    with Image.open(BytesIO(picture)) as im:
        if im.format != "TGA" or im.mode != "RGBA" or im.getchannel("A").getextrema() != (255, 255):
            raise ValueError("transparent minimap")
        pixels = sha256(im.tobytes()).hexdigest()
    if pixels != LOOKS.get((stem, sha256(terrain).hexdigest()), {}).get(sparse):
        raise ValueError("unreviewed terrain/minimap pair")


@dataclass(frozen=True, slots=True, kw_only=True)
class Selection:
    crossing: bool = False
    solo: bool = False
    wood: str | None = None
    integration: bool = False
    sparse: bool | None = None
    pair: bool = False
    front: bool = False


def validate_card(mod, game, mode: Selection, count):
    sample = game / "SampleMods/SkirmishTestMap"
    assert card(sample) == card(mod) == ("JPEG", "RGB", (600, 429), False)
    meta = ET.parse(mod / "TheGreatWar_Mod.xml").getroot()
    assert meta.tag == "GreatWarMods" and len(meta) == 1
    role = "ModInfo/ModTypeText"
    if mode.front:
        assert mode.pair and meta.findtext(role) == "TEXT_MOD_MANAGER_MOD_TYPE_GENERAL"
    else:
        assert meta.findtext(role) == ET.parse(sample / "TheGreatWar_Mod.xml").findtext(role)
    if mode.integration:
        assert mode.crossing and not mode.solo and not mode.wood
    minor = (
        "9"
        if mode.front
        else "6"
        if mode.pair
        else "5"
        if mode.integration
        else ("4" if mode.crossing or mode.wood else "3")
    )
    assert (meta.findtext("ModInfo/VersionHigh"), meta.findtext("ModInfo/VersionLow")) == ("0", minor)
    header, *rows = text(mod / "Data/Text/V2.csv")
    (sample_csv,) = (sample / "Data/Text").glob("*.csv")
    assert header == text(sample_csv)[0] and len(header) == TEXT_COLUMNS
    assert all(len(r) == TEXT_COLUMNS and r[1:3] == ["", ""] and r[3].strip() and len(set(r[3:])) == 1 for r in rows)
    labels = {row[0]: row[3] for row in rows}
    assert len(rows) == len(labels) == len(set(labels.values())) == 2 * count
    config = ET.parse(mod / "Data/XML/ModConfig.xml").getroot()
    if mode.front:
        constants = config.find("ModConfig/AdditionalGameConstantsXMLFiles")
        assert constants is not None and len(constants) == 1 and constants.findtext("Entry") == "V2_FrontAge.xml"
        assert (mod / "Data/XML/V2_FrontAge.xml").is_file()
        entries = config.find("ModConfig/AdditionalInstancesXMLFiles")
        assert [e.text for e in entries] == ["V2_Fields.xml", "V2_FrontLeaves.xml"]
        assert (mod / "Data/XML/V2_FrontLeaves.xml").is_file()
        entries.remove(entries[1])
        config[0].remove(constants)
    assert config.tag == "ModConfigs" and len(config) == len(config[0]) == len(config[0][0]) == 1
    assert config.findtext("ModConfig/AdditionalInstancesXMLFiles/Entry") == "V2_Fields.xml"
    return labels, sample


def check_export(i, key, desc, mod, exports):
    assert i.findtext("LuaMapScriptName") == "lua\\MapScripts\\" + key + ".lua"
    assert i.findtext("LocationNameTextID") == "TEXT_" + key and desc == "TEXT_" + key + "_DESC"
    for tag, folder, suffix in [
        ("MapFileName", "Maps", ".ted"),
        ("PreviewLoadingTextureName", "Textures/SRGB", ".tga"),
        ("ServerObjectFileName", "Maps/ServerObjects", "_ALLIED_CTRL.sob"),
        ("ArtServerObjectFileName", "Maps/ServerObjects", "_SHARED.sob"),
        ("PassabilityFilePrefix", "Maps/Passability", "_SHARED"),
    ]:
        stem = i.findtext(tag)
        assert stem == key + suffix
        for ext in (".gpd", ".cpd") if suffix == "_SHARED" else ("",):
            assert (mod / "Data/Art" / folder / (stem + ext)).is_file()
    art = mod / "Data/Art"
    minimap(
        key,
        (art / "Maps" / (key + ".ted")).read_bytes(),
        (art / "Textures/SRGB" / (key + ".tga")).read_bytes(),
        exports[key],
    )


def selector(mod, game, **kwargs):
    mode = Selection(**kwargs)
    if not __debug__:
        raise RuntimeError("Assertions must be enabled")
    flag = {"V2_WAIST_00": (187, 421), "V2_BOURLON_01": (186, 500)}
    if mode.pair:
        assert not any((mode.solo, mode.wood, mode.crossing, mode.integration)) and mode.sparse is None
    if mode.wood is not None:
        assert mode.wood in flag and mode.solo and not mode.crossing and type(mode.sparse) is bool
    else:
        assert mode.sparse is None and (mode.crossing or not mode.solo)
    count = 1 if mode.solo else 2 + mode.crossing
    labels, sample = validate_card(mod, game, mode, count)
    fields = ET.parse(mod / "Data/XML/V2_Fields.xml").getroot()
    assert fields.tag == "Instances" and len(fields) == count
    (sample_xml,) = (sample / "Data/XML").glob("*_Instances.xml")
    example = ET.parse(sample_xml).find("Instance")
    parent = example.get("Variant")
    base = ET.parse(game / "ModTools/src/xml/Instances.xml").find(f"Instance[@Name='{parent}']")
    for key, value in {
        "IsSkirmishMap": "true",
        "IsPvE": "true",
        "MaxPlayers": "2",
        "IsMultiplayerMap": "false",
        "AIPlayersStartDisabled": "false",
        "IgnoreSkirmishSettings": "false",
    }.items():
        assert base.findtext(key).strip() == value
    # Same field shape except fixed date and an explicit single-player restriction.
    attrs = {child.tag: child.attrib for child in example if child.tag != "AlternatesByDate"}
    attrs["IsMultiplayerMap"] = {}
    maps = names(game / "Data/MAPS.MEG")
    previews = names(game / "Data/TEXTURES2.MEG")
    wanted = {} if mode.solo or mode.pair else {"V2_BELLEAU": (187, 421), "V2_CAMBRAI": (186, 500)}
    exports = {}
    if mode.pair or mode.wood:
        name = mode.wood or "V2_WAIST_00"
        wanted[name] = flag[name]
        exports[name] = True if mode.pair else mode.sparse
    if mode.pair or mode.crossing:
        wanted["V2_BELLICOURT_00"] = (197, 381)
        exports["V2_BELLICOURT_00"] = None
    for i in fields:
        key = i.get("Name")
        assert i.tag == "Instance" and i.attrib == {"Name": key, "Variant": parent}
        assert len(i) == len(attrs) and {c.tag: c.attrib for c in i} == attrs
        for tag in (
            "IsDeveloper",
            "MPSkirmishAttackerFaction",
            "MPSkirmishDefenderFaction",
            "MPSkirmishTechLevel",
            "LoadingTextureNames/Entry",
        ):
            assert i.findtext(tag) == example.findtext(tag).strip()
        assert i.findtext("IsMultiplayerMap") == "false"
        assert tuple(int(i.findtext("MapFlagPosition/" + axis)) for axis in "XY") == wanted.pop(key)
        assert labels.pop(i.findtext("LocationNameTextID")).startswith("V2 | ")
        desc = i.findtext("LocationDescriptionTextID")
        assert i.findtext("RandomLoadingTextIDs/Entry") == desc and labels.pop(desc)
        if key in exports:
            check_export(i, key, desc, mod, exports)
            continue
        assert "DATA\\ART\\MAPS\\" + i.findtext("MapFileName").upper() in maps
        preview = Path(i.findtext("PreviewLoadingTextureName")).with_suffix(".dds")
        assert "DATA\\ART\\TEXTURES\\SRGB\\" + str(preview).upper() in previews
    assert not wanted and not labels
    print("Skirmish metadata, sample layout, locale columns, terrain and preview names:", len(fields), "entries")


def main(argv=None, *, xml=Path("work/game/ModTools/src/xml")):
    """Print an offline campaign forecast or report invalid inputs as CLI errors."""

    # Also imported as top-level selector by the standalone preview builder.
    seats = import_module("tools.twwf.validation").SEATS
    variant = import_module("tools.maps.variant")

    def number(value):
        """Parse a nonnegative decimal CLI argument."""
        if not value.isascii() or not value.isdecimal():
            raise ValueError("expected non-negative integer")
        return int(value)

    parser = argparse.ArgumentParser(
        description="Offline campaign forecast, not evidence of a load.", allow_abbrev=False
    )
    parser.add_argument("origin", type=number)
    parser.add_argument("target", type=number)
    parser.add_argument("owner", choices=seats, help="attacking origin owner; target opposite")
    parser.add_argument("month", metavar="YYYY-MM")
    parser.add_argument("prior", type=number, help="earlier battles on this front")
    parser.add_argument("--age", type=number, help="observed front age instead of assumed elapsed months")
    parser.add_argument("--family", help="condition on an oriented base or alias, not a dated leaf")
    parser.add_argument("--multiplier", type=number, help="add a probe comparison, e.g. 40 for TEST 0.9")
    args = parser.parse_args(argv)
    try:
        month = date.fromisoformat(args.month + "-01")
        if month.isoformat()[:-3] != args.month:
            raise ValueError("expected YYYY-MM")
        visit = variant.Visit(args.origin, args.target, args.owner, month, args.prior, args.age, args.family)
        result = variant.forecast(xml, visit, args.multiplier)
    except (ValueError, OSError, ET.ParseError) as error:
        parser.error(str(error))

    source = "supplied" if args.age is not None else f"assumed months since {result.start}"
    print(
        f"Forecast only: {args.owner} {args.origin}->{args.target} {args.month} "
        f"N{args.prior} Age{result.age} ({source})"
    )
    if result.route:
        print(f"{result.route} markers {result.marker}->{1 - result.marker}")
    elif args.family is None:
        print("Pooled: assignment and orientation unknown; candidates only")
    else:
        print("Pooled: conditional on supplied oriented family")
    for i, family in enumerate(result.families):
        print(family)
        for row in result.rows:
            y, m, d = row.effective
            print(f"  {row.mode} x{row.multiplier}: {row.battle_age} -> {y:04}-{m:02}-{d:02} -> {row.instances[i]}")


if __name__ == "__main__":
    main()
