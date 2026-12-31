"""Render timed contact-shadow trials from exact predecessors. Never deploy them."""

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


# Exact P281a stage after its paired Wayland update. Keep that historical route reproducible.
PAIRED = "8664c265e3972a39e4e9ca7bd78ec06c4d773a521d0b79be6c5550d6ea4bddf6"
STRENGTH_SPEC = "6be2491e5af0d381808558a2813a587cba8e325dd66d30f55165c98e47b47259"


def strength(previous):
    """P281b alone: 30 seconds per OFF/A/OFF/B phase, no other changes."""
    require(digest(previous) == PAIRED)
    code = splice(
        previous.decode("ascii"),
        (
            ('PICTURE_RUNS = ("P281a",)', 'PICTURE_RUNS = ("P281b",)'),
            ('"trial_cycle_ms": "60000", "mv_proof": "0"}', '"trial_cycle_ms": "30000", "mv_proof": "0"}'),
            (SPEC, STRENGTH_SPEC),
        ),
    )
    compile(code, "copy2-stage", "exec")
    return code.encode("ascii")
