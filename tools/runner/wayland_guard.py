"""Bind the new compositor watcher to either exact private stage, never deploy it."""

from tools.runner import motion_guard, release_guard
from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

PREVIOUS = "cfbc7bbdc113809037d0ae12dea34378aade82458b8ad1f64865b4022c8038d1"
MOTION = "c942448bfa518262407839e00a7087747f2cd8a27bb40a0ba39f1140def1ef3f"


def _bind(previous, expected, changes):
    require(digest(previous) == expected)
    code = splice(previous.decode("ascii"), ((motion_guard.WATCH, release_guard.WATCH), *changes))
    compile(code, "copy2-stage", "exec")
    return code.encode("ascii")


def render(previous):
    return _bind(previous, PREVIOUS, ())


def repeat(previous):
    return _bind(previous, MOTION, (('PICTURE_RUNS = ("P271a",)', 'PICTURE_RUNS = ("P271b",)'),))
