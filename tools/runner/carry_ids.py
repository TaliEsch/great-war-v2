"""Offline migration of the two pinned private Step 4 sources. No host paths or deployment."""

from tools.runner.guard_files import digest, require

SESSION = "18675ee815d3076a661b0d066ff302e9c59af8455f06bb0d6b06bbc2db878ac9"
EXTENSION = "ba678d04b0ecd145d05a1af03f5b8c1c94f65586597bbca47f84862d32ec01b9"

# Both validators see the complete run ID. Never accept a cross-series capture or load.
RUN = "P10[89][a-z]?"
FIXTURE = "P10[89]-[A-Z0-9-]{1,32}"
SHELL_ID = """
    carry_id=${run##*/}
    [[ $carry_id =~ ^P10[89][a-z]?$ ]] || exit 2
    [[ -z $name || ${name%%-*} == "${carry_id:0:4}" ]] || exit 2
    for reserved in "$D/.step4-$carry_id" "$run/loader" "$run/log" "$run/engine.sha256" "$run/engine.partial"; do
        [[ ! -e $reserved && ! -L $reserved ]] || exit 2
    done
    if [[ -n $name ]]; then
        [[ ! -L $evidence/fixtures ]] || exit 2
    fi
    if [[ $mode == --carryover-capture ]]; then
        [[ ! -e $evidence/fixtures/$name && ! -L $evidence/fixtures/$name ]] || exit 2
    fi
"""


def _replace(text, old, new):
    require(text.count(old) == 1)
    return text.replace(old, new)


def migrate(session, extension):
    """Produce the review pair only from the exact idle snapshots, never the public load-only pair."""
    require((digest(session), digest(extension)) == (SESSION, EXTENSION))
    return _pair(session.decode(), extension.decode())


def _pair(session, extension):
    check = " [[ ${run##*/} =~ ^P108[a-z]?$ ]] || exit 2; "
    script = _replace(session, check, SHELL_ID)
    script = _replace(script, "^P108-[A-Z0-9-]{1,32}$", f"^{FIXTURE}$")
    code = _replace(extension, '"P108[a-z]?"', f'"{RUN}"')
    old = 're.fullmatch(rb"P108-[A-Z0-9-]{1,32}", argv[5])'
    new = f'(re.fullmatch(rb"{FIXTURE}", argv[5]) if argv[5][:4] == run.name[:4].encode("ascii") else None)'
    return script.encode(), _replace(code, old, new).encode()


# A separate, temporary review pair, not additional modes on the P108/P109 pair.
# Bind the data, window and fixture together before the first guard transaction.
ARCHIVE = r"V2-TEST-recovery-[0-9a-f]{12}\.zip"
ARGS = rf"""    [[ $# == 3 && $2 == P109-M3A && ${{zip##*/}} =~ ^{ARCHIVE}$ ]] || exit 2"""
LIMIT = """if [[ $name == P109-M3A ]]; then
    [[ $mode == --carryover-capture && $minutes == 75 || $mode == --carryover-load && $minutes == 60 ]] || exit 2
elif [[ $minutes == 45 ]]; then"""
BIND = r"""if [[ $mode == --carryover-* ]]; then
    [[ $name == P109-M3A ]] || exit 2
    [[ $mode == --carryover-capture && ${run##*/} =~ ^P109[o-q]$ ||
       $mode == --carryover-load && ${run##*/} =~ ^P109[r-w]$ ]] || exit 2
elif [[ ${run##*/} =~ ^P109[o-w]$ || ${zip##*/} == V2-TEST-recovery-* ]]; then
    exit 2
fi
"""

# Derive the inotify deadline from the same parent command that authorizes this
# operation, not a new, untrusted argument. Removal must still work after loss of
# evidence or pin. No fixture or evidence recheck here during cleanup.
WINDOW = rf'''
def watch_seconds(step, run, argv):
    if step != 4:
        return 2100
    require(len(argv) == 8 and argv[2] == b"--mod" and argv[7] == b"")
    require(argv[5] == b"P109-M3A" and re.fullmatch(rb"{ARCHIVE}", argv[3].split(b"/")[-1]))
    if argv[4] == b"--carryover-capture":
        require(re.fullmatch("P109[o-q]", run.name) and argv[6] == b"75")
    else:
        require(argv[4] == b"--carryover-load" and re.fullmatch("P109[r-w]", run.name) and argv[6] == b"60")
    return (int(argv[6]) + 20) * 60

'''


def recovery(session, extension):
    """Only the M3a save and return may use Step 4 while this pair is staged."""
    raw, code = migrate(session, extension)
    return _recovery_shell(raw.decode()).encode(), _recovery_watch(code.decode()).encode()


def _recovery_shell(text):
    start = text.index("    [[ $# == 3 && $2 =~ ^P10[89]-")
    text = _replace(text, text[start : text.index("\n", start)], ARGS)
    text = _replace(text, "if [[ $minutes == 45 ]]; then", LIMIT)
    return _replace(text, "phase=$run/phase.log", BIND + "phase=$run/phase.log")


def _recovery_watch(text):
    text = _replace(text, f'"{RUN}"', '"P109[o-w]"')
    text = _replace(text, "def observe(fd, slots, control):", WINDOW + "def observe(fd, slots, control, seconds):")
    text = _replace(
        text,
        "# Allow up to a 30-minute run, a full shutdown and setup margin.",
        "# Validated caller window, including setup and shutdown.",
    )
    text = _replace(text, "deadline = time.monotonic() + 2100", "deadline = time.monotonic() + seconds")
    text = _replace(text, "def watch(self):", "def watch(self, seconds):")
    text = _replace(text, "observe(fd, slots, sys.stdin.buffer)", "observe(fd, slots, sys.stdin.buffer, seconds)")
    start = text.index("    if step == 4 and argv[4] in")
    text = _replace(
        text,
        text[start : text.index("    else:", start) + len("    else:")],
        "    seconds = watch_seconds(step, run, argv)\n    if step != 4:",
    )
    text = _replace(text, "\n\ndef main():", "    return seconds\n\n\ndef main():")
    text = _replace(text, "\n    caller(home, run, operation)", "\n    seconds = caller(home, run, operation)")
    return _replace(text, "trial.watch()", "trial.watch(seconds)")
