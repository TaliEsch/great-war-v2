"""Render a private Copy 2 guard candidate in memory. Never install the candidate or start a process."""

from pathlib import Path

from tools.runner.guard_files import digest, require

PREDECESSOR = "28c18ea844fdcfaddab055dec97a4b7718bd5f9e78067a9fbeadf5bb8f4a61f9"
STOCK_REPORTS = 3  # status, verify and uninstall
CLEAN_CHECKS = 2  # verify and uninstall already reject a stale backup


def splice(text, replacements):
    for old, new in replacements:
        require(text.count(old) == 1)
        text = text.replace(old, new)
    return text


RECOVERY = """def check_interrupted_stage():
    if os.path.lexists(STATE_FILE):
        return
    blockers = [path.name for path in (STAGE_DIR, SETTINGS_BACKUP) if os.path.lexists(path)]
    if blockers:
        raise ValueError(
            "no staging journal; blocked by " + ", ".join(blockers)
            + ". Pre-journal staging never touched live settings or game files. "
            "Keep both copies closed; request lead review to verify and quarantine these leftovers. "
            "Do not delete them or run uninstall."
        )


def cmd_install(bundle, run_id, mod_zip, mod_sha, bridge_pin_sha=None):
    check_interrupted_stage()
    try:
        return publish(bundle, run_id, mod_zip, mod_sha, bridge_pin_sha)
    except Exception:
        check_interrupted_stage()
        raise


"""

ADMIT = """    if bridge_pin_sha is None:
        payload = read_bundle_manifest(bundle)
    else:
        require(mod_zip is None and mod_sha is None and copy1_idle_status()[0])
        require(not any(mods_dir.iterdir()))
        payload = bridge_bundle(bundle, STEP4_LIBS, run_id, bridge_pin_sha)
"""

LOGS = r"""    if bridge_pin_sha is not None:
        bridge_directory(log_dir.parent)
        require(not os.path.lexists(log_dir))
        require(len("Z:" + str(log_dir) + "\\client-step4-4294967295.log") < MAX_PATH)
    log_dir.mkdir(mode=PRIVATE, exist_ok=bridge_pin_sha is None)
"""

VERIFY = """    if bridge_record(record, STEP4_LIBS) is not None:
        require(RUN_ID_RE.fullmatch(record["run_id"]))
        require(copy1_idle_status()[0] and not any(mods_dir.iterdir()))
        require(identity(game / MODULES) == record["slot_ids"][MODULES])
        require(not os.path.lexists(STAGE_DIR))
        log = COPY2_EVIDENCE / record["run_id"] / "loader"
        require(str(log) == record["log_dir"] and identity(log) == record["bridge_log_id"])
        bridge_directory(log, set())
        bridge_check(game, STEP4_LIBS, record)
        win_path = "Z:" + str(log).replace("/", "\\\\")
        marker = f"enable=1\\nstep=4\\nrun_id={record['run_id']}\\nlog_dir={win_path}\\n"
        require(bridge_read(game / MARKER) == marker.encode("ascii"))
"""

WITHDRAW = """    baseline = bridge_record(record, STEP4_LIBS) is not None
    if baseline:
        bridge_directory(STAGE_DIR)
"""


def _install(code):
    return splice(
        code,
        (
            ("def cmd_install(", RECOVERY + "def publish("),
            ("mod_sha: str | None) -> int:", "mod_sha: str | None, bridge_pin_sha=None) -> int:"),
            ("    payload = read_bundle_manifest(bundle)\n    settings_meta = backup_settings()\n", ADMIT),
            (
                "    log_dir.parent.mkdir(mode=PRIVATE, parents=True, exist_ok=True)",
                """    if bridge_pin_sha is not None:
        bridge_directory(COPY2_EVIDENCE)
    log_dir.parent.mkdir(mode=PRIVATE, parents=True, exist_ok=True)""",
            ),
            ("    log_dir.mkdir(mode=PRIVATE, exist_ok=True)\n", LOGS),
            (
                "    STAGE_DIR.mkdir(mode=PRIVATE)\n",
                "    settings_meta = backup_settings()\n    STAGE_DIR.mkdir(mode=PRIVATE)\n",
            ),
            ("for rel in (*STEP4_LIBS, MARKER)", "for rel in payload"),
            (
                "        for slot in SLOTS:\n            move(",
                """        for slot in SLOTS:
            if bridge_pin_sha is not None and slot == ENTRY:
                bridge_directory(log_dir, set())
                require(identity(log_dir) == record["bridge_log_id"])
                require(identity(game / MODULES) == record["slot_ids"][MODULES])
                bridge_directory(game / MODULES, bridge_names(bridge_order(STEP4_LIBS)))
                require(not any(mods_dir.iterdir()) and copy1_idle_status()[0])
                for rel, meta in staged_loader.items():
                    leaf = (STAGE_DIR if rel == ENTRY else game) / rel
                    require([*identity(leaf), digest(bridge_read(leaf))] == meta)
            move(""",
            ),
            (
                "        write_exclusive(STATE_FILE,",
                """        if bridge_pin_sha is not None:
            record["bridge_pin"] = bridge_pin_sha
            record["bridge_log_id"] = identity(log_dir)
            bridge_check(STAGE_DIR, STEP4_LIBS, record)
        write_exclusive(STATE_FILE,""",
            ),
            (
                "        if not os.path.lexists(STATE_FILE):",
                "        if bridge_pin_sha is None and not os.path.lexists(STATE_FILE):",
            ),
            (
                "    for rel, want in mod_files.items():",
                """    if bridge_pin_sha is not None:
        cmd_verify()
    for rel, want in mod_files.items():""",
            ),
        ),
    )


