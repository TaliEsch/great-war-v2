"""Parse only the isolated skirmish's Mods stanza. Never print registry strings or paths."""

import re

from tools.runner.guard_files import require

GRID_SECTION = rb"[Software\\Petroglyph\\TheGreatWar\\Mods]"
GRID_ID_DIGITS = 8
GRID_REG_LIMIT = 32 << 20


def grid_count(rows):
    values = {}
    # Wine continues hex lists after a comma; never join keys or count words.
    for row in b"".join(rows).replace(b",\\\n  ", b",").splitlines(keepends=True):
        key, sep, value = row.partition(b"=")
        require(sep and key not in values)
        if key in {b'"EnabledMods"', b'"ModLoadOrder"'}:
            require(re.fullmatch(rb"hex:(?:[a-f0-9]{2}(?:,[a-f0-9]{2})*)?\n", value))
            require(len(value[4:-1].replace(b",", b"")) % GRID_ID_DIGITS == 0)
        else:
            require(key in {b'"EnabledModCount"', b'"ModLoadOrderCount"'})
            require(re.fullmatch(rb"dword:[a-f0-9]{8}\n", value))
        values[key] = value
    require(b'"EnabledModCount"' in values)
    return int(values[b'"EnabledModCount"'][6:], 16)


def grid_section(data):
    # Keep the separators and all unrelated entries (including non-ASCII) byte for byte.
    require(data and b"\r" not in data and b"\0" not in data)
    lines = data.splitlines(keepends=True)
    starts = [i for i, row in enumerate(lines) if row.lstrip().lower().startswith(GRID_SECTION.lower())]
    require(len(starts) == 1 and data.lower().count(GRID_SECTION.lower()) == 1)
    start = starts[0]
    require(re.fullmatch(re.escape(GRID_SECTION) + rb" [0-9]+\n", lines[start]))
    end = start + 1
    while end < len(lines) and not lines[end].startswith(b"["):
        end += 1
    while end > start + 1 and lines[end - 1] == b"\n":
        end -= 1
    inside = lines[start + 1 : end]
    if inside and re.fullmatch(rb"#time=[0-9a-f]+\n", inside[0]):
        inside = inside[1:]
    return b"".join(lines[:start]), b"".join(lines[start:end]), b"".join(lines[end:]), grid_count(inside)


def grid_disabled(data):
    _, stanza, _, count = grid_section(data)
    require(count == 0)
    return stanza


def grid_repaired(current, snapshot):
    before, _, after, count = grid_section(current)
    require(count == 1 and grid_disabled(snapshot) == snapshot)
    result = before + snapshot + after
    require(grid_section(result) == (before, snapshot, after, 0))
    return result
