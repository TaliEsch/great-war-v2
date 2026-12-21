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
