"""Render the P243d private Copy 2 guard from the exact P243c predecessor. Never deploy."""

from pathlib import Path

from tools.runner.bridge_baseline import BRIDGE_FIELDS, bridge_spec
from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

PREVIOUS = "9955f13535669d8b3e5c5c1974bd65c474423732fe0476899dbab945998954aa"
HERE = Path(__file__).resolve().parent

COLD = """
def colour_prepare(args):
    root = COPY2_EVIDENCE / COLOUR_RUN
    require(args.run_id == COLOUR_RUN and not os.path.lexists(root))
    files = colour_source(args.bundle, STEP4_LIBS, root, args.mod_sha256, args.colour_pin_sha256)
    log = grid_evidence(COLOUR_RUN)
    for name in ("store", "examples"):
        (root / name).mkdir(mode=PRIVATE)
    return files, log


def colour_store(root, visit):
    bridge_directory(root / "store", {MODULE_PREFS})
    raw = regular(root / "store" / MODULE_PREFS, MODULE_STORE_LIMIT)
    require(raw == colour_preference(visit))
    return {MODULE_PREFS: raw}


def colour_sealed(folder, record, visit):
    bridge_directory(folder)
    pref = bridge_read(folder / MODULE_PREFS)
    require(pref == colour_preference(visit))
    names = {p.name for p in folder.iterdir()} - {MODULE_PREFS, "sealed"}
    sums = colour_logs(folder, names, visit) | {MODULE_PREFS: digest(pref)}
    require(bridge_read(folder / "sealed") == json.dumps([record["grid_pin"], sums], sort_keys=True).encode("ascii"))
    return sums


def colour_pull(game, root, record):
    if record["run_id"] == COLOUR_RUN:
        if not os.path.lexists(root / OPTION):
            picture_option(game, record)
            move(game / OPTION, root / OPTION)
        picture_option(root, record)
        picture_option(game)


def grid_members(record):
    return (*SLOTS, "mods", OPTION) if record["run_id"] == COLOUR_RUN else (*SLOTS, "mods")


"""


def _spec(name, data):
    fields = dict(BRIDGE_FIELDS.get(name, {}))
    if name == "client_graphics.spec":
        fields = {"schema": "1", "log_only": "1", "trial_toggle_vk": "0x0", "trial_cycle_ms": "0"}
    bridge_spec(data, fields)
    if name.startswith("client_"):
        fields["log_only"] = "0"
        data = data.replace(b"\nlog_only=1\n", b"\nlog_only=0\n")
    if name == "client_host.spec":
        fields["enable_graphics"] = "1"
        data += b"enable_graphics=1\n"
    bridge_spec(data, fields)
    return digest(data)


def _payload():
    folder = HERE.parents[1] / "engine/specs"
    names = ("step2", "bridge", "carryover", "client_host", "client_bridge", "client_graphics")
    specs = {name: _spec(name, (folder / name).read_bytes()) for name in (f"{leaf}.spec" for leaf in names)}
    kit = (HERE / "colour_kit.py").read_text()
    visit = (HERE / "colour_visit.py").read_text()
    source = kit[kit.index("COLOUR_RUN =") :] + "\n\n" + visit[visit.index("def colour_preference") :]
    return splice(source, (("COLOUR_SPECS = {}", f"COLOUR_SPECS = {specs!r}"),)) + "\n" + COLD


def _checkpoint(code):
    return splice(
        code,
        (
            ("def module_checkpoint(visit):", "def module_checkpoint(visit, colour=False):"),
            (
                'require("module_ids" in record and record["run_id"] == MODULE_RUN)',
                """require("module_ids" in record and record["run_id"] == (COLOUR_RUN if colour else MODULE_RUN))
    require(visit in ((1, 2, 3) if colour else (1, 2)))""",
            ),
            (
                "require(grid_section(grid_registry()[1])[-1] == 1)",
                "require(grid_section(grid_registry()[1])[-1] == int(visit != 3))",
            ),
            (
                """    if visit == 2:
        module_sealed(root / "visit1", record)
        before.add("visit1")""",
                """    for number in range(1, visit):
        name = f"visit{number}"
        if colour:
            colour_sealed(root / name, record, number)
        else:
            module_sealed(root / name, record)
        before.add(name)""",
            ),
            (
                """    store = module_store(root, visit)
    logs = module_archive_logs(log)""",
                """    snapshot = colour_store if colour else module_store
    store = snapshot(root, visit)
    logs = colour_logs(log, {p.name for p in log.iterdir()}, visit) if colour else module_archive_logs(log)""",
            ),
            (
                """    require(module_sealed(out, record) == sums)
    require(module_store(root, visit) == store)""",
                """    receipt_sums = colour_sealed(out, record, visit) if colour else module_sealed(out, record)
    require(receipt_sums == sums and snapshot(root, visit) == store)""",
            ),
        ),
    )


