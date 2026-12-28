"""Render the private P243b Copy 2 admission check in memory only. No install or launch."""

from pathlib import Path

from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

PREVIOUS = "0bc3e89858a4176258b9d69ed1a93ec001df50ac7db24cc9db84e89557508cc0"

PICTURE = r"""PICTURE_RUN = "P243b"
PICTURE_SPEC = "client_graphics.spec"
PICTURE_HOST = "@HOST_DIGEST@"


OPTION = "CommandLine.txt"
DX12 = b"DX12\n"


def picture_option(root, record=None):
    trial = record is not None and record["run_id"] == PICTURE_RUN
    names = {p.name for p in root.iterdir() if p.name.rstrip(" .").casefold() == OPTION.casefold()}
    require(names == ({OPTION} if trial else set()))
    if trial:
        path = root / OPTION
        require("bridge_pin" in record and bridge_read(path) == DX12)
        require(record["dx12"] == [*identity(path), digest(DX12)])
    elif record is not None:
        require("dx12" not in record)


def picture_pull(game, record):
    # Entry has already been withdrawn. A crash can leave the option on either side.
    if record["run_id"] == PICTURE_RUN:
        if not os.path.lexists(STAGE_DIR / OPTION):
            picture_option(game, record)
            move(game / OPTION, STAGE_DIR / OPTION)
        picture_option(STAGE_DIR, record)
    picture_option(game)


def picture_idle(run):
    if run == PICTURE_RUN:
        grid_idle()
        grid_off()


def bridge_order(server, run=None):
    if run == PICTURE_RUN:
        return (*server, f"{BRIDGE_MODULES}/client_host.spec",
                f"{BRIDGE_MODULES}/TGWV2_ClientGraphics.dll", f"{BRIDGE_MODULES}/{PICTURE_SPEC}")"""

SPECS = """    specs = BRIDGE_FIELDS
    if order[-1] == f"{BRIDGE_MODULES}/{PICTURE_SPEC}":
        host = payload[f"{BRIDGE_MODULES}/client_host.spec"]
        require(digest(host) == PICTURE_HOST)
        image = dict(line.split("=", 1) for line in host.decode("ascii").splitlines())["image_size"]
        specs = {k: v for k, v in specs.items() if not k.startswith("client_")}
        specs[PICTURE_SPEC] = {"schema": "1", "image_size": image, "log_only": "0",
                               "trial_toggle_vk": "0x0", "trial_cycle_ms": "15000"}
    for name, expected in specs.items():"""

# The bridge path already pins the ordered payload and log inode, excludes mods and
# publishes the entry last. Keep recovery usable even if an interrupted run left logs.
SELECT = """        require((args.run_id == PICTURE_RUN) == (args.graphics_pin_sha256 is not None))
        if args.graphics_pin_sha256 is not None:
            require(args.bridge_pin_sha256 is None and args.grid_pin_sha256 is None)
            require(args.module_pin_sha256 is None and args.mod is None and args.mod_sha256 is None)
            args.bridge_pin_sha256 = args.graphics_pin_sha256
        if args.bridge_pin_sha256 is not None:"""


def admission(code):
    # Match the FIRST statement after parsing, not a test in the later
    # dispatch under the staging lock. Reject even a single intervening line.
    preflight = '    args = parser.parse_args(argv)\n\n    if args.cmd == "install":\n'
    return splice(
        code,
        (
            (
                '    ins.add_argument("--bridge-pin-sha256")',
                '    ins.add_argument("--graphics-pin-sha256")\n    ins.add_argument("--bridge-pin-sha256")',
            ),
            (preflight + "        if args.bridge_pin_sha256 is not None:", preflight + SELECT),
        ),
    )


def render(previous):
    require(digest(previous) == PREVIOUS)
    base = Path(__file__).resolve().parents[2] / "engine/specs/client_host.spec"
    # Keep the build identity in its reviewed spec, not a second table in the runner.
    header, sep, _ = base.read_bytes().partition(b"\nlog_only=")
    fields = [line.partition(b"=")[0] for line in header.splitlines()]
    require(sep and fields == [b"schema", b"build", b"file_size", b"file_sha256", b"image_size"])
    trial = header + b"\nlog_only=0\nenable_bridge=0\nenable_held_ground=0\nenable_scars=0\nenable_graphics=1\n"
    code = splice(
        previous.decode("ascii"),
        (
            ("def bridge_order(server):", PICTURE.replace("@HOST_DIGEST@", digest(trial))),
            (
                "    reserved = {s.casefold() for s in (*SLOTS, *STOCK)}",
                """    picture_option(game, json.loads(regular(STATE_FILE, 1 << 20)) if expect_installed else None)
    reserved = {s.casefold() for s in (*SLOTS, *STOCK)}""",
            ),
            (
                "        write_exclusive(STATE_FILE,",
                """        if run_id == PICTURE_RUN:
            write_exclusive(STAGE_DIR / OPTION, DX12, mode=0o600)
            record["dx12"] = [*identity(STAGE_DIR / OPTION), digest(DX12)]
            picture_option(STAGE_DIR, record)
        write_exclusive(STATE_FILE,""",
            ),
            (
                "        for slot in SLOTS:\n            if bridge_pin_sha",
                """        if run_id == PICTURE_RUN:
            require(json.loads(regular(STATE_FILE, 1 << 20)) == record)
            picture_option(game)
            move(STAGE_DIR / OPTION, game / OPTION)
        for slot in SLOTS:
            if bridge_pin_sha""",
            ),
            (
                '    require(check_stock_inventory(game, expect_installed=False) == record["stock"])\n'
                "    for rel, meta",
                """    picture_pull(game, record)
    require(check_stock_inventory(game, expect_installed=False) == record["stock"])
    for rel, meta""",
            ),
            (
                "        bridge_directory(STAGE_DIR, SLOTS)",
                """        if record["run_id"] == PICTURE_RUN:
            bridge_directory(STAGE_DIR, (*SLOTS, OPTION))
        else:
            bridge_directory(STAGE_DIR, SLOTS)""",
            ),
            (
                '        bridge_discard(STAGE_DIR, record["files"])',
                """        if record["run_id"] == PICTURE_RUN:
            picture_option(STAGE_DIR, record)
            (STAGE_DIR / OPTION).unlink()
            sync(STAGE_DIR)
        bridge_discard(STAGE_DIR, record["files"])""",
            ),
            ("    for name, expected in BRIDGE_FIELDS.items():", SPECS),
            ("bridge_inventory(root, bridge_order(server))", "bridge_inventory(root, bridge_order(server, run_id))"),
            (
                "    order = bridge_order(server) if approved is not None else server",
                """    run = record["run_id"]
    require(run != PICTURE_RUN or approved is not None)
    order = bridge_order(server, run) if approved is not None else server""",
            ),
            ("bridge_order(server), staged=True", 'bridge_order(server, record["run_id"]), staged=True'),
            ("    if bridge_pin_sha is None:\n", "    picture_idle(run_id)\n    if bridge_pin_sha is None:\n"),
            (
                "                bridge_directory(game / MODULES, bridge_names(bridge_order(STEP4_LIBS)))",
                "                picture_idle(run_id)\n                picture_option(game, record)\n"
                "                bridge_directory(game / MODULES, bridge_names(bridge_order(STEP4_LIBS, run_id)))",
            ),
            (
                "        bridge_check(game, STEP4_LIBS, record)",
                '        picture_idle(record["run_id"])\n        bridge_check(game, STEP4_LIBS, record)',
            ),
        ),
    )
    return admission(code).encode("ascii")
