"""Render the one-run camera measurement from the paired field guard. Never deploy it."""

from tools.runner import shadow_guard
from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

PREVIOUS = "c097e127c92884faec59eb3d187d7fe8675d4887892317a30655aff1735fbf63"
# Full --live --mv-proof layout. No key, clock, provider or settings client.
SPEC = "6512d48cf77928ac3756d8b6c2230dc8dade5ec743d4ea1b5bf8c277bba2ade3"
# The paired stage predates the operator recovery changes. Bind this render to
# the reviewed reader and watcher without changing historical trial outputs.
WATCH = "adb1fe475da4e67c8d90d7e7aa6c6f4ad030b39a35fcb55f72befec529c54a4c"
READER = "416cd40e690df4510b91fa6cfc8f380df06f6cd846d535d43e831b0a34aecb0f"


def render(previous):
    require(digest(previous) == PREVIOUS)
    code = splice(
        previous.decode("ascii"),
        (
            (
                'PICTURE_RUNS = tuple("P254" + letter for letter in "cdefghijklmnopqrstuvwxyz")',
                'PICTURE_RUNS = ("P271a",)',
            ),
            (
                'require(args.run_id not in ("P243c", "P254a", "P254b"))',
                'require(args.run_id != "P243c" and not args.run_id.startswith("P254"))\n'
                '        require(not args.run_id.startswith("P271") or args.run_id in PICTURE_RUNS)',
            ),
            ('"trial_cycle_ms": "60000"}', '"trial_cycle_ms": "0", "mv_proof": "1"}'),
            (shadow_guard.SPEC, SPEC),
            ("ca2eda8fa26c049b8bcaa04a5ef9cc1242aaa4a0e27aaeb67329ba28f1a6eabe", WATCH),
            ("1baf02cf148d47fd6c42867dcef2cb040d1542ef0174fe58ddc0fa8ea02ad6ac", READER),
        ),
    )
    compile(code, "copy2-stage", "exec")
    return code.encode("ascii")
