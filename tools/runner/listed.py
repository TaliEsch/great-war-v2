"""Offline migration for P135. One kit; one new kept manual, never an import."""

import inspect
import re
from pathlib import Path

from tools.runner import carry_ids as old
from tools.runner import july
from tools.runner.guard_files import digest, require

SESSION = "2e7c6345ed0ce7b7042b1ffab431c8359aedac84772fc599f95e5ae410906d9e"
ARCHIVE = "V2-TEST-verdun-0386ddbcd800.zip"
SEAL = "198c2a20fe60bf67821f9a4c0f8d382446cf97d1e0fdcf8b5d6cf8a18b561a14"
CLEAR = "unset TWWF_GUARD_B TWWF_GUARD_L TWWF_GUARD_K TWWF_GUARD_X TWWF_GUARD_Q TWWF_GUARD_NOLOCK TWWF_KEEP_MANUAL\n"
BIND = """[[ $expected == @seal@ ]] || exit 2
case ${run##*/}:$mode:$minutes in
    P135[a-c]:--carryover-capture:75|P135[d-f]:--carryover-load:75) ;;
    *) exit 2;;
esac
"""
VERIFY = """if [[ $mode == --carryover-load ]]; then
    "$D/game-fixture" verify "$name" "$zip" >/dev/null
    echo "listed fixture: $name verified"
fi"""


def window(run):
    if re.fullmatch("P135[a-c]", run):
        return b"--carryover-capture", b"75"
    if re.fullmatch("P135[d-f]", run):
        return b"--carryover-load", b"75"
    raise ValueError("wrong German visit")


def guards(session, extension):
    """Bind the Step 4 name, digest, operation, parent, run ID and time before staging."""
    require((digest(session), digest(extension)) == (SESSION, old.EXTENSION))
    require(re.fullmatch("[a-f0-9]{64}", SEAL) and re.fullmatch(r"V2-TEST-verdun-[a-f0-9]{12}\.zip", ARCHIVE))
    raw, watch = old._pair(session.decode(), extension.decode())
    change = old._replace
    script = old._recovery_shell(raw.decode())
    script = change(script, "unset TWWF_GUARD_U ", CLEAR + "unset TWWF_GUARD_U ")
    script = change(script, old.ARGS, "    [[ $# == 3 && $2 == P135-M4 && ${zip##*/} == " + ARCHIVE + " ]] || exit 2")
    script = change(
        script,
        old.LIMIT,
        "if [[ $name == P135-M4 ]]; then\n    [[ $minutes == 75 ]] || exit 2\nelif [[ $minutes == 45 ]]; then",
    )
    script = change(script, "^P10[89][a-z]?$", "^P135[a-f]$")
    script = change(script, old.BIND, BIND.replace("@seal@", SEAL))
    (line,) = (x for x in script.splitlines() if x.startswith("if [[ $mode == --save-fixture ||"))
    require(line.endswith("; fi"))
    script = change(script, line, VERIFY)
    script = change(
        script,
        'if "$D/game-fixture" capture "$name" "$zip" >/dev/null; then',
        'if "$D/game-fixture" capture "$name" "$zip" >/dev/null && "$guard" register "$name" >/dev/null; then',
    )
    code = change(watch.decode(), f'rb"{old.FIXTURE}"', 'rb"P135-M4"')
    code = change(old._recovery_watch(code), '"P109[o-w]"', '"P135[a-f]"')
    deadline = july.WINDOW.replace("P132-M3B", "P135-M4").replace("@archive@", ARCHIVE)
    code = change(code, old.WINDOW, "\n" + inspect.getsource(window) + deadline)
    return script.encode(), code.encode()


POLICY = (
    july.POLICY[: july.POLICY.index("    shortcut =")].replace("P132-M3B", "P135-M4")
    + """    require(name == 'P135-M4' and mode == ('capture' if flag == b'--carryover-capture' else 'verify'))

"""
    + july.ATTEST
    + """
def run(stack, mode, name, archive):
    os.umask(0o077)
    archive = Path(archive)
    caller(mode, name, archive)
    steam = STEAM.resolve(strict=True)
    manifest = steam / MANIFEST
    initial = attest(stack, archive, manifest)
    store = directory(stack, HOST / 'play-evidence/fixtures', private=True)
    user, before = steam / PROFILE, HOST / '.game-session-snapshot'

    def verify():
        caller(mode, name, archive)
        require(initial == attest(stack, archive, manifest))

    previous = names(saves(stack, directory(stack, before)))
    context = Snapshot(previous, ('17044257', SEAL), verify)
    if mode == 'capture':
        require(name.casefold() not in names(store))
        capture(stack, store, name, saves(stack, directory(stack, user)), context)
    else:
        verify_kept(stack, store, name, (user, before), context)


"""
)


def fixture(original):
    """Reuse exclusive publication, six-field receipt and the read-only kept-slot check."""
    require(digest(original) == july.FIXTURE)
    base = Path(__file__).with_name("game-fixture").read_text()
    code = base[: base.index("def binding(")] + base[base.index("def saves(") : base.index("def import_save(")]
    code += base[base.index("def listed(") : base.index("def run(")]
    code = old._replace(code, '"kept-saves.txt")', '"kept-saves.txt", private=True)')
    code = old._replace(
        code,
        '    if os.environ.get("TWWF_KEEP_MANUAL") == "1":\n        require(save.endswith',
        "    require(save.endswith",
    )
    code = july.host_paths(code, original, dict(ARCHIVE=ARCHIVE, SEAL=SEAL))
    main = old._replace(base[base.index("if __name__ ==") :], '"import", "capture"', '"capture"')
    return (code + "\n" + inspect.getsource(window) + POLICY + main).encode()
