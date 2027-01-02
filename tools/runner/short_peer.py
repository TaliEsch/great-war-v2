"""Offline, paired backport for the two-second P313b/c input guard, not the new launch protocol."""

from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

WATCH = "de8d2aa26cb268be1d01d7c438c96ff1bb0c5fda7efbc1037e11c23ddd1b7808"
STAGE = "d979a4ba2a0d15e7bbac42e8d94f834fb8a4ecb60947bdc20ce1bd48e1311a75"
PROBE = '''class Moving(ValueError):
    """An incomplete or changed peer, not a permission or validation failure."""


def markers(root):
    result = []
    for name in (".game-run-active", ".game-session-screen", ".game-session-net"):
        try:
            info = P["private"](root / name)
        except FileNotFoundError:
            result.append(None)
        else:
            result.append((info.st_dev, info.st_ino, info.st_ctime_ns))
    return tuple(result)


def observed(root, read):
    before = markers(root)
    try:
        return read(root)
    except FileNotFoundError as error:
        if markers(root) == before:
            raise
        raise Moving("peer vanished") from error


def settled(root, read, check):
    # Retry only a torn peer snapshot, never a refusal from the monitor.
    end = time.monotonic_ns() + 10**9
    retried = False
    while True:
        before = markers(root)
        if all(before) or not any(before):
            try:
                value = read()
            except Moving:
                pass
            else:
                if markers(root) == before:
                    require(not retried or time.monotonic_ns() < end)
                    return value
        retried = True
        check()
        left = end - time.monotonic_ns()
        require(left > 0)
        time.sleep(min(left, 50_000_000) / 10**9)
        require(time.monotonic_ns() < end)


'''
SCREEN = """    def check():
        P["permit"](root, "2", name, pid)

    def separate():
        pair = observed(root, other)
        require(not pair or (x != pair[0] and wayland != pair[1]))
        check()
        require(path.lstat().st_ctime_ns == info.st_ctime_ns)
        if observed(root, other) != pair:
            raise Moving("peer changed")

    settled(root, separate, check)"""
INVENTORY = """    def twice():
        before = observed(root, sample)
        after = observed(root, sample)
        if before[0] != after[0]:
            raise Moving("peer changed")
        require(after == before)
        return before

    before = settled(root, twice, lambda: None)"""


def render(watch, stage):
    """Render both or neither. Keep the active stager bound to exactly this supervisor."""
    require(digest(watch) == WATCH and digest(stage) == STAGE)
    entry = "def other(root):"
    watch = splice(
        watch.decode("utf8"),
        [
            (entry, PROBE + entry),
            ('raise ValueError("missing paired screen")', 'raise Moving("missing paired screen")'),
            ('raise ValueError("orphaned network marker")', 'raise Moving("orphaned network marker")'),
            ("    pair = other(root)\n    require(not pair or (x != pair[0] and wayland != pair[1]))\n", ""),
            (
                '    P["permit"](root, "2", name, pid)\n'
                "    require(path.lstat().st_ctime_ns == info.st_ctime_ns and other(root) == pair)",
                "\n" + SCREEN,
            ),
            ("    before = sample(root)\n    require(sample(root) == before)", INVENTORY),
        ],
    ).encode("utf8")
    stage = splice(stage.decode("utf8"), [(WATCH, digest(watch))]).encode("utf8")
    compile(watch, "second_watch.py", "exec")
    compile(stage, "copy2-stage", "exec")
    return watch, stage
