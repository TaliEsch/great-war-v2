"""Render (never deploy) one opt-in Bellicourt guard from an exact observer predecessor."""

from pathlib import Path

from tools.runner.bridge_guard import splice
from tools.runner.grid_recovery import SELECTION, WITHDRAW
from tools.runner.guard_files import digest, require

BASELINE = "aa0aae3d920f8df0ad95992b2f2243058a2169659e08aaa8af73a35fb8c54e78"

INSPECT = r"""
def grid_marker(run, log):
    win = "Z:" + str(log).replace("/", "\\")
    require(len(win + "\\client-step4-4294967295.log") < MAX_PATH)
    return f"enable=1\nstep=4\nrun_id={run}\nlog_dir={win}\n".encode("ascii")


def grid_log(record):
    run = record["run_id"]
    require(RUN_ID_RE.fullmatch(run) and record["step"] == 4 and record["hashes"] == STOCK)
    log = COPY2_EVIDENCE / run / "loader"
    require(str(log) == record["log_dir"] and identity(log) == record["grid_log_id"])
    for root in (COPY2_EVIDENCE, log.parent, log):
        bridge_directory(root)
    return log


def grid_check(game, mods, record, log, entry):
    order = grid_order(STEP4_LIBS)
    require(set(record["files"]) == {*order, MARKER})
    require(record["mod_tops"] == [GRID_MOD] and "bridge_pin" not in record)
    require(set(record["mod_slot_ids"]) == {GRID_MOD} and set(record["slot_ids"]) == set(SLOTS))
    require(identity(game / MODULES) == record["slot_ids"][MODULES])
    bridge_directory(game / MODULES, bridge_names(order))
    hashes = {}
    for rel in (*order, MARKER):
        path = (entry if rel == ENTRY else game) / rel
        raw = bridge_read(path)
        require([*identity(path), digest(raw)] == record["files"][rel])
        if rel in SLOTS:
            require(identity(path) == record["slot_ids"][rel])
        if rel == MARKER:
            require(raw == grid_marker(record["run_id"], log))
        else:
            hashes[rel] = digest(raw)
    require(digest(grid_pin(record["run_id"], record["mod_sha256"], hashes)) == record["grid_pin"])
    require([p.name for p in mods.iterdir()] == [GRID_MOD])
    require(identity(mods / GRID_MOD) == record["mod_slot_ids"][GRID_MOD])
    grid_mod_tree(mods / GRID_MOD, record["mod_files"])


def grid_ready(game, mods, record, entry):
    grid_idle()
    require(grid_off() == record["grid_off"].encode("ascii"))
    require(json.loads(regular(STATE_FILE, 1 << 20)) == record)
    log = grid_log(record)
    bridge_directory(log, set())
    require(not os.path.lexists(log.parent / "withdrawn"))
    require(identity(game) == record["root"] and identity(mods) == record["mods_root"])
    require(digest(regular(SETTINGS_BACKUP, MAX_SETTINGS_BYTES)) == record["settings"]["sha256"])
    require(digest(regular(verify_settings_path(), MAX_SETTINGS_BYTES)) == record["settings"]["sha256"])
    grid_check(game, mods, record, log, entry)
"""

