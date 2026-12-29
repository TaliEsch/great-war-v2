"""Render both reviewed launch paths together, offline. No deployment or game operations."""

from pathlib import Path

from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require
from tools.runner.second_guard import ARM

HERE = Path(__file__).resolve().parent
HELD = "370c532eb1efbf874eda8a4abacf87c91ca327c894e4dbcc6298c0963f12a961"
STANDARD = "a4835df344c981c223bee71db82c05a989be86d6c51ba042d7ae7bf398a1677d"
CONTROL = "ce4a4eb103f7ab84bded2314ca53a2b88e44cbce4c92a5d02effe20128d5db15"
CLEAR = "38a789d37c62c910713dc93e6e0e052dedc81ae6c087a43714c79460669fd1c9"
SHARED = "1baf02cf148d47fd6c42867dcef2cb040d1542ef0174fe58ddc0fa8ea02ad6ac"
WATCH = "ca2eda8fa26c049b8bcaa04a5ef9cc1242aaa4a0e27aaeb67329ba28f1a6eabe"
MODULES = (
    "quiet",
    "release_board",
    "seat",
    "seat_close",
    "seat_order",
    "seat_origin",
    "seat_peer",
    "seat_ticket",
    "seat_window",
)


def session(source, expected):
    require(expected in (HELD, STANDARD) and digest(source) == expected)
    before = "operator_socket=$evidence/.operator.sock"
    claim = 'python3 -IB "$D/seat.py" spend 1 "${run##*/}" "$minutes" "$zip" "$expected" "$mode" "$name" || exit 75'
    after = '    rm -- "$proof" "$flag" || exit 75'
    done = '    (( rc == 0 )) || exit "$rc"\n    python3 -IB "$D/seat.py" drain 1 "${run##*/}" || exit 75'
    return splice(source.decode(), [(before, claim + "\n" + before), (after, after + "\n" + done)]).encode()


def control(source):
    require(digest(source) == CONTROL)
    old = '  [[ $(state) = CLOSED ]] && timeout -k 1 5 python3 -IB "$W" idle "$job" || reject\n  M=$2'
    new = ARM.split("  serial\n")[1]
    check = "  [[ ! -e $D/tester2/.operator.sock && ! -L $D/tester2/.operator.sock ]] || reject"
    claim = '  python3 -IB "$D/seat.py" spend 2 "$job" "$M" || reject'
    return splice(source.decode(), [(old, new), (check, check + "\n" + claim)]).encode()


def clearance(source):
    require(digest(source) == CLEAR)
    old = '"$HOME/setup/copy2.sh" status 2>&1 | grep -q \'^CLOSED\'; say $? "copy 2 closed"'
    new = 'python3 -IB "$G/seat.py" preflight 1 "$run"; say $? "Copy 2 absent or paired, settled and attributed"'
    return splice(source.decode(), [(old, new)]).encode()


def watcher():
    raw = (HERE / "second_watch.py").read_bytes()
    require(digest(raw) == WATCH)
    after = "        drain(record)\n"
    proof = '        runpy.run_path(str(root / "seat.py"))["dispatch"](Path.home(), root, ["drain", "2", name])\n'
    return splice(raw.decode(), [(after, after + proof)]).encode()


def shared():
    raw = (HERE / "progress.py").read_bytes()
    require(digest(raw) == SHARED)
    source = raw.decode()
    start = source.index("    def consume(self, raw, start):")
    end = source.index("\n\nclass Record:", start)
    new = """    def consume(self, raw, start):
        self.guard["C"]["B"]["consume"](self, raw, start, self.header)

    def receipt(self, ids):
        if not hasattr(self, "guard"):
            self.guard = runpy.run_path(str(self.path.with_name("seat.py")))
        proof = self.guard["check_claim"](self.path.parent, self.who[-1], self.go.split()[2], ids)
        require(not hasattr(self, "header") or self.header == proof)
        self.header = proof
"""
    before = "            self.board.read(start)"
    return splice(
        source[:start] + new + source[end:], [(before, "            self.board.receipt(self.ids)\n" + before)]
    ).encode()


def render(held, standard, copy2, check):
    return {
        "game-session": session(held, HELD),
        "game-session.standard": session(standard, STANDARD),
        "copy2.sh": control(copy2),
        "run-clearance.sh": clearance(check),
        "second_watch.py": watcher(),
        "progress.py": shared(),
        **{f"{m}.py": (HERE / f"{m}.py").read_bytes() for m in MODULES},
    }
