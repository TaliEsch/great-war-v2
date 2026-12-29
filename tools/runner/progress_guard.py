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
python3 -IB "$D/progress.py" watch 1 "${run##*/}" &
operator_pid=$!
for (( n=0; n<100; n++ )); do
    [[ ! -S $operator_socket ]] || break
    kill -0 "$operator_pid" 2>/dev/null || exit 75
    sleep .02
done
"""
CHECK = """    kill -0 "$operator_pid" 2>/dev/null &&
        timeout -k 1 2 python3 -IB "$D/progress.py" check 1 "${run##*/}" "$operator_pid" || return 1
"""

POINT = """def operator_permit(expected=None):
    root = Path(__file__).resolve().parent
    try:
        runpy.run_path(str(root / "progress.py"))["permit"](root, "1", expected)
    except (OSError, ValueError):
        raise Blocked("operator stop or unavailable") from None


"""


def session(previous):
    require(digest(previous) in (STANDARD, HELD))
    start = "phase_id= size=0 progress=$SECONDS"
    check = "operator_active() {\n"
    return splice(previous.decode(), [(start, START + start), (check, check + CHECK)]).encode()


def controls(front, shot):
    require(digest(front) == INPUT and digest(shot) == SHOT)
    send = "def send(*args) -> None:"
    command = '        command("xdotool", *args, display=display)'
    capture = '        subprocess.run([gamescopectl, "screenshot", original],'
    return {
        "game-front-check": splice(
            front.decode(), [(send, POINT + send), (command, "        operator_permit()\n" + command)]
        ).encode(),
        "game-shot": splice(
            shot.decode(), [(capture, '        guard["operator_permit"](out.parent.name)\n' + capture)]
        ).encode(),
        "progress.py": (HERE / "progress.py").read_bytes(),
    }
