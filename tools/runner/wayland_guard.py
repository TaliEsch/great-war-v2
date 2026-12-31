"""Rebind only the P281a watcher pin after the two-seat compositor fix."""

from tools.runner import motion_guard, release_guard
from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

PREVIOUS = "cfbc7bbdc113809037d0ae12dea34378aade82458b8ad1f64865b4022c8038d1"


def render(previous):
    require(digest(previous) == PREVIOUS)
    code = splice(previous.decode("ascii"), ((motion_guard.WATCH, release_guard.WATCH),))
    compile(code, "copy2-stage", "exec")
    return code.encode("ascii")
