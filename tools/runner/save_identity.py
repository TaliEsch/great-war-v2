"""Offline carryover preflight: sealed private TEST backup only, never a game slot."""

import hashlib
import os
import re
import runpy
import xml.etree.ElementTree as ET
from contextlib import ExitStack
from pathlib import Path

from tools.runner.guard_files import require

_HOST = Path(__file__).resolve().parents[3]
_GUARD = runpy.run_path(str(Path(__file__).with_name("game-fixture")))
_MAX_SAVE = 128 << 20


def _manual(name, raw):
    """Require the runner's single manual checkpoint and exact six/seven field receipt."""
    sha = _GUARD["SHA"]
    match = re.fullmatch(
        rf"name={re.escape(name)}\ncreated=[0-9]{{4}}-[0-9]{{2}}-[0-9]{{2}}T[0-9]{{2}}:[0-9]{{2}}:[0-9]{{2}}Z\n"
        rf"game_build=17044257\ntest_zip_sha256={sha}\nsave_path={_GUARD['SAVE_DIR']}({_GUARD['SAVE']})\n"
        rf"save_sha256=({sha})\n(?:engine_sha256={sha}\n)?",
        raw.decode("ascii"),
    )
    require(match and not match[1].upper().endswith("_AUTO.SAV"))
    return match.groups()


def _read_backup(name):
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
            leaf, expected = _manual(name, raw)
        require(set(os.listdir(slot)) == {leaf, "meta.txt"})
        with regular(slot, leaf, private=True) as stream:
            data = stream.read(_MAX_SAVE + 1)
        require(len(data) <= _MAX_SAVE and hashlib.sha256(data).hexdigest() == expected)
        return data


def _backup(name):
    try:
        return _read_backup(name)
    except (_GUARD["RefusalError"], OSError) as exc:
        raise ValueError("unavailable or unsafe TEST backup") from exc


def _manager(xml):
    (info,) = ET.fromstring(xml).findall("ModInfo")
    fields = []
    for key in ("Name", "VersionHigh", "VersionLow"):
        (node,) = info.findall(key)
        require(not len(node) and node.text and node.text.isascii() and node.text.isprintable())
        fields.append(node.text)
    name, high, low = fields
    require(all(re.fullmatch(r"0|[1-9][0-9]*", value) for value in (high, low)))
    return name, int(high), int(low)


def verify(name, xml):
    """Require the final manager identity to match the registered TEST backup."""
    raise ValueError("TEST backup header check unavailable")
