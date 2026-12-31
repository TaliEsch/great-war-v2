"""Render one timed contact-shadow trial from the exact motion stage. Never deploy it."""

from tools.runner import motion_guard
from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

PREVIOUS = "c942448bfa518262407839e00a7087747f2cd8a27bb40a0ba39f1140def1ef3f"
# --live --contact-trial --trial-cycle-ms=60000. No motion proof or hotkey.
SPEC = "e4d737bf1e05ab84b1e120f39c08033f94c94f4931ec00a53387ca8f2392182b"


def render(previous):
    require(digest(previous) == PREVIOUS)
    code = splice(
        previous.decode("ascii"),
        (
            ('PICTURE_RUNS = ("P271a",)', 'PICTURE_RUNS = ("P281a",)'),
            (
                'require(not args.run_id.startswith("P271") or args.run_id in PICTURE_RUNS)',
                'require(not args.run_id.startswith(("P271", "P281")) or args.run_id in PICTURE_RUNS)',
            ),
            ('"trial_cycle_ms": "0", "mv_proof": "1"}', '"trial_cycle_ms": "60000", "mv_proof": "0"}'),
            (motion_guard.SPEC, SPEC),
        ),
    )
    compile(code, "copy2-stage", "exec")
    return code.encode("ascii")