PUBLISH = r"""
def grid_evidence(run):
    log = COPY2_EVIDENCE / run / "loader"
    for root in (COPY2_EVIDENCE, log.parent):
        root.mkdir(mode=PRIVATE, exist_ok=True)
        bridge_directory(root)
    require(not os.path.lexists(log.parent / "withdrawn"))
    log.mkdir(mode=PRIVATE)
    return log


def grid_stage(args, game, mods, stock, log, payload, parts, saved):
    STAGE_DIR.mkdir(mode=PRIVATE)
    trees = STAGE_DIR / "mods"
    trees.mkdir(mode=PRIVATE)
    for root, members in ((STAGE_DIR, payload), (trees, parts)):
        for name, raw in members.items():
            # Only names from the two closed inventories reach here. Create every
            # level privately, even if the caller supplied a permissive umask.
            for parent in reversed(Path(name).parents):
                path = root / parent
                path.mkdir(mode=PRIVATE, exist_ok=True)
                bridge_directory(path)
            write_exclusive(root / name, raw, mode=0o600)
    record = {
        "step": 4, "run_id": args.run_id, "grid_pin": args.grid_pin_sha256,
        "grid_off": saved.decode("ascii"), "log_dir": str(log), "grid_log_id": identity(log),
        "root": identity(game), "mods_root": identity(mods), "stock": stock, "hashes": STOCK,
        "files": {k: [*identity(STAGE_DIR / k), digest(v)] for k, v in payload.items()},
        "slot_ids": {k: identity(STAGE_DIR / k) for k in SLOTS},
        "mod_sha256": args.mod_sha256, "mod_tops": [GRID_MOD],
        "mod_slot_ids": {GRID_MOD: identity(trees / GRID_MOD)},
        "mod_files": {k: digest(v) for k, v in parts.items()}, "settings": backup_settings(),
    }
    bridge_directory(STAGE_DIR, (*SLOTS, "mods"))
    grid_check(STAGE_DIR, trees, record, log, STAGE_DIR)
    journal = STAGE_DIR / "staging.json"
    data = json.dumps(record, sort_keys=True).encode("ascii")
    write_exclusive(journal, data, mode=0o600)
    require(regular(journal, 1 << 20) == data)
    move(journal, STATE_FILE)
    return record


def grid_publish(args):
    check_interrupted_stage()
    require(not os.path.lexists(STATE_FILE))
    grid_idle()
    game, mods = verify_copy2_targets()
    stock = check_stock_inventory(game, expect_installed=False)
    require(not any(mods.iterdir()))
    saved = grid_off()
    parts = grid_archive(args.mod, args.mod_sha256)
    payload = grid_loader(args.bundle, STEP4_LIBS, args.run_id, args.mod_sha256, args.grid_pin_sha256)
    log = grid_evidence(args.run_id)
    payload[MARKER] = grid_marker(args.run_id, log)
    record = grid_stage(args, game, mods, stock, log, payload, parts, saved)
    move(STAGE_DIR / "mods" / GRID_MOD, mods / GRID_MOD)
    for slot in SLOTS:
        if slot == ENTRY:
            grid_ready(game, mods, record, STAGE_DIR)
        move(STAGE_DIR / slot, game / slot)
    (STAGE_DIR / "mods").rmdir()
    STAGE_DIR.rmdir()
    sync(COPY2_ROOT)
    return cmd_verify()


def grid_install(args):
    require(not args.loader_only and args.bridge_pin_sha256 is None)
    require(args.mod and args.mod_sha256 and SHA256_RE.fullmatch(args.mod_sha256))
    require(SHA256_RE.fullmatch(args.grid_pin_sha256) and RUN_ID_RE.fullmatch(args.run_id))
    require(args.bundle.resolve(strict=True) == args.bundle)
    require(not os.path.lexists(STATE_FILE))
    try:
        return grid_publish(args)
    except BaseException:
        if os.path.lexists(STATE_FILE):
            cmd_uninstall()
        check_interrupted_stage()
        raise
"""


def _insertions():
    sections = ["import io"]
    for name, start in (("grid_bundle", "GRID_MOD ="), ("grid_selection", "GRID_SECTION =")):
        source = Path(__file__).with_name(name + ".py").read_text()
        sections.append(source[source.index(start) :])
    return "\n\n".join((*sections, SELECTION, INSPECT, PUBLISH, WITHDRAW))


def render(original):
    require(digest(original) == BASELINE)
    verify = '    require(check_stock_inventory(game, expect_installed=True) == record["stock"])'
    withdraw = (
        "    STAGE_DIR.mkdir(mode=PRIVATE, exist_ok=True)\n    baseline = bridge_record(record, STEP4_LIBS) is not None"
    )
    args = "    args = parser.parse_args(argv)"
    replacements = (
        ("def read_bundle_manifest(", _insertions() + "\n\ndef read_bundle_manifest("),
        (
            verify,
            verify
            + """
    if "grid_pin" in record:
        require(not os.path.lexists(STAGE_DIR))
        grid_ready(game, mods_dir, record, game)
        print("copy2-stage: verified live grid, V2_TEST only, EnabledModCount=0")
        return 0""",
        ),
        ("def cmd_uninstall() -> int:", "def cmd_uninstall(unexpected=False) -> int:"),
        (
            withdraw,
            """    if "grid_pin" in record:
        return grid_uninstall(game, mods_dir, record, unexpected)
    require(not unexpected)
"""
            + withdraw,
        ),
        (
            '    sub.add_parser("uninstall")',
            '    sub.add_parser("uninstall").add_argument("--unexpected-grid-exit", action="store_true")',
        ),
        (args, '    ins.add_argument("--grid-pin-sha256")\n' + args),
        (
            """        if args.cmd == "uninstall":
            return cmd_uninstall()""",
            """        if args.cmd == "uninstall":
            return cmd_uninstall(args.unexpected_grid_exit)
        if args.grid_pin_sha256 is not None:
            return grid_install(args)""",
        ),
    )
    return splice(original.decode(), replacements).encode()
