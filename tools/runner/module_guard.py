"""Render a menu-only, three-visit rehearsal from the reviewed Copy 2 grid guard. No host I/O."""

from pathlib import Path

from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

PREVIOUS_GRID = "fd53f0f2a1841131fb017e86e0d276e5ff88974233f9c0de2c00f9de4161f3a6"

MENU = r"""
MODULE_RUN = "P239a"
MODULE_LUA = "V2_TEST/Data/luaversions/current/lua/"
# Menu-only manifest: the seal uses plain _manifest with a General TEST title,
# not the illustrated campaign _test_identity. No TheGreatWar_Mod.jpg here.
MODULE_FILES = sorted([
    "V2_TEST/TheGreatWar_Mod.xml", "V2_TEST/Data/XML/ModConfig.xml", "V2_TEST/Data/Text/V2.csv",
    *(MODULE_LUA + name + ".lua" for name in (
        "SetupEmptyUI", "ModSettings/Registry", "ModSettings/ModStore", "ModSettings/Server",
        "ModSettings/Specs/Index", "UI/V2_UiCommon", "UI/V2_ModSettingsUI", "UI/V2_DllModsUI",
    )),
])


def module_prepare(args):
    require(args.run_id == MODULE_RUN)
    root = COPY2_EVIDENCE / MODULE_RUN
    payload, examples = module_source(args.bundle, STEP4_LIBS, root, args.mod_sha256, args.module_pin_sha256)
    log = grid_evidence(MODULE_RUN)
    bridge_directory(root, {"loader"})
    for group in ("store", "examples"):
        (root / group).mkdir(mode=PRIVATE)
    for number in MODULE_EXAMPLES:
        (root / "examples" / number).mkdir(mode=PRIVATE)
    for path, raw in examples.items():
        write_exclusive(root / path, raw, mode=0o600)
    require(examples == module_examples(root))
    return payload, log


def module_identity(root):
    require(root == COPY2_EVIDENCE / MODULE_RUN)
    for name in ("store", "examples"):
        bridge_directory(root / name)
    return {key: identity(root / key) for key in (".", "store", "examples")}


def module_archive_logs(log):
    files = {}
    clients = 0
    for path in log.iterdir():
        require(re.fullmatch(r"(?:client-)?step4-[0-9]+\.log", path.name))
        clients += path.name.startswith("client-")
        raw = regular(path, 16 << 20)
        require(raw)
        files[path.name] = digest(raw)
    require(clients and clients * 2 == len(files))
    return files


def module_store(root, visit):
    folder = root / "store"
    files = {path.name for path in folder.iterdir()}
    # No pending boot/client latch, failure sentinel, temporary file or extra preference.
    expected = {MODULE_CHOICES, MODULE_PREFS}
    if visit == 2:
        expected.add(MODULE_REPORT)
    require(files == expected)
    rows = {name: regular(folder / name, MODULE_STORE_LIMIT) for name in files}
    module_preferences(rows[MODULE_PREFS])
    module_choices(rows[MODULE_CHOICES], module_examples(root), visit == 1)
    if visit == 2:
        events = [line.partition(b" detail=")[0] for line in rows[MODULE_REPORT].splitlines()
                  if line.startswith(b"[TGWV2] mod=")]
        require(sorted(events) == [b"[TGWV2] mod=example_broken status=init_failed",
                                   b"[TGWV2] mod=example_hello status=loaded"])
    return rows


def module_checkpoint(visit):
    # Called only by the cold handback, under the same exclusive lock as install/uninstall.
    grid_idle()
    require(not os.path.lexists(STAGE_DIR))
    game, mods = verify_copy2_targets()
    record = json.loads(regular(STATE_FILE, 1 << 20))
    require("module_ids" in record and record["run_id"] == MODULE_RUN)
    require(identity(game) == record["root"] and identity(mods) == record["mods_root"])
    require(check_stock_inventory(game, expect_installed=True) == record["stock"])
    require(digest(regular(SETTINGS_BACKUP, MAX_SETTINGS_BYTES)) == record["settings"]["sha256"])
    require(grid_section(grid_registry()[1])[-1] == 1)
    log = grid_log(record)
    grid_check(game, mods, record, log, game)
    root = log.parent
    before = {"loader", "store", "examples"}
    if visit == 2:
        module_sealed(root / "visit1", record)
        before.add("visit1")
    bridge_directory(root, before)
    store = module_store(root, visit)
    logs = module_archive_logs(log)
    out = root / f"visit{visit}"
    out.mkdir(mode=PRIVATE)
    for leaf, raw in store.items():
        write_exclusive(out / leaf, raw, mode=0o600)
    for leaf in logs:
        move(log / leaf, out / leaf)
    bridge_directory(log, set())
    sums = logs | {name: digest(raw) for name, raw in store.items()}
    receipt = json.dumps([record["grid_pin"], sums], sort_keys=True).encode("ascii")
    write_exclusive(out / "sealed", receipt, mode=0o600)
    require(module_sealed(out, record) == sums)
    require(module_store(root, visit) == store)
    print(f"copy2-stage: menu visit {visit} CLOSED, archived {len(logs)} logs and private store snapshot")
    return 0


def module_sealed(folder, record):
    bridge_directory(folder)
    pin, sums = json.loads(bridge_read(folder / "sealed"))
    require(pin == record["grid_pin"] and isinstance(sums, dict) and MODULE_CHOICES in sums)
    bridge_directory(folder, {"sealed", *sums})
    require(all(digest(regular(folder / leaf, 16 << 20)) == sha for leaf, sha in sums.items()))
    return sums
"""


