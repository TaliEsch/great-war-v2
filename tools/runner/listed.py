"""Offline migration for P135 or P211, never both. One kit; one new kept manual, never an import."""

import re
from pathlib import Path

from tools.runner import carry_ids as old
from tools.runner import july
from tools.runner.guard_files import digest, require

SESSION = "2e7c6345ed0ce7b7042b1ffab431c8359aedac84772fc599f95e5ae410906d9e"
ARCHIVE = "V2-TEST-verdun-0386ddbcd800.zip"
SEAL = "198c2a20fe60bf67821f9a4c0f8d382446cf97d1e0fdcf8b5d6cf8a18b561a14"
HOLD_ARCHIVE = "V2-TEST-holdline-88682d032a1f.zip"
HOLD_SEAL = "da4b2a755e2eeb39be70f46d3476113751dd9107f226c7b2261d63d2e8639ff5"
CLEAR = "unset TWWF_GUARD_B TWWF_GUARD_L TWWF_GUARD_K TWWF_GUARD_X TWWF_GUARD_Q TWWF_GUARD_NOLOCK TWWF_KEEP_MANUAL\n"
BIND = """[[ $expected == @seal@ ]] || exit 2
case ${run##*/}:$mode:$minutes in
    @series@[a-c]:--carryover-capture:@minutes@|@series@[d-f]:--carryover-load:75) ;;
    *) exit 2;;
esac
"""
VERIFY = """if [[ $mode == --carryover-load ]]; then
    "$D/game-fixture" verify "$name" "$zip" >/dev/null
    echo "listed fixture: $name verified"
fi"""
VISIT = """
def window(run):
    if re.fullmatch("@series@[a-c]", run):
        return b"--carryover-capture", b"@minutes@"
    if re.fullmatch("@series@[d-f]", run):
        return b"--carryover-load", b"75"
    raise ValueError("wrong German visit")
"""


def _visit(hold):
    require(isinstance(hold, bool))
    if hold:
        return "P211-HOLD", "holdline", HOLD_ARCHIVE, HOLD_SEAL, "90"
    return "P135-M4", "verdun", ARCHIVE, SEAL, "75"


def _bind(source, name, minutes):
    return source.replace("@series@", name.partition("-")[0]).replace("@minutes@", minutes)


def guards(session, extension, *, hold=False):
    """Bind a single Step 4 name, digest, operation, parent, run ID and time before staging."""
    require((digest(session), digest(extension)) == (SESSION, old.EXTENSION))
    name, label, archive, seal, minutes = _visit(hold)
    require(re.fullmatch("[a-f0-9]{64}", seal) and re.fullmatch(rf"V2-TEST-{label}-[a-f0-9]{{12}}\.zip", archive))
    series = name.partition("-")[0] + "[a-f]"
    raw, watch = old._pair(session.decode(), extension.decode())
    change = old._replace
    script = old._recovery_shell(raw.decode())
    script = change(script, "unset TWWF_GUARD_U ", CLEAR + "unset TWWF_GUARD_U ")
    script = change(script, old.ARGS, f"    [[ $# == 3 && $2 == {name} && ${{zip##*/}} == {archive} ]] || exit 2")
    script = change(
        script,
        old.LIMIT,
        f"if [[ $name == {name} ]]; then\n"
        f"    [[ $mode == --carryover-capture && $minutes == {minutes} || "
        "$mode == --carryover-load && $minutes == 75 ]] || exit 2\nelif [[ $minutes == 45 ]]; then",
    )
    script = change(script, "^P10[89][a-z]?$", f"^{series}$")
    script = change(script, old.BIND, _bind(BIND, name, minutes).replace("@seal@", seal))
    (line,) = (x for x in script.splitlines() if x.startswith("if [[ $mode == --save-fixture ||"))
    require(line.endswith("; fi"))
    script = change(script, line, VERIFY)
    script = change(
        script,
        'if "$D/game-fixture" capture "$name" "$zip" >/dev/null; then',
        'if "$D/game-fixture" capture "$name" "$zip" >/dev/null && "$guard" register "$name" >/dev/null; then',
    )
    code = change(watch.decode(), f'rb"{old.FIXTURE}"', f'rb"{name}"')
    code = change(old._recovery_watch(code), '"P109[o-w]"', f'"{series}"')
    if hold:
        code = change(code, 're.fullmatch(rb"[0-9a-f]{64}\\n", pin_bytes) is not None', f'pin_bytes == b"{seal}\\n"')
    deadline = july.WINDOW.replace("P132-M3B", name).replace("@archive@", archive)
    code = change(code, old.WINDOW, "\n" + _bind(VISIT, name, minutes) + deadline)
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


def fixture(original, *, hold=False):
    """Reuse exclusive publication, six-field receipt and the read-only kept-slot check."""
    require(digest(original) == july.FIXTURE)
    name, _, archive, seal, minutes = _visit(hold)
    base = Path(__file__).with_name("game-fixture").read_text()
    code = base[: base.index("def binding(")] + base[base.index("def saves(") : base.index("def import_save(")]
    code += base[base.index("def listed(") : base.index("def run(")]
    code = old._replace(code, '"kept-saves.txt")', '"kept-saves.txt", private=True)')
    code = old._replace(
        code,
        '    if os.environ.get("TWWF_KEEP_MANUAL") == "1":\n        require(save.endswith',
        "    require(save.endswith",
    )
    code = july.host_paths(code, original, dict(ARCHIVE=archive, SEAL=seal))
    main = old._replace(base[base.index("if __name__ ==") :], '"import", "capture"', '"capture"')
    return (code + "\n" + _bind(VISIT, name, minutes) + POLICY.replace("P135-M4", name) + main).encode()
