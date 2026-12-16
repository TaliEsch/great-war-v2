"""Tracked-blob and changed-token selection shared by worker and inert controls."""

import re
import subprocess
from dataclasses import dataclass
from difflib import SequenceMatcher

LUA = "mod/Data/luaversions/current/lua/"
CORE = tuple(LUA + f"V2/{name}.lua" for name in ("Core", "Store", "Util"))
PYTHON = ("tools/twwf/validation.py", "tools/twwf/variant.py")
EXPORT = (
    *CORE,
    *PYTHON,
    "tools/twwf/__init__.py",
    "tools/twwf/tests/__init__.py",
    "tools/twwf/tests/test_variant.py",
    "tools/selector.py",
    "tools/lua/harness.lua",
    "tools/lua/front_memory.lua",
    LUA + "MapScripts/V2_Campaign.lua",
    LUA + "V2/Config.lua",
    LUA + "V2/Hooks.lua",
    LUA + "V2/Log.lua",
    LUA + "V2/Mechanics/front_memory.lua",
    LUA + "V2/Mechanics/front_memoryData.lua",
)


def git(repo, *args):
    env = {
        "PATH": "/usr/bin",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_NO_LAZY_FETCH": "1",
    }
    return subprocess.check_output(["/usr/bin/git", "--no-replace-objects", *args], cwd=repo, env=env, text=True)


def snapshot(repo, revision, paths):
    """Read blobs by object ID, never by filesystem path or Git filters."""
    records = git(repo, "ls-tree", "-r", revision, "--", *paths)
    result = {}
    for line in records.splitlines():
        metadata, path = line.split("\t")
        mode, kind, oid = metadata.split()
        if path not in paths or mode not in ("100644", "100755") or kind != "blob":
            raise ValueError(f"not an allowed regular source: {path}")
        result[path] = git(repo, "cat-file", "blob", oid)
    return result


def changed(previous, source):
    """Select only inserted/replaced lines in the new revision."""
    diff = SequenceMatcher(None, previous.splitlines(), source.splitlines(), autojunk=False)
    return {n for tag, _, _, start, end in diff.get_opcodes() if tag != "equal" for n in range(start + 1, end + 1)}


@dataclass(frozen=True)
class Edit:
    line: int
    column: int
    old: str
    new: str

    def apply(self, source):
        lines = source.splitlines(keepends=True)
        text = lines[self.line - 1]
        if not text.startswith(self.old, self.column):
            raise ValueError(f"operator mismatch: {self}")
        lines[self.line - 1] = text[: self.column] + self.new + text[self.column + len(self.old) :]
        return "".join(lines)


# Skip strings, comments and long brackets (including --[=[...]=]).
TOKENS = re.compile(
    r"""(?:--)?\[(=*)\[.*?\]\1\]|--[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|==|~=|<=|>=|<|>""",
    re.S,
)
SWAPS = {"==": "~=", "~=": "==", "<=": "<", ">=": ">", "<": "<=", ">": ">="}


def lua_edits(source, lines):
    """Swap one comparison at a time, never inside strings or comments."""
    for match in TOKENS.finditer(source):
        old = match.group()
        if old in SWAPS:
            line = source.count("\n", 0, match.start()) + 1
            if line in lines:
                column = match.start() - source.rfind("\n", 0, match.start()) - 1
                yield Edit(line, column, old, SWAPS[old])
