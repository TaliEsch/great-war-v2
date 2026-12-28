"""Admit only the two private examples and the closed menu rehearsal. Never search for add-ons."""

import json

from tools.runner.bridge_baseline import (
    BRIDGE_ENTRY,
    BRIDGE_FIELDS,
    BRIDGE_MODULES,
    NEUTRAL_TABLE,
    bridge_directory,
    bridge_names,
    bridge_order,
    bridge_read,
    bridge_spec,
)
from tools.runner.grid_bundle import grid_pin
from tools.runner.guard_files import digest, require

MODULE_SPEC = f"{BRIDGE_MODULES}/workshop.spec"
MODULE_EXAMPLES = {
    "2001": ("example_hello", "TGWV2_ExampleHello.dll"),
    "2002": ("example_broken", "TGWV2_ExampleBroken.dll"),
}
MODULE_PATH_LIMIT = 200
MODULE_BUILD = 17044257
MODULE_STORE_LIMIT = 64 << 10
MODULE_PREFS = "mod_settings.json"
MODULE_REPORT = "loader-report.txt"
MODULE_CHOICES = "enabled_dlls.json"


def module_spec(base):
    win = "Z:" + str(base).replace("/", "\\")
    require(len(win + "\\examples") < MODULE_PATH_LIMIT and ".." not in win)
    return (f"schema=1\nstore_dir={win}\\store\nworkshop_root={win}\\examples\nallow_steam_restart=0\n").encode("ascii")


def module_order(server):
    return (*bridge_order(server), MODULE_SPEC)


def module_unique(pairs):
    require(len(dict(pairs)) == len(pairs))
    return dict(pairs)


def module_examples(root):
    bridge_directory(root / "examples", MODULE_EXAMPLES)
    out = {}
    for number, (name, dll) in MODULE_EXAMPLES.items():
        folder = root / "examples" / number
        bridge_directory(folder, (dll, "tgwv2_dll.json"))
        for leaf in (dll, "tgwv2_dll.json"):
            out[f"examples/{number}/{leaf}"] = bridge_read(folder / leaf)
        require(out[f"examples/{number}/{dll}"].startswith(b"MZ"))
        manifest = json.loads(out[f"examples/{number}/tgwv2_dll.json"].decode("utf8"), object_pairs_hook=module_unique)
        require(manifest["mod_id"] == name and manifest["dll"] == dll)
        require(type(manifest["target_build"]) is int and type(manifest["abi"]) is int)
        require(manifest["target_build"] == MODULE_BUILD and manifest["abi"] == 1)
        require(set(manifest) == {"mod_id", "name", "version", "dll", "target_build", "abi"})
    return dict(sorted(out.items()))


def module_source(root, server, base, archive, approved):
    bridge_directory(root, {BRIDGE_ENTRY, BRIDGE_MODULES, "pin", "examples"})
    order = module_order(server)
    bridge_directory(root / BRIDGE_MODULES, bridge_names(order))
    files = {path: bridge_read(root / path) for path in order}
    require(all(raw.startswith(b"MZ") for path, raw in files.items() if path.endswith(".dll")))
    require(files[MODULE_SPEC] == module_spec(base))
    require(digest(files[f"{BRIDGE_MODULES}/step2.maps"]) == NEUTRAL_TABLE)
    for leaf, expected in BRIDGE_FIELDS.items():
        live = {k: ("0" if k == "log_only" else v) for k, v in expected.items()}
        bridge_spec(files[f"{BRIDGE_MODULES}/{leaf}"], live)
    examples = module_examples(root)
    pin = bridge_read(root / "pin", 0o400)
    hashes = {key: digest(raw) for key, raw in (files | examples).items()}
    require(digest(pin) == approved and pin == grid_pin(base.name, archive, hashes))
    return files, examples


def module_choices(raw, examples, enabled):
    doc = json.loads(raw.decode("utf8"), object_pairs_hook=module_unique)
    require(set(doc) == {"mods"} and isinstance(doc["mods"], list))
    rows = module_unique([(row["workshop_id"], row) for row in doc["mods"]])
    require(set(rows) == {"0", *MODULE_EXAMPLES})
    require(rows["0"]["mod_id"] == "tgwv2_core" and rows["0"]["enabled"] is True and rows["0"]["status"] == "loaded")
    for number, (name, dll) in MODULE_EXAMPLES.items():
        row = rows[number]
        require(row["mod_id"] == name and row["enabled"] is enabled)
        require(row["sha256"] == digest(examples[f"examples/{number}/{dll}"]))
    # Requires the loader that disables an add-on on init refusal and the UI
    # that preserves that reason. Never work around an older loader by clicking it off.
    states = ("pending_on", "pending_on") if enabled else ("pending_off", "init_failed")
    require((rows["2001"]["status"], rows["2002"]["status"]) == states)


def module_preferences(raw):
    # Saving this tab also persists the warning choice. Never import a prior settings store.
    prefs = json.loads(raw.decode("utf8"), object_pairs_hook=module_unique)
    require(prefs == {"schema": 1, "ui": {"do_not_show_dll_warning": False}, "mods": {}})
    require(isinstance(prefs["schema"], int) and prefs["schema"] is not True)
    require(prefs["ui"]["do_not_show_dll_warning"] is False)