def _withdraw(code):
    return splice(
        code,
        (
            (
                '    for rel, meta in record["files"].items():\n        require([*identity(game',
                VERIFY + '    for rel, meta in record["files"].items():\n        require([*identity(game',
            ),
            ("    # Withdraw version.dll FIRST", WITHDRAW + "    # Withdraw version.dll FIRST"),
            (
                '    if record["mod_tops"]:',
                """    if baseline:
        bridge_check(STAGE_DIR, STEP4_LIBS, record)
        bridge_directory(STAGE_DIR, SLOTS)
        require(not any(mods_dir.iterdir()))
    if record["mod_tops"]:""",
            ),
            (
                "    if c1_idle:",
                """    if baseline:
        require(c1_idle)
    if c1_idle:""",
            ),
            (
                "    shutil.rmtree(STAGE_DIR)\n",
                """    if baseline:
        bridge_discard(STAGE_DIR, record["files"])
    else:
        shutil.rmtree(STAGE_DIR)
""",
            ),
            (
                """    if os.path.lexists(tmp_dst):
        tmp_dst.unlink()
    try:
        write_exclusive(tmp_dst, backup_bytes, mode=orig_mode)
        os.replace(tmp_dst, settings_path)
        sync(settings_path.parent)
    finally:
        if os.path.lexists(tmp_dst):
            tmp_dst.unlink()""",
                """    if os.path.lexists(tmp_dst):
        raise ValueError(
            f"settings restore blocked by {tmp_dst.name}; original still in {SETTINGS_BACKUP.name}. "
            "Keep both copies closed; request lead review of the temporary file before retrying uninstall."
        )
    write_exclusive(tmp_dst, backup_bytes, mode=orig_mode)
    require(regular(tmp_dst, MAX_SETTINGS_BYTES) == backup_bytes)
    os.replace(tmp_dst, settings_path)
    sync(settings_path.parent)""",
            ),
        ),
    )


def render(original):
    require(digest(original) == PREDECESSOR)
    source = Path(__file__).with_name("bridge_baseline.py").read_text()
    checks = 'directory = FILES["directory"]\n' + source[source.index("NEUTRAL_TABLE =") :]
    code = splice(
        original.decode(),
        (
            ("def read_bundle_manifest(", checks + "\n\ndef read_bundle_manifest("),
            (
                "    args = parser.parse_args(argv)",
                """    ins.add_argument("--bridge-pin-sha256")
    args = parser.parse_args(argv)""",
            ),
            (
                "        if args.loader_only:",
                """        if args.bridge_pin_sha256 is not None:
            require(args.loader_only and SHA256_RE.fullmatch(args.bridge_pin_sha256))
            require(args.bundle == args.bundle.resolve(strict=True))
        if args.loader_only:""",
            ),
            ("            args.mod_sha256,\n", "            args.mod_sha256,\n            args.bridge_pin_sha256,\n"),
        ),
    )
    code = _withdraw(_install(code))
    clean = "        check_stock_inventory(game, expect_installed=False)"
    former = "        require(not os.path.lexists(SETTINGS_BACKUP))\n" + clean
    require(code.count(former) == CLEAN_CHECKS)
    code = code.replace(former, clean)
    require(code.count(clean) == STOCK_REPORTS)
    return code.replace(clean, "        check_interrupted_stage()\n" + clean).encode()
