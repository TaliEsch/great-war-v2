"""Ordinary private skirmish metadata. Called only after verifying field inputs."""

import csv
import io
import xml.etree.ElementTree as ET
from copy import deepcopy
from dataclasses import dataclass

FLAGS = {"V2_BELLICOURT_00": (197, 381), "V2_WAIST_00": (187, 421), "V2_BOURLON_01": (186, 500)}


@dataclass(frozen=True, slots=True, kw_only=True)
class Card:
    solo: bool
    labels: tuple[str, str]
    description: str
    art: bytes


def register(files, stem, **kwargs):
    details = Card(**kwargs)
    if stem not in FLAGS or (not details.solo and stem != "V2_BELLICOURT_00"):
        raise ValueError("unexpected field or combination")
    x, y = FLAGS[stem]

    def edit(key, fn):
        root = ET.fromstring(files[key])
        fn(root)
        ET.indent(root)
        files[key] = ET.tostring(root, encoding="utf-8", xml_declaration=True) + b"\n"

    def card(root):
        assert [e.get("Name") for e in root] == ["V2_BELLEAU", "V2_CAMBRAI"]
        entry = deepcopy(root[1])
        entry.set("Name", stem)
        for field, value in {
            "LocationNameTextID": "TEXT_" + stem,
            "LocationDescriptionTextID": "TEXT_" + stem + "_DESC",
            "LuaMapScriptName": "lua\\MapScripts\\" + stem + ".lua",
            "MapFileName": stem + ".ted",
            "ServerObjectFileName": stem + "_ALLIED_CTRL.sob",
            "ArtServerObjectFileName": stem + "_SHARED.sob",
            "PassabilityFilePrefix": stem + "_SHARED",
            "PreviewLoadingTextureName": stem + ".tga",
            "RandomLoadingTextIDs/Entry": "TEXT_" + stem + "_DESC",
            "MapFlagPosition/X": str(x),
            "MapFlagPosition/Y": str(y),
        }.items():
            entry.find(field).text = value
        if details.solo:
            del root[:]
        root.append(entry)

    def meta(root):
        root.find("ModInfo/VersionLow").text = "4"
        root.find("ModInfo/Description").text = details.description

    files["TheGreatWar_Mod.jpg"] = details.art
    edit("TheGreatWar_Mod.xml", meta)
    edit("Data/XML/V2_Fields.xml", card)
    key = "Data/Text/V2.csv"
    data = io.StringIO(newline="")
    writer = csv.writer(data, quoting=csv.QUOTE_ALL)
    rows = list(csv.reader(io.StringIO(files[key].decode("utf-16"))))
    writer.writerows(rows[:1] if details.solo else rows)
    for suffix, line in zip(("", "_DESC"), details.labels, strict=True):
        writer.writerow(["TEXT_" + stem + suffix, "", ""] + [line] * 20)
    files[key] = data.getvalue().encode("utf-16")
    if details.solo:
        for module in ("V2_BELLEAU", "V2_CAMBRAI", "V2_Field"):
            del files["Data/luaversions/current/lua/MapScripts/" + module + ".lua"]