def _inventory():
    kit = Path(__file__).with_name("module_kit.py").read_text()
    start = "def grid_unpack(raw):"
    return (
        (start, kit[kit.index("MODULE_SPEC =") :] + "\n" + MENU + "\n\ndef grid_unpack(raw, expected=GRID_FILES):"),
        ("sorted((*GRID_FILES, *GRID_META))", "sorted((*expected, *GRID_META))"),
        ("def grid_archive(path, approved):", "def grid_archive(path, approved, expected=GRID_FILES):"),
        ("return grid_unpack(raw)", "return grid_unpack(raw, expected)"),
        ("def grid_mod_tree(folder, hashes):", "def grid_mod_tree(folder, hashes, expected=GRID_FILES):"),
        ("sorted(hashes) == list(GRID_FILES)", "sorted(hashes) == list(expected)"),
        (
            "    order = grid_order(STEP4_LIBS)",
            """    menu = "module_ids" in record
    order = module_order(STEP4_LIBS) if menu else grid_order(STEP4_LIBS)""",
        ),
        (
            '    require(digest(grid_pin(record["run_id"]',
            """    if menu:
        require(module_identity(log.parent) == record["module_ids"])
        hashes.update({name: digest(raw) for name, raw in module_examples(log.parent).items()})
    require(digest(grid_pin(record["run_id"]""",
        ),
        (
            'grid_mod_tree(mods / GRID_MOD, record["mod_files"])',
            'grid_mod_tree(mods / GRID_MOD, record["mod_files"], MODULE_FILES if menu else GRID_FILES)',
        ),
        (
            '    require(not os.path.lexists(log.parent / "withdrawn"))\n    require(identity(game)',
            """    if "module_ids" in record:
        bridge_directory(log.parent, {"store", "examples", "loader"})
        bridge_directory(log.parent / "store", set())
    require(not os.path.lexists(log.parent / "withdrawn"))
    require(identity(game)""",
        ),
    )


def _publish():
    sources = """    parts = grid_archive(args.mod, args.mod_sha256)
    payload = grid_loader(args.bundle, STEP4_LIBS, args.run_id, args.mod_sha256, args.grid_pin_sha256)
    log = grid_evidence(args.run_id)"""
    return (
        (
            sources,
            """    if args.module_pin_sha256 is not None:
        parts = grid_archive(args.mod, args.mod_sha256, MODULE_FILES)
        payload, log = module_prepare(args)
    else:
    """
            + sources.replace("\n", "\n    "),
        ),
        (
            '    bridge_directory(STAGE_DIR, (*SLOTS, "mods"))',
            """    if args.module_pin_sha256 is not None:
        record["module_ids"] = module_identity(log.parent)
    bridge_directory(STAGE_DIR, (*SLOTS, "mods"))""",
        ),
        (
            '    ins.add_argument("--grid-pin-sha256")',
            """    pins = ins.add_mutually_exclusive_group()
    pins.add_argument("--grid-pin-sha256")
    pins.add_argument("--module-pin-sha256")
    sub.add_parser("checkpoint").add_argument("visit", type=int, choices=(1, 2))""",
        ),
        (
            "        if args.grid_pin_sha256 is not None:",
            """        if args.cmd == "checkpoint":
            return module_checkpoint(args.visit)
        if args.module_pin_sha256 is not None:
            args.grid_pin_sha256 = args.module_pin_sha256
        if args.grid_pin_sha256 is not None:""",
        ),
        (
            'print("copy2-stage: verified live grid, V2_TEST only, EnabledModCount=0")',
            'print("copy2-stage: verified live menu, V2_TEST only, EnabledModCount=0" if "module_ids" in record '
            'else "copy2-stage: verified live grid, V2_TEST only, EnabledModCount=0")',
        ),
    )


