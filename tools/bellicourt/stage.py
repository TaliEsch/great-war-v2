"""Offline W5 staging only. Never register, install, launch or overwrite anything."""

import argparse
from contextlib import contextmanager
import hashlib
import os
from pathlib import Path
import re
import stat
import xml.etree.ElementTree as ET

from . import cards, field
from .field import require

HERE = Path(__file__).parent
PRIVATE = HERE / ".private"
INSTANCE = "V2_BELLICOURT_PROBE"
BASE = "Base_SimpleRTS_Historical_Instance"
FRAGMENT = "ModConfig.fragment.xml"
FIELD = "V2_Bellicourt_Field.xml"
LIST = "V2_Bellicourt_List.xml"
SCRIPT = "V2_Bellicourt_Probe.lua"
WARNING = b"""BLOCKED: private diagnostic only. Not a mod. Do not install or release.
Unproven seventh historical entry; marker-only starts, no loadouts, unknown HQs.
Default non-campaign AI data do not match this seat or field. No victory script.
Lead: see docs/designs/bellicourt-diagnostic.md and docs/tests/bellicourt-diagnostic.md.
Only a complete SHA256SUMS and successful command indicate completed staging.
"""


def digest(blob):
    return hashlib.sha256(blob).hexdigest()


@contextmanager
def directory(path):
    """Open the absolute path one component at a time, refusing links even in ancestors."""
    raw = os.fspath(path)
    require(
        raw.startswith("/") and all(part not in ("", ".", "..") for part in raw.split("/")[1:]),
        "use a canonical absolute directory, no aliases",
    )
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    fd = os.open("/", flags)
    try:
        for part in Path(raw).parts[1:]:
            child = os.open(part, flags, dir_fd=fd)
            os.close(fd)
            fd = child
        yield fd
    finally:
        os.close(fd)


def snapshot(input_path):
    files = {}

    def walk(folder, prefix):
        expected = {p[len(prefix) :].split("/")[0] for p in field.PINS if p.startswith(prefix)}
        require(set(os.listdir(folder)) == expected, "missing or foreign entries under " + (prefix or "input"))
        for name in sorted(expected):
            rel = prefix + name
            if rel not in field.PINS:
                fd = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=folder)
                try:
                    walk(fd, rel + "/")
                finally:
                    os.close(fd)
                continue
            size, sha = field.PINS[rel]
            info = os.stat(name, dir_fd=folder, follow_symlinks=False)
            require(
                stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and info.st_size == size,
                "wrong size, link or special file: " + rel,
            )
            with os.fdopen(os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder), "rb") as handle:
                current = os.fstat(handle.fileno())
                require(os.path.samestat(info, current) and current.st_nlink == 1, "changed input")
                blob = handle.read(size + 1)
            require(len(blob) == size and digest(blob) == sha, "W5 digest mismatch: " + rel)
            files[rel] = blob

    with directory(input_path) as root:
        walk(root, "")
    require(len(files) == 8 and files.keys() == field.PINS.keys(), "incomplete field")
    field.check_roles(files)
    return files


def registration(sources):
    config = ET.fromstring(sources[FRAGMENT])
    require(config.tag == "ModConfigs" and [n.tag for n in config] == ["ModConfig"], "fragment")
    require(
        [(node.tag, [(e.tag, e.text) for e in node]) for node in config[0]]
        == [
            ("AdditionalGameConstantsXMLFiles", [("Entry", LIST)]),
            ("AdditionalInstancesXMLFiles", [("Entry", FIELD)]),
        ],
        "unexpected registration",
    )
    instances = ET.fromstring(sources[FIELD])
    require(
        instances.tag == "Instances"
        and [n.tag for n in instances] == ["Instance"]
        and instances[0].attrib == {"Name": INSTANCE, "Variant": BASE},
        "historical instance",
    )
    mission = instances[0]
    expected = {
        "IsDeveloper": "false",
        "IsMultiplayerMap": "false",
        "IsSkirmishMap": "false",
        "MapFileName": field.STEM + ".ted",
        "ServerObjectFileName": field.CTRL + ".sob",
        "ArtServerObjectFileName": field.SHARED + ".sob",
        "PassabilityFilePrefix": field.SHARED,
        "PreviewLoadingTextureName": field.STEM + ".tga",
        "LocationNameTextID": cards.TITLE,
        "LocationDescriptionTextID": cards.TITLE + "_DESC",
        "LuaMapScriptName": "lua\\MapScripts\\" + SCRIPT,
    }
    require(
        sorted(n.tag for n in mission)
        == sorted([*expected, "StartMarkerTypes", "LoadingTextureNames", "RandomLoadingTextIDs"])
        and all(mission.findtext(k) == v for k, v in expected.items()),
        "unexpected field or rules",
    )
    seats = mission.find("StartMarkerTypes")
    require([n.tag for n in seats] == ["Entry", "Entry"], "seat count")
    for i, seat in enumerate(seats):
        target = {"Faction": "Faction" + str(2 - i), "TeamID": str(i), "AI": ("false", "true")[i]}
        if i:
            target["AIName"] = "TEXT_CAMPAIGN_AI_NAME_100"
        require(
            sorted(n.tag for n in seat) == sorted([*target, "Names"])
            and [n.text for n in seat.find("Names")] == [f"MARKER_PLAYER_START_{i:03d}"]
            and all(seat.findtext(k) == v for k, v in target.items()),
            "wrong seat or loadout",
        )
    constants = ET.fromstring(sources[LIST])
    require(
        constants.tag == "GameConstants"
        and [n.tag for n in constants] == ["GameConstantsClass"]
        and [n.tag for n in constants[0]] == ["HistoricBattlesData"],
        "global change",
    )
    listing = constants[0][0]
    require(
        listing.attrib == {"network": "client", "append": ""} and [n.tag for n in listing] == ["entry"],
        "not a single append",
    )
    card = listing[0]
    require(
        card.findtext("InstanceName") == INSTANCE
        and card.findtext("PlayerFaction") == "Faction2"
        and card.findtext("ListEntryYearTextID") == "TEXT_HISTORIC_BATTLE_LIST_ITEM_YEARS_1918"
        and card.findtext("DateRangeTextID") == cards.TITLE + "_DATE"
        and card.findtext("BattleNameHeaderTextID") == cards.TITLE
        and card.findtext("BattleDescriptionTextID") == cards.TITLE + "_DESC"
        and card.findtext("ObjectivesData/entry/BonusTitleDescriptionTextID") == cards.TITLE + "_CHECK",
        "wrong historical entry",
    )
    require(
        all(card.findtext(k) == cards.filename(v[0]) for k, v in cards.ART.items())
        and [n.text for n in mission.find("LoadingTextureNames")] == [card.findtext("LoadingScreenImageName")]
        and [n.text for n in mission.find("RandomLoadingTextIDs")] == [cards.TITLE + "_DESC"],
        "media",
    )


