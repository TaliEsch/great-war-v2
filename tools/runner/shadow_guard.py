"""Render the P254a loader-only admission from the approved P243d stage. No installation."""

from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

PREVIOUS = "6a03a6447ef86d4023598974b4a6db0ea2d2f2a7801224f6a0046a9ac9136500"
# Full client_graphics.spec from Drop 2 rendered --live --trial-cycle-ms=60000.
# Pin the hook layout and both new shader identities, not just the trial clock.
SPEC = "58712da0146e8386552d7b8a9a85ae8d85fb8023c8c586827484d80196fc1537"


def render(previous):
    require(digest(previous) == PREVIOUS)
    code = splice(
        previous.decode("ascii"),
        (
            ('PICTURE_RUN = "P243c"', 'PICTURE_RUN = "P254a"'),
            (
                '"trial_toggle_vk": "0x0", "trial_cycle_ms": "15000"}',
                '"trial_toggle_vk": "0x0", "trial_cycle_ms": "60000"}\n'
                f'        require(digest(payload[order[-1]]) == "{SPEC}")',
            ),
            (
                "        require((args.run_id == PICTURE_RUN) == (args.graphics_pin_sha256 is not None))",
                '        require(args.run_id != "P243c")\n'
                "        require((args.run_id == PICTURE_RUN) == (args.graphics_pin_sha256 is not None))",
            ),
        ),
    )
    compile(code, "copy2-stage", "exec")
    return code.encode("ascii")


FIRST = "93fa5250609d1524a2fea6d45adf2c31445cb696561480f41e2273a66007c5ac"


def render_field(previous):
    """Retire the spent setup job even on the unpinned loader path."""
    require(digest(previous) == FIRST)
    code = splice(
        previous.decode("ascii"),
        (
            ('PICTURE_RUN = "P254a"', 'PICTURE_RUN = "P254b"'),
            ('require(args.run_id != "P243c")', 'require(args.run_id not in ("P243c", "P254a"))'),
        ),
    )
    compile(code, "copy2-stage", "exec")
    return code.encode("ascii")


FIELD = "b594aeb39b23a30524c68de5c048cb2dc195d561adde20b97ff9733e2a412086"


def render_capture(previous):
    """Advance the fixed slot once; never admit a spent ID as a plain loader."""
    require(digest(previous) == FIELD)
    code = splice(
        previous.decode("ascii"),
        (
            ('PICTURE_RUN = "P254b"', 'PICTURE_RUN = "P254c"'),
            (
                'require(args.run_id not in ("P243c", "P254a"))',
                'require(args.run_id not in ("P243c", "P254a", "P254b"))',
            ),
        ),
    )
    compile(code, "copy2-stage", "exec")
    return code.encode("ascii")
