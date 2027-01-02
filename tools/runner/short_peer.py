"""Offline, paired backport for P313b's two-second input guard, not the new launch protocol."""

from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

WATCH = "de8d2aa26cb268be1d01d7c438c96ff1bb0c5fda7efbc1037e11c23ddd1b7808"
STAGE = "d979a4ba2a0d15e7bbac42e8d94f834fb8a4ecb60947bdc20ce1bd48e1311a75"
PROBE = """def fingerprint(path):
    info = P["private"](path)
    return info.st_dev, info.st_ino, info.st_ctime_ns, info.st_size


def opening(root):
    # Only this first pre-input read can wait. Never retry a bad screen,
    # changed launch, permit failure, drain or inventory sample.
    active = root / ".game-run-active"
    display = root / ".game-session-screen"
    if os.path.lexists(display):
        return other(root), None
    try:
        marker = fingerprint(active)
    except FileNotFoundError:
        return other(root), None
    require(marker[-1] == 0 and 0 <= time.time_ns() - marker[2] <= START_SECONDS * 10**9)
    end = time.monotonic_ns() + 10**9
    while True:
        require(fingerprint(active) == marker)
        try:
            stamp = fingerprint(display)
        except FileNotFoundError:
            left = end - time.monotonic_ns()
            require(left > 0)
            time.sleep(min(left, 50_000_000) / 10**9)
            continue
        pair = other(root)
        require(pair and marker[2] <= stamp[2] <= time.time_ns() and time.monotonic_ns() < end)
        return pair, (marker, stamp)


"""
VERIFY = """    if waited:
        require((fingerprint(root / ".game-run-active"), fingerprint(root / ".game-session-screen")) == waited)
"""


def render(watch, stage):
    """Render both or neither. Keep the active stager bound to exactly this supervisor."""
    require(digest(watch) == WATCH and digest(stage) == STAGE)
    entry = "def screen(root, name, pid):"
    action = '    print(x.decode("ascii"), wayland.decode("ascii"))'
    watch = splice(
        watch.decode("utf8"),
        [
            (entry, PROBE + entry),
            ("    pair = other(root)\n    require(not pair", "    pair, waited = opening(root)\n    require(not pair"),
            (action, VERIFY + action),
        ],
    ).encode("utf8")
    stage = splice(stage.decode("utf8"), [(WATCH, digest(watch))]).encode("utf8")
    compile(watch, "second_watch.py", "exec")
    compile(stage, "copy2-stage", "exec")
    return watch, stage