def render(original):
    require(digest(original) == PREVIOUS_GRID)
    return splice(original.decode(), (*_inventory(), *_publish())).encode()


PREVIOUS_MENU = "5d8d2b7dde915786411d5a4d0b0c595ec2320c5b402fa6479a08b6ebe9fd774e"


def render_look(original):
    """Reserve fresh evidence for the corrected warning. Never reopen the three cold visits."""
    require(digest(original) == PREVIOUS_MENU)
    return splice(original.decode(), (('MODULE_RUN = "P239a"', 'MODULE_RUN = "P239b"'),)).encode()


PREVIOUS_LOOK = "57f3716f39507a972fc644d34c43ffac12c8fcb820dca4fa351bb8601ef1f651"

RESIDUAL_HELPER = r"""
def plain_mods_count():
    _, data, _ = grid_registry()
    _, _, _, count = grid_section(data)
    return count


def plain_check_mods_off(context: str) -> None:
    try:
        count = plain_mods_count()
    except Exception as exc:
        raise RuntimeError(
            f"{context}, FAIL-CLOSED: Copy 2 Mods registry missing/unreadable/malformed"
        ) from exc
    if count != 0:
        raise RuntimeError(
            f"{context}, FAIL-CLOSED: residual EnabledModCount={count} in Copy 2 Mods registry"
        )
"""

PLAIN_ALREADY_OLD = """    if not os.path.lexists(STATE_FILE):
        check_interrupted_stage()
        check_stock_inventory(game, expect_installed=False)
        print("copy2-stage: already uninstalled (Copy 2 STOCK byte-identical)")
        return 0"""

PLAIN_ALREADY_NEW = """    if not os.path.lexists(STATE_FILE):
        check_interrupted_stage()
        check_stock_inventory(game, expect_installed=False)
        ensure_copy2_idle()
        plain_check_mods_off("already uninstalled (Copy 2 STOCK byte-identical)")
        print("copy2-stage: already uninstalled (Copy 2 STOCK byte-identical, EnabledModCount=0)")
        return 0"""

PLAIN_DONE_OLD = """    STATE_FILE.unlink()
    sync(COPY2_ROOT)
    print(
        f"copy2-stage: uninstalled cleanly; Copy 2 STOCK byte-identical, slots & staged mods removed, "
        f"{settings_note}"
    )
    return 0"""

PLAIN_DONE_NEW = """    STATE_FILE.unlink()
    sync(COPY2_ROOT)
    ensure_copy2_idle()
    plain_check_mods_off(
        f"withdrawn (Copy 2 STOCK byte-identical, slots & staged mods removed, {settings_note})"
    )
    print(
        f"copy2-stage: uninstalled cleanly; Copy 2 STOCK byte-identical, slots & staged mods removed, "
        f"EnabledModCount=0, {settings_note}"
    )
    return 0"""


def render_residual_check(original):
    """Fail closed in plain cmd_uninstall if residual EnabledModCount != 0 or Mods registry is unreadable."""
    require(digest(original) == PREVIOUS_LOOK)
    replacements = (
        (
            "def cmd_uninstall(unexpected=False) -> int:",
            RESIDUAL_HELPER + "\n\ndef cmd_uninstall(unexpected=False) -> int:",
        ),
        (PLAIN_ALREADY_OLD, PLAIN_ALREADY_NEW),
        (PLAIN_DONE_OLD, PLAIN_DONE_NEW),
    )
    return splice(original.decode(), replacements).encode()


PREVIOUS_PLAIN = "2e6e0710a6bf02fcc2a6d02c268fa36b0064820c073596b39b42668e977eb93b"


def render_transaction(original):
    """Give the transactional tabs their own evidence after the failed warning visit."""
    require(digest(original) == PREVIOUS_PLAIN)
    return splice(original.decode(), (('MODULE_RUN = "P239b"', 'MODULE_RUN = "P239c"'),)).encode()