def _journal(code):
    return splice(
        code,
        (
            (
                'trial = record is not None and record["run_id"] == PICTURE_RUN',
                'trial = record is not None and record["run_id"] in (PICTURE_RUN, COLOUR_RUN)',
            ),
            (
                'require("bridge_pin" in record and bridge_read(path) == DX12)',
                """key = "grid_pin" if record["run_id"] == COLOUR_RUN else "bridge_pin"
        require(key in record and bridge_read(path) == DX12)""",
            ),
            ("def module_prepare(args):", _payload() + "def module_prepare(args):"),
            (
                "def module_identity(root):\n    require(root == COPY2_EVIDENCE / MODULE_RUN)",
                """def module_identity(root, run=MODULE_RUN):
    require(run in (MODULE_RUN, COLOUR_RUN) and root == COPY2_EVIDENCE / run)""",
            ),
            (
                "    order = module_order(STEP4_LIBS) if menu else grid_order(STEP4_LIBS)",
                """    colour = record["run_id"] == COLOUR_RUN
    order = module_order(STEP4_LIBS) if menu else grid_order(STEP4_LIBS)
    if colour:
        require(menu)
        order = colour_order(STEP4_LIBS)
        picture_option(game, record)
        bridge_directory(log.parent / "examples", set())""",
            ),
            (
                """        require(module_identity(log.parent) == record["module_ids"])
        hashes.update({name: digest(raw) for name, raw in module_examples(log.parent).items()})""",
                """        require(module_identity(log.parent, record["run_id"]) == record["module_ids"])
        if not colour:
            hashes.update({name: digest(raw) for name, raw in module_examples(log.parent).items()})""",
            ),
            (
                """    if args.module_pin_sha256 is not None:
        record["module_ids"] = module_identity(log.parent)
    bridge_directory(STAGE_DIR, (*SLOTS, "mods"))""",
                """    if args.module_pin_sha256 is not None or args.run_id == COLOUR_RUN:
        record["module_ids"] = module_identity(log.parent, args.run_id)
    if args.run_id == COLOUR_RUN:
        write_exclusive(STAGE_DIR / OPTION, DX12, mode=0o600)
        record["dx12"] = [*identity(STAGE_DIR / OPTION), digest(DX12)]
    bridge_directory(STAGE_DIR, grid_members(record))""",
            ),
            (
                """    if args.module_pin_sha256 is not None:
        parts = grid_archive(args.mod, args.mod_sha256, MODULE_FILES)
        payload, log = module_prepare(args)""",
                """    if args.module_pin_sha256 is not None or args.run_id == COLOUR_RUN:
        parts = grid_archive(args.mod, args.mod_sha256, MODULE_FILES)
        payload, log = colour_prepare(args) if args.run_id == COLOUR_RUN else module_prepare(args)""",
            ),
            (
                """        if slot == ENTRY:
            grid_ready(game, mods, record, STAGE_DIR)""",
                """        if slot == ENTRY:
            if args.run_id == COLOUR_RUN:
                picture_option(game)
                move(STAGE_DIR / OPTION, game / OPTION)
            grid_ready(game, mods, record, STAGE_DIR)""",
            ),
            (
                "    bridge_directory(root)\n    for slot in reversed(SLOTS):",
                "    bridge_directory(root)\n    colour_pull(game, root, record)\n    for slot in reversed(SLOTS):",
            ),
            ('bridge_directory(root, (*SLOTS, "mods"))', "bridge_directory(root, grid_members(record))"),
        ),
    )


def render(previous):
    require(digest(previous) == PREVIOUS)
    code = _checkpoint(_journal(previous.decode("ascii")))
    return splice(
        code,
        (
            (
                '    pins.add_argument("--module-pin-sha256")',
                """    pins.add_argument("--module-pin-sha256")
    pins.add_argument("--colour-pin-sha256")
    sub.add_parser("colour-checkpoint").add_argument("visit", type=int, choices=(1, 2, 3))""",
            ),
            (
                "        require((args.run_id == PICTURE_RUN) == (args.graphics_pin_sha256 is not None))",
                """        require((args.run_id == PICTURE_RUN) == (args.graphics_pin_sha256 is not None))
        require((args.run_id == COLOUR_RUN) == (args.colour_pin_sha256 is not None))
        if args.colour_pin_sha256 is not None:
            require(args.bridge_pin_sha256 is None and not args.loader_only)
            args.grid_pin_sha256 = args.colour_pin_sha256""",
            ),
            (
                '        if args.cmd == "checkpoint":',
                """        if args.cmd == "colour-checkpoint":
            return module_checkpoint(args.visit, colour=True)
        if args.cmd == "checkpoint":""",
            ),
        ),
    ).encode("ascii")
