"""Offline carryover preflight: sealed private TEST or integrated backup only, never a game slot."""

import os
import re
import runpy
import xml.etree.ElementTree as ET
import zipfile
from contextlib import ExitStack
from pathlib import Path

from tools.runner.guard_files import require

_HOST = Path(__file__).resolve().parents[3]
_GUARD = runpy.run_path(str(Path(__file__).with_name("game-fixture")))
_WORK = Path(__file__).resolve().parents[2] / "work"
_MAX_XML = 64 << 10
_MANAGER = "TheGreatWar_Mod.xml"


def _manual(name, raw):
    """Require the runner's single manual checkpoint and exact six/seven field receipt."""
    sha = _GUARD["SHA"]
    match = re.fullmatch(
        rf"name={re.escape(name)}\ncreated=[0-9]{{4}}-[0-9]{{2}}-[0-9]{{2}}T[0-9]{{2}}:[0-9]{{2}}:[0-9]{{2}}Z\n"
        rf"game_build=17044257\ntest_zip_sha256=({sha})\nsave_path={_GUARD['SAVE_DIR']}({_GUARD['SAVE']})\n"
        rf"save_sha256={sha}\n(?:engine_sha256={sha}\n)?",
        raw.decode("ascii"),
    )
    require(match and not match[2].upper().endswith("_AUTO.SAV"))
    return match.groups()


def _receipt(name):
    require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9-]{0,47}", name))
    directory, regular = _GUARD["directory"], _GUARD["regular"]
    with ExitStack() as stack:
        # The project parent may be group writable. Everything below is private.
        root = directory(stack, _HOST / "play-evidence", private=True)
        store = directory(stack, "fixtures", root, private=True)
        slot = directory(stack, name, store, private=True)
        with regular(slot, "meta.txt", private=True) as meta:
            limit = _GUARD["MAX_META_BYTES"]
            raw = meta.read(limit + 1)
            require(len(raw) <= limit)
            expected, leaf = _manual(name, raw)
        require(set(os.listdir(slot)) == {leaf, "meta.txt"})
        # The runner alone opens and verifies the save itself.
        return expected


def _original(expected, source):
    """The old release filename narrows the search. Only its exact digest counts."""
    if re.fullmatch(r"V2-integrated-[a-f0-9]{12}\.zip", source):
        prefix, mod = "integrated", "V2"
    else:
        require(re.fullmatch(r"V2-TEST-[a-z0-9-]+-[a-f0-9]{12}\.zip", source))
        prefix, mod = "TEST", "V2_TEST"
    directory = _GUARD["directory"]
    with ExitStack() as stack:
        work = directory(stack, _WORK, private=True)
        for folder in sorted(os.listdir(work)):
            if not re.fullmatch(prefix + r"-[a-z0-9_]{8}", folder):
                continue
            with ExitStack() as candidate:
                root = directory(candidate, folder, work, private=True)
                if source not in os.listdir(root):
                    continue
                with _GUARD["regular"](root, source) as stream:
                    require(os.fstat(stream.fileno()).st_mode & 0o7777 in {0o400, 0o600})
                    if _GUARD["digest"](stream) != expected:
                        continue
                    with zipfile.ZipFile(stream) as archive:
                        (entry,) = (
                            i for i in archive.infolist() if i.filename.rsplit("/", 1)[-1].lower() == _MANAGER.lower()
                        )
                        require(entry.filename == mod + "/" + _MANAGER and entry.file_size <= _MAX_XML)
                        raw = archive.read(entry)
                    require(_GUARD["digest"](stream) == expected)
                    return _manager(raw)
    raise ValueError("original sealed archive not found")


def _manager(xml):
    root = ET.fromstring(xml)
    require(root.tag == "GreatWarMods")
    (info,) = root.findall("ModInfo")
    fields = []
    for key in ("Name", "VersionHigh", "VersionLow"):
        (node,) = info.findall(key)
        require(not len(node) and node.text and node.text.isascii() and node.text.isprintable())
        fields.append(node.text)
    name, high, low = fields
    require(all(re.fullmatch(r"0|[1-9][0-9]*", value) for value in (high, low)))
    return name, int(high), int(low)


def verify(name, xml, source):
    """Compare the new manager to the exact capture ZIP before sealing, never at launch."""
    try:
        previous = _original(_receipt(name), source)
        if previous != _manager(xml):
            raise ValueError("capture and continuation require different mods or versions")
    except (_GUARD["RefusalError"], OSError, zipfile.BadZipFile, ET.ParseError) as exc:
        raise ValueError("unavailable or unsafe receipt or archive") from exc
