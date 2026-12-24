"""Offline P202 and P212 review pairs. P202 can verify July. P212 never uses a manual."""

import inspect
import re
from pathlib import Path

from tools.runner import carry_ids as old
from tools.runner import july, listed
from tools.runner.guard_files import digest, require

ARCHIVE = "V2-TEST-about-e647b785bd20.zip"
SEAL = "83574307b980fd9d4ddbe67ec4e4312cb767dd629b59b5e3c9cc55d4490abd87"
META = "2bb64fc5fece341762210023c270004b2861d67089592bcd51659148c30cc3a2"
SAVE = "038d7882e9d39decc6df0134d84c1c6e86adc6d677a321b59f64fc8cdc11fdc2"

BIND = """[[ $expected == @seal@ ]] || exit 2
case ${run##*/}:$mode:$minutes in
    P202[a-c]:--carryover-load:90|P202[d-f]:--carryover-test:90) ;;
    *) exit 2;;
esac
"""
WINDOW = """
def watch_seconds(step, run, argv):
    require(step == 4 and len(argv) in (7, 8) and argv[2] == b'--mod' and argv[3].split(b'/')[-1] == b'@archive@')
    if re.fullmatch('P202[a-c]', run.name):
        require(argv[4:] == [b'--carryover-load', b'P132-M3B', b'90', b''])
    else:
        require(re.fullmatch('P202[d-f]', run.name) and argv[4:] == [b'--carryover-test', b'90', b''])
    return (int(argv[-2]) + 20) * 60

"""


def _line(script, prefix, replacement):
    (line,) = (line for line in script.splitlines() if line.startswith(prefix))
    return old._replace(script, line, replacement)


OCCUPATION = "V2-TEST-occupation-1b91a082685d.zip"
OCCUPATION_SEAL = "d8270d4a1a36a435d94a15e4a022079744b7d3fd83145eaef5eaa92d3098b96c"
OCCUPATION_SERIES = "P212[a-c]"
FRESH = """[[ $expected == @seal@ ]] || exit 2
[[ ${run##*/} =~ ^@series@$ && $mode == --carryover-test && $minutes == 90 ]] || exit 2
"""
NO_LOAD = """
def watch_seconds(step, run, argv):
    require(step == 4 and re.fullmatch('@series@', run.name))
    require(len(argv) == 7 and argv[2] == b'--mod' and argv[3].split(b'/')[-1] == b'@archive@')
    require(argv[4:] == [b'--carryover-test', b'90', b''])
    return (int(argv[5]) + 20) * 60

"""


def occupation(session, extension):
    """Fresh German campaign only. No fixture operations or changes to game-fixture."""
    return _guards(session, extension, (OCCUPATION, OCCUPATION_SEAL, OCCUPATION_SERIES, FRESH, NO_LOAD))


def guards(session, extension):
    """The older ZIP is the receipt identity only. Never authorize it for play."""
    return _guards(session, extension, (ARCHIVE, SEAL, "P202[a-f]", BIND, WINDOW))


def _guards(session, extension, policy):
    archive, seal, series, binding, deadline = policy
    require((digest(session), digest(extension)) == (listed.SESSION, old.EXTENSION))
    require(series in ("P202[a-f]", OCCUPATION_SERIES))
    label = "about" if series == "P202[a-f]" else "occupation"
    require(re.fullmatch("[a-f0-9]{64}", seal) and re.fullmatch(rf"V2-TEST-{label}-[a-f0-9]{{12}}\.zip", archive))
    raw, watch = old._pair(session.decode(), extension.decode())
    script = old._replace(raw.decode(), "unset TWWF_GUARD_U ", listed.CLEAR + "unset TWWF_GUARD_U ")
    script = _line(
        script,
        "    [[ $# == 2 && ( $2 == 15 || $2 == 20 || $2 == 30 )",
        "    [[ $# == 2 && $2 == 90 && ${zip##*/} == " + archive + " ]] || exit 2",
    )
    load = "    exit 2"
    if series == "P202[a-f]":
        load = (
            "    [[ $# == 3 && $1 == --carryover-load && $2 == P132-M3B && $3 == 90"
            f" && ${{zip##*/}} == {archive} ]] || exit 2"
        )
    script = _line(script, "    [[ $# == 3 && $2 =~ ^P10[89]-", load)
    script = old._replace(script, "^P10[89][a-z]?$", f"^{series}$")
    names = "-z $name || $name == P132-M3B" if series == "P202[a-f]" else "-z $name"
    script = _line(script, "    [[ -z $name || ${name%%-*}", f"    [[ {names} ]] || exit 2")
    script = old._replace(
        script, "if [[ $minutes == 45 ]]; then", "if [[ $minutes == 90 ]]; then :; elif [[ $minutes == 45 ]]; then"
    )
    script = old._replace(
        script,
        "phase=$run/phase.log",
        binding.replace("@seal@", seal).replace("@series@", series) + "phase=$run/phase.log",
    )
    script = _line(script, "if [[ $mode == --save-fixture ||", listed.VERIFY if series == "P202[a-f]" else "")
    code = old._recovery_watch(watch.decode())
    code = _line(
        code,
        '            require(re.fullmatch(rb"[0-9a-f]{64}\\n", pin_bytes)',
        f'            require(pin_bytes == b"{seal}\\n")',
    )
    code = old._replace(code, '"P109[o-w]"', f'"{series}"')
    code = old._replace(code, old.WINDOW, deadline.replace("@archive@", archive).replace("@series@", series))
    return script.encode(), code.encode()


