"""Render private standard and Held Ground sessions from reviewed predecessor bytes, offline only."""

from pathlib import Path

from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

HERE = Path(__file__).resolve().parent
STANDARD = "96bc299bbf79610cdf540b9d0b5eaf6489ef6f23dfc0e700dace3af87e71fdf6"
HELD = "25027918c7b39dbc7df03799167ecc3ea44a58df7a2ddd59b2c39322fdb524d0"
INPUT = "3fce87b9d1ef39f975ca17e73c99094ec33484588661dd974bf4a76c1583566a"
SHOT = "16699e6b751b6edbe5d32fe94cd2040e67f2019381afa2504b8b63bbf942ba2b"

# Start before the first admission, under the runner locks. Never signal or bypass its drain.
START = """operator_socket=$evidence/.operator.sock
[[ ! -e $operator_socket && ! -L $operator_socket ]] || exit 75
finish_operator() {
    if [[ -n ${operator_pid:-} ]]; then
        if jobs -pr | grep -Fxq "$operator_pid"; then kill -TERM "$operator_pid" 2>/dev/null || :; fi
        wait "$operator_pid" 2>/dev/null || :
        operator_pid=
    fi
}
trap finish_operator EXIT
python3 -IB "$D/progress.py" watch 1 "${run##*/}" "$$" &
operator_pid=$!
for (( n=0; n<100; n++ )); do
    [[ ! -S $operator_socket ]] || break
    kill -0 "$operator_pid" 2>/dev/null || exit 75
    sleep .02
done
[[ -S $operator_socket ]] || exit 75
"""
CHECK = """    kill -0 "$operator_pid" 2>/dev/null &&
        timeout -k 1 2 python3 -IB "$D/progress.py" check 1 "${run##*/}" "$operator_pid" || return 1
"""

POINT = """def operator_permit(expected=None, host=None):
    try:
        root = Path(sys.argv[0]).parent.resolve(strict=True) if host is None else host
        check = runpy.run_path(str(Path(__file__).resolve().with_name("progress.py")))
        check["permit"](root, "1", expected)
    except (OSError, ValueError):
        raise Blocked("operator stop or unavailable") from None


"""


def session(previous):
    require(digest(previous) in (STANDARD, HELD))
    start = "phase_id= size=0 progress=$SECONDS"
    check = "operator_active() {\n"
    lost = "echo 'BLOCKED: game closure unconfirmed, retaining guard for recovery'; exit 75"
    drained = "    if (( observing )) && ! finish_observation; then"
    text = previous.decode()
    failed_paths = 2  # failed drain or failed isolation teardown
    require(text.count(lost) == failed_paths)
    return splice(
        text.replace(lost, "finish_operator; " + lost),
        [
            (start, START + start),
            (check, check + CHECK),
            ("echo 'BLOCKED: snapshot incomplete'", "finish_operator; echo 'BLOCKED: snapshot incomplete'"),
            (drained, "    finish_operator\n" + drained),
        ],
    ).encode()


def controls(front, shot):
    require(digest(front) == INPUT and digest(shot) == SHOT)
    send = "def send(*args) -> None:"
    command = '    try:\n        command("xdotool", *args, display=display)'
    foreground = "def foreground(expected: str | None = None) -> str:\n"
    desktop = "    env = dict(os.environ)"
    capture = '        subprocess.run([gamescopectl, "screenshot", original],'
    return {
        "game-front-check": splice(
            front.decode(),
            [
                (send, POINT + send),
                (command, "    operator_permit()\n" + command),
                (foreground, foreground + "    operator_permit()\n"),
                (desktop, '    if args[:2] == ("xdotool", "windowactivate"):\n        operator_permit()\n' + desktop),
            ],
        ).encode(),
        "game-shot": splice(
            shot.decode(), [(capture, '        guard["operator_permit"](out.parent.name, host)\n' + capture)]
        ).encode(),
        "progress.py": (HERE / "progress.py").read_bytes(),
    }
