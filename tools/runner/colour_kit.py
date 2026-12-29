"""Admit the fixed, private colour comparison. No add-on discovery or server changes."""

from tools.runner.bridge_baseline import (
    BRIDGE_ENTRY,
    BRIDGE_MODULES,
    NEUTRAL_TABLE,
    bridge_directory,
    bridge_names,
    bridge_read,
)
from tools.runner.grid_bundle import grid_pin
from tools.runner.guard_files import digest, require
from tools.runner.module_kit import MODULE_SPEC, module_order, module_spec

COLOUR_RUN = "P243d"
COLOUR_SPEC_COUNT = 6
COLOUR_SPECS = {}  # Pinned at render time from the reviewed spec tree.


def colour_order(server):
    return (
        *module_order(server),
        f"{BRIDGE_MODULES}/TGWV2_ClientGraphics.dll",
        f"{BRIDGE_MODULES}/client_graphics.spec",
    )


def colour_source(root, server, base, archive, approved):
    order = colour_order(server)
    bridge_directory(root, {BRIDGE_ENTRY, BRIDGE_MODULES, "pin", "examples"})
    bridge_directory(root / "examples", set())
    bridge_directory(root / BRIDGE_MODULES, bridge_names(order))
    files = {path: bridge_read(root / path) for path in order}
    require(all(raw.startswith(b"MZ") for path, raw in files.items() if path.endswith(".dll")))
    require(files[MODULE_SPEC] == module_spec(base))
    hashes = {name: digest(raw) for name, raw in files.items()}
    require(hashes[f"{BRIDGE_MODULES}/step2.maps"] == NEUTRAL_TABLE)
    specs = {path.split("/")[1]: sha for path, sha in hashes.items() if path.endswith(".spec") and path != MODULE_SPEC}
    require(len(specs) == COLOUR_SPEC_COUNT and specs == COLOUR_SPECS)
    pin = bridge_read(root / "pin", 0o400)
    require(digest(pin) == approved and pin == grid_pin(COLOUR_RUN, archive, hashes))
    return files
