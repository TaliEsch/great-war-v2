"""Inert source for the Copy 2 stager. Only the reviewed render runs on the host."""

# Match the deployed pair, not whichever source happens to be current at render time.
# test_peer_pins checks both digests before a new release.
PEER = """def shadow_sample(watch):
    require(watch["game_state"]() == "closed")
    service = subprocess.run(["systemctl", "--user", "is-active", "copy2-watch.service"],
                             capture_output=True, text=True, check=False, timeout=1)
    require(not service.stderr and (service.returncode, service.stdout.strip()) in
            ((3, "inactive"), (3, "failed"), (4, "unknown"), (4, "inactive")))
    require(not os.path.lexists(HOST / "tester2/.operator.sock"))
    pair, launchers, scopes = watch["sample"](HOST)
    require(not launchers)
    if pair is None:
        require(not scopes)
        grid_idle()
        return None
    require(scopes == (pair[0],))
    run = watch["P"]["permit"](HOST, "1")
    servers = subprocess.run(["pgrep", "-u", str(os.getuid()), "-x", "wineserver(32|64)?"],
                             check=False, capture_output=True, timeout=1)
    require(servers.returncode == 0 and not servers.stderr)
    require(re.fullmatch(rb"(?:[1-9][0-9]*\\n)+", servers.stdout))
    for pid in servers.stdout.split():
        require((Path("/proc") / pid.decode("ascii") / "ns/net").stat().st_ino == pair[5])
    return pair, run, servers.stdout


def shadow_peer():
    source = HOST / "second_watch.py"
    require(digest(regular(source, 65536)) == "7f5a255ca77258382c65a51b956e2f195cf4626bdb4cdddc8f19357f8a896b11")
    progress = regular(HOST / "progress.py", 65536)
    require(digest(progress) == "1baf02cf148d47fd6c42867dcef2cb040d1542ef0174fe58ddc0fa8ea02ad6ac")
    watch = runpy.run_path(str(source))
    before = shadow_sample(watch)
    require(shadow_sample(watch) == before)
    return before[0] if before else None


"""
SETTINGS = """def shadow_match(record, source):
    meta = record["settings"]
    path = verify_settings_path()
    require(str(path) == meta["path"] and str(SETTINGS_BACKUP) == meta["backup"])
    raw = regular(source, MAX_SETTINGS_BYTES)
    require(len(raw) == meta["size"] and digest(raw) == meta["sha256"])
    return regular(path, MAX_SETTINGS_BYTES) == raw


def shadow_finish(record):
    # Never restore over the shared file. A prior attempt may have retired the backup.
    target = SETTINGS_BACKUP.with_name(SETTINGS_BACKUP.name + "." + record["run_id"])
    if os.path.lexists(SETTINGS_BACKUP):
        require(not os.path.lexists(target))
        same = shadow_match(record, SETTINGS_BACKUP)
        if same:
            SETTINGS_BACKUP.unlink()
        else:
            move(SETTINGS_BACKUP, target)
    elif os.path.lexists(target):
        shadow_match(record, target)
        same = False
    else:
        same = shadow_match(record, verify_settings_path())
        require(same)
    sync(SETTINGS_BACKUP.parent)
    return "shared settings unchanged" if same else "shared settings changed; backup retained: " + target.name


def shadow_ready(run, record):
    if run not in PICTURE_RUNS:
        return copy1_idle_status()[0]
    same = digest(repr(shadow_peer()).encode("ascii")) == record["shadow_peer"]
    return same and shadow_match(record, SETTINGS_BACKUP)


"""
