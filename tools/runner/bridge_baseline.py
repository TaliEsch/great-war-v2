"""Data checks for the unmodded Held Ground UI rehearsal. No game paths or launcher."""

import stat

from tools.runner.guard_files import digest, directory, regular, require

# Standalone checks below also run in the private guard, with the same four file primitives.
# engine/specs/step2.maps is the single inert row: logging only, no campaign map swap.
NEUTRAL_TABLE = "76eda941fc11ae2f44e904c29e3cb58e832b55a94b2f0d6427837b2c02bb2aa8"
BRIDGE_MODULES = "tgwv2_modules"
BRIDGE_ENTRY = "version.dll"
BRIDGE_PRIVATE = 0o700
BRIDGE_ID_FIELDS = 2
BRIDGE_MARKER = "tgwv2_run.marker"
BRIDGE_FIELDS = {
    "step2.spec": {"schema": "2"},
    "bridge.spec": {"schema": "3", "log_only": "1"},
    "carryover.spec": {"schema": "7", "log_only": "1"},
    "client_bridge.spec": {"schema": "3", "log_only": "1"},
    "client_host.spec": {
        "schema": "1",
        "log_only": "1",
        "enable_bridge": "1",
        "enable_held_ground": "0",
        "enable_scars": "0",
    },
}


def bridge_order(server):
    return (*server, f"{BRIDGE_MODULES}/client_host.spec", f"{BRIDGE_MODULES}/client_bridge.spec")


def bridge_directory(root, members=None):
    require(directory(root) is not None and root.resolve(strict=True) == root)
    require(stat.S_IMODE(root.lstat().st_mode) == BRIDGE_PRIVATE)
    if members is not None:
        unknown = {path.name for path in root.iterdir()} ^ set(members)
        if unknown:
            raise ValueError(f"bridge inventory mismatch at {root.name}: {sorted(unknown)!r}")


def bridge_read(path, mode=0o600):
    require(stat.S_IMODE(path.lstat().st_mode) == mode)
    return regular(path, 16 << 20)


def bridge_spec(raw, expected):
    # speccheck separately validates every binary-specific field before kit approval.
    require(raw.endswith(b"\n") and b"\r" not in raw)
    fields = {}
    for line in raw[:-1].decode("ascii").split("\n"):
        key, sep, value = line.partition("=")
        require(sep and key.isidentifier() and key not in fields)
        require(value.isprintable() and value.strip() == value and value)
        fields[key] = value
    require(fields.get("build") == "17044257" and expected.items() <= fields.items())
    require(all(not key.startswith("enable_") or key in expected for key in fields))


def bridge_names(order):
    return {name.split("/")[1] for name in order if name != BRIDGE_ENTRY}


def bridge_inventory(root, order, staged=False):
    # A staged root may also contain the ordinary game files, checked by the stock guard.
    if not staged:
        bridge_directory(root, {BRIDGE_MODULES, BRIDGE_ENTRY, "pin"})
    bridge_directory(root / BRIDGE_MODULES, bridge_names(order))
    payload = {rel: bridge_read(root / rel) for rel in order}
    require(all(data.startswith(b"MZ") for rel, data in payload.items() if rel.endswith(".dll")))
    require(digest(payload[f"{BRIDGE_MODULES}/step2.maps"]) == NEUTRAL_TABLE)
    for name, expected in BRIDGE_FIELDS.items():
        bridge_spec(payload[f"{BRIDGE_MODULES}/{name}"], expected)
    return payload


def bridge_pin(payload, run_id):
    # A single canonical spelling also rejects aliases, blanks, duplicates and mixed line endings.
    header = f"{run_id} {'0' * 64}\n"
    return (header + "".join(f"{digest(data)}  {rel}\n" for rel, data in payload.items())).encode("ascii")


def bridge_bundle(root, server, run_id, approved):
    payload = bridge_inventory(root, bridge_order(server))
    pin = bridge_read(root / "pin", 0o400)
    require(digest(pin) == approved and pin == bridge_pin(payload, run_id))
    return payload


def bridge_record(record, server):
    approved = record.get("bridge_pin")
    require(("bridge_pin" in record) == ("bridge_log_id" in record) == (approved is not None))
    order = bridge_order(server) if approved is not None else server
    require(set(record["files"]) == {*order, BRIDGE_MARKER})
    if approved is not None:
        log_id = record["bridge_log_id"]
        require(isinstance(log_id, list) and len(log_id) == BRIDGE_ID_FIELDS)
        require(all(type(n) is int and n >= 0 for n in log_id))
        require(isinstance(approved, str) and len(approved) == len(NEUTRAL_TABLE))
        require(all(c in "0123456789abcdef" for c in approved))
        require(not record["mod_tops"] and not record["mod_files"] and not record["mod_slot_ids"])
        require(record["mod_zip"] is None and record["mod_sha256"] is None)
    return approved


def bridge_check(root, server, record):
    approved = bridge_record(record, server)
    if approved is not None:
        payload = bridge_inventory(root, bridge_order(server), staged=True)
        require(digest(bridge_pin(payload, record["run_id"])) == approved)
        bridge_read(root / BRIDGE_MARKER)


def bridge_discard(root, files):
    # Called only after entry-first withdrawal. No recursive deletion, even on a failed start.
    bridge_directory(root, {BRIDGE_ENTRY, BRIDGE_MARKER, BRIDGE_MODULES})
    modules = root / BRIDGE_MODULES
    members = set(files) - {BRIDGE_ENTRY, BRIDGE_MARKER}
    require(set(files) == members | {BRIDGE_ENTRY, BRIDGE_MARKER})
    names = {rel.removeprefix(f"{BRIDGE_MODULES}/") for rel in members}
    require(members == {f"{BRIDGE_MODULES}/{name}" for name in names})
    bridge_directory(modules, names)
    for rel in files:
        path = root / rel
        info = path.lstat()
        require([info.st_dev, info.st_ino, digest(bridge_read(path))] == files[rel])
    # Do not remove even the first member before the entire inventory agrees.
    for rel in files:
        (root / rel).unlink()
    modules.rmdir()
    root.rmdir()