def window(run):
    require(re.fullmatch("P202[a-c]", run))
    return b"--carryover-load", b"90"


VERIFY = (
    july.POLICY[: july.POLICY.index("    shortcut =")]
    + """    require(mode == 'verify' and name == 'P132-M3B')
    return log


def run(stack, mode, name, archive):
    archive = Path(archive)
    log = caller(mode, name, archive)
    steam = STEAM.resolve(strict=True)
    manifest = steam / MANIFEST
    initial = attest(stack, archive, manifest)
    store = directory(stack, HOST / 'play-evidence/fixtures', private=True)
    key = ('17044257', SOURCE)

    def verify():
        require(log == caller(mode, name, archive) and initial == attest(stack, archive, manifest))
        _, _, expected, checksum = metadata(stack, store, name, key)
        require(expected == SAVE_HASH and checksum == META)

    verify()
    roots = (steam / PROFILE, HOST / '.game-session-snapshot')
    verify_kept(stack, store, name, roots, Snapshot(set(), key, verify))


"""
)


def fixture(original):
    """Omit all capture, import and publication paths in this version."""
    require(digest(original) == july.FIXTURE)
    base = Path(__file__).with_name("game-fixture").read_text()
    src = (
        base[: base.index("import ctypes")]
        + """import hashlib
import os
import re
import stat
import sys
from collections.abc import Callable
from contextlib import ExitStack, contextmanager
from pathlib import Path
from typing import NamedTuple

"""
    )
    src += base[base.index("FIXTURE_ARGC =") : base.index("BOUND_PATHS =")]
    src += base[base.index("MAX_META_BYTES =") : base.index("# finish_archive")]
    src += base[base.index("class RefusalError") : base.index("def binding(")]
    src += base[base.index("def saves(") : base.index("def names(")]
    src += base[base.index("class Snapshot(") : base.index("def capture(")]
    src += base[base.index("def metadata(") : base.index("def import_save(")]
    src += base[base.index("def listed(") : base.index("def run(")]
    src = old._replace(src, "for index, part in enumerate(parts):", "for part in parts:")
    src = old._replace(src, ", create=False, private=False):", ", private=False):")
    src = old._replace(src, src[src.index("        if create and") : src.index("        parent = os.open")], "")
    src = old._replace(src, "def saves(stack, root, rollback=None):", "def saves(stack, root):")
    lo = src.index("            if rollback is None:")
    src = old._replace(src, src[lo : src.index("        else:", lo)], "            return None\n")
    src = old._replace(src, "; create only the requested leaf", "")
    src = old._replace(src, '"kept-saves.txt")', '"kept-saves.txt", private=True)')
    src = july.host_paths(src, original, dict(ARCHIVE=ARCHIVE, SEAL=SEAL, SOURCE=july.SEAL, META=META, SAVE_HASH=SAVE))
    main = old._replace(base[base.index("if __name__ ==") :], 'not in ("import", "capture", "verify")', '!= "verify"')
    return (src + "\n" + inspect.getsource(window) + july.ATTEST + VERIFY + main).encode()
