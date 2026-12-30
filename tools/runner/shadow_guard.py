"""Render the P254a loader-only admission from the approved P243d stage. No installation."""

from tools.runner import shadow_peer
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


def family(source):
    """Keep the approved trial fixed. Give each fresh order its own canonical pin and log."""
    code = splice(
        source,
        (
            ('PICTURE_RUN = "P254b"', 'PICTURE_RUNS = tuple("P254" + letter for letter in "cdefghijklmnopqrstuvwxyz")'),
            (
                'require(args.run_id not in ("P243c", "P254a"))',
                'require(args.run_id not in ("P243c", "P254a", "P254b"))',
            ),
            ("require(run != PICTURE_RUN or approved", "require(run not in PICTURE_RUNS or approved"),
        ),
    )
    code = code.replace("(PICTURE_RUN, COLOUR_RUN)", "(*PICTURE_RUNS, COLOUR_RUN)")
    code = code.replace("== PICTURE_RUN", "in PICTURE_RUNS")
    require("PICTURE_RUN" not in code.replace("PICTURE_RUNS", ""))
    return code


def paired(source):
    """Open just the fixed graphics route to the already monitored campaign peer."""
    return splice(
        source,
        (
            ("def picture_idle(run):", shadow_peer.PEER + shadow_peer.SETTINGS + "def picture_idle(run):"),
            ("if run in PICTURE_RUNS:\n        grid_idle()", "if run in PICTURE_RUNS:\n        shadow_peer()"),
            (
                "    ensure_copy2_idle()\n    game, mods_dir = verify_copy2_targets()\n"
                "    before_stock = check_stock_inventory(game, expect_installed=False)\n    picture_idle(run_id)",
                """    if run_id in PICTURE_RUNS:
        peer = shadow_peer()
    else:
        ensure_copy2_idle()
    game, mods_dir = verify_copy2_targets()
    before_stock = check_stock_inventory(game, expect_installed=False)
    picture_idle(run_id)""",
            ),
            (
                "mod_sha is None and copy1_idle_status()[0]",
                "mod_sha is None and (run_id in PICTURE_RUNS or copy1_idle_status()[0])",
            ),
            (
                '            write_exclusive(STAGE_DIR / OPTION, DX12, mode=0o600)\n            record["dx12"]',
                """            record["shadow_peer"] = digest(repr(peer).encode("ascii"))
            write_exclusive(STAGE_DIR / OPTION, DX12, mode=0o600)
            record["dx12"]""",
            ),
            (
                "require(not any(mods_dir.iterdir()) and copy1_idle_status()[0])",
                "require(not any(mods_dir.iterdir()) and shadow_ready(run_id, record))",
            ),
            (
                "require(copy1_idle_status()[0] and not any(mods_dir.iterdir()))",
                'require(shadow_ready(record["run_id"], record) and not any(mods_dir.iterdir()))',
            ),
            (
                "    # Withdraw version.dll FIRST",
                '    if record["run_id"] in PICTURE_RUNS:\n        require(copy1_idle_status()[0])\n'
                "    # Withdraw version.dll FIRST",
            ),
            (
                '    if c1_idle:\n        restored_sha = restore_settings(record["settings"])',
                """    if record["run_id"] in PICTURE_RUNS:
        require(baseline and c1_idle)
        settings_note = shadow_finish(record)
    elif c1_idle:
        restored_sha = restore_settings(record["settings"])""",
            ),
        ),
    )


def render_capture(previous):
    require(digest(previous) == FIELD)
    code = paired(family(previous.decode("ascii")))
    compile(code, "copy2-stage", "exec")
    return code.encode("ascii")
