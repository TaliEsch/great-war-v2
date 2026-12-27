"""Source inserted only into the pinned private stager. No direct path or process access on import."""

SELECTION = r"""
def grid_idle():
    ensure_copy2_idle()
    require(copy1_idle_status()[0])
    # Fail conservatively even for a Wine server that belongs to another prefix.
    args = ["pgrep", "-u", str(os.getuid()), "-x", "wineserver(32|64)?"]
    check = subprocess.run(args, capture_output=True, check=False)
    require(check.returncode == 1 and not check.stderr)


def grid_registry():
    root = _check_no_symlinks_under(COPY2_ROOT, COPY2_ROOT / "pfx")
    # Wine creates a group-writable prefix inside the private Copy 2 root.
    # Do not relax directory() for any other path or any other mode of the stager.
    bridge_directory(COPY2_ROOT)
    st = root.lstat()
    require(stat.S_ISDIR(st.st_mode) and st.st_uid == os.getuid())
    require(COPY2_ROOT.lstat().st_gid == st.st_gid == os.getgid())
    require(stat.S_IMODE(st.st_mode) in (0o700, 0o750, 0o755, 0o775))
    path = root / "user.reg"
    data = regular(path, GRID_REG_LIMIT)
    perms = stat.S_IMODE(path.lstat().st_mode)
    require(path.lstat().st_gid == os.getgid() and perms in (0o600, 0o644, 0o664))
    return path, data, perms


def grid_off():
    return grid_disabled(grid_registry()[1])


def grid_reset(record, unexpected):
    grid_idle()
    path, data, mode = grid_registry()
    _, _, _, count = grid_section(data)
    print(f"EnabledModCount={count}")
    if not count:
        return
    require(unexpected)
    patched = grid_repaired(data, record["grid_off"].encode("ascii"))
    prior = path.with_name(".grid-before-" + record["run_id"])
    new = path.with_name(".grid-restore-" + record["run_id"])
    for target, raw, perms in ((prior, data, 0o600), (new, patched, mode)):
        if not os.path.lexists(target):
            write_exclusive(target, raw, mode=perms)
        require(regular(target, GRID_REG_LIMIT) == raw and stat.S_IMODE(target.lstat().st_mode) == perms)
        require(target.lstat().st_gid == os.getgid())
    grid_idle()
    require(grid_registry() == (path, data, mode))
    os.replace(new, path)
    sync(path.parent)
    require(grid_registry() == (path, patched, mode))
    require(grid_off() == record["grid_off"].encode("ascii"))
    print("EnabledModCount=0")
"""

WITHDRAW = r"""
def grid_settings(meta):
    path = verify_settings_path()
    require(str(path) == meta["path"] and str(SETTINGS_BACKUP) == meta["backup"])
    require(type(meta["mode"]) is int and 0 <= meta["mode"] <= 0o777)
    if os.path.lexists(SETTINGS_BACKUP):
        raw = regular(SETTINGS_BACKUP, MAX_SETTINGS_BYTES)
        require(len(raw) == meta["size"] and digest(raw) == meta["sha256"])
        temp = path.with_name(f".{path.name}.copy2-restore.tmp")
        if not os.path.lexists(temp):
            write_exclusive(temp, raw, mode=meta["mode"])
        require(regular(temp, MAX_SETTINGS_BYTES) == raw and stat.S_IMODE(temp.lstat().st_mode) == meta["mode"])
        grid_idle()
        os.replace(temp, path)
        sync(path.parent)
    require(digest(regular(path, MAX_SETTINGS_BYTES)) == meta["sha256"])
    require(stat.S_IMODE(path.lstat().st_mode) == meta["mode"])
    if os.path.lexists(SETTINGS_BACKUP):
        SETTINGS_BACKUP.unlink()
        sync(COPY2_ROOT)


def grid_pull(live, dest, expected):
    if os.path.lexists(live):
        require(identity(live) == expected)
        move(live, dest)
    require(not os.path.lexists(live) and identity(dest) == expected)


def grid_uninstall(game, mods, record, unexpected):
    ensure_copy2_idle()
    if os.path.lexists(game / ENTRY):
        STAGE_DIR.mkdir(mode=PRIVATE, exist_ok=True)
        bridge_directory(STAGE_DIR)
        grid_pull(game / ENTRY, STAGE_DIR / ENTRY, record["slot_ids"][ENTRY])
    # A missing log must not strand the marker, mod, settings or selection. A late retry
    # after the rename is the only case where the journal's evidence path is needed here.
    root = STAGE_DIR
    if not os.path.lexists(root):
        retired = grid_log(record).parent / "withdrawn"
        require(os.path.lexists(retired))
        root = retired
    bridge_directory(root)
    for slot in reversed(SLOTS):
        grid_pull(game / slot, root / slot, record["slot_ids"][slot])
    require(check_stock_inventory(game, expect_installed=False) == record["stock"])
    trees = root / "mods"
    trees.mkdir(mode=PRIVATE, exist_ok=True)
    bridge_directory(trees)
    grid_pull(mods / GRID_MOD, trees / GRID_MOD, record["mod_slot_ids"][GRID_MOD])
    require(not any(mods.iterdir()))
    grid_idle()
    grid_settings(record["settings"])
    grid_reset(record, unexpected)
    log = grid_log(record)
    retired = log.parent / "withdrawn"
    bridge_directory(root, (*SLOTS, "mods"))
    grid_check(root, trees, record, log, root)
    if root != retired:
        move(root, retired)
    STATE_FILE.unlink()
    sync(COPY2_ROOT)
    print("copy2-stage: grid withdrawn, STOCK, settings restored, EnabledModCount=0")
    return 0
"""