def assemble(input_path):
    files = snapshot(input_path)
    sources = {}
    for name in (FRAGMENT, FIELD, LIST, SCRIPT):
        path = HERE / name
        require(not path.is_symlink() and path.is_file(), "expected real overlay source")
        sources[name] = path.read_bytes()
    registration(sources)
    files.update(cards.media())
    files["Data/Text/V2_Bellicourt.csv"] = cards.table()
    files["Data/luaversions/current/lua/MapScripts/" + SCRIPT] = sources[SCRIPT]
    for name in (FIELD, LIST):
        files["Data/XML/" + name] = sources[name]
    require(len(files) == 16 and len({p.casefold() for p in files}) == len(files), "destination collision")
    result = {"BLOCKED.txt": WARNING, FRAGMENT: sources[FRAGMENT]}
    result.update({"overlay/" + name: blob for name, blob in files.items()})
    result["SHA256SUMS"] = "".join(f"{digest(result[p])}  {p}\n" for p in sorted(result)).encode("ascii")
    return result


def stage(input_path, tag, dry_run):
    require(re.fullmatch("[a-z0-9][a-z0-9_-]{0,47}", tag), "expected a new, simple lowercase output tag")
    name = "blocked-" + tag
    with directory(PRIVATE) as parent:
        st = os.fstat(parent)
        require(st.st_uid == os.getuid() and stat.S_IMODE(st.st_mode) == 0o700, "private root must be own 0700")
        require(name not in {n.casefold() for n in os.listdir(parent)}, "output already exists")
        files = assemble(input_path)
        if not dry_run:
            # Exclusive reservation. Leave interrupted runs blocked, never recycle them.
            os.mkdir(name, mode=0o700, dir_fd=parent)
            with directory(PRIVATE / name) as dest:
                for rel, data in files.items():
                    parts = rel.split("/")
                    require(all(p not in ("", ".", "..") for p in parts), "bad destination")
                    fd = os.dup(dest)
                    try:
                        for part in parts[:-1]:
                            try:
                                os.mkdir(part, mode=0o700, dir_fd=fd)
                            except FileExistsError:
                                pass
                            child = os.open(part, os.O_RDONLY | os.O_NOFOLLOW | os.O_DIRECTORY, dir_fd=fd)
                            os.close(fd)
                            fd = child
                        flags = os.O_RDWR | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW
                        with os.fdopen(os.open(parts[-1], flags, 0o600, dir_fd=fd), "w+b") as out:
                            out.write(data)
                            out.seek(0)
                            require(out.read() == data, "readback mismatch: " + rel)
                    finally:
                        os.close(fd)
    return (
        f"BLOCKED {'dry run' if dry_run else 'staged'} {name}: 8 pins, 2 starts, 3 claims, 10 reserves; "
        f"SHA256SUMS digest {digest(files['SHA256SUMS'])}"
    )


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("input", help="absolute private directory containing only Data/Art with W5 files")
    parser.add_argument("tag", help="new suffix for tools/bellicourt/.private/blocked-TAG")
    parser.add_argument("--dry-run", action="store_true", help="assemble in memory only")
    args = parser.parse_args(argv)
    try:
        print(stage(args.input, args.tag, args.dry_run))
    except (OSError, ValueError, ET.ParseError) as exc:
        parser.error("refused: " + str(exc))


if __name__ == "__main__":
    main()
