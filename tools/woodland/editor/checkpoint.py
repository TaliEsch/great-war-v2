"""Index a verified editor predecessor. Never present an intermediate as SHARED."""

import json

import numpy as np
from PIL import Image

from .dossier import (
    CTRL,
    MAPS,
    MOVE,
    SHARED,
    TERRITORY,
    WORK,
    alignment,
    inventory,
    manifest,
    movement,
    panel,
    preview,
    relief,
    require,
    screen,
    verify_regions,
)


def main():
    require(MAPS.resolve() == MAPS and not WORK.stat().st_mode & 0o077, "private clone required")
    relief(screen("roundtrip", "reopen") / "out.png")
    screen("tint", "tint")
    screen("control", "control")
    alignment(screen("grid", "grid") / "grid.png")
    inventory(CTRL, CTRL, 0)
    for tag, recipe, suffix in [
        ("three", "first", "THREE"),
        ("sixreg2", "second", "NAMED"),
        ("ring", "zone", "ZONED"),
        ("south5", "claims", "SOUTH"),
    ]:
        screen(tag, recipe)
        inventory(SHARED, suffix, 3 if tag == "three" else 6)
    movement(panel(WORK / "runs/ring/ring.png", MOVE))
    painted = panel(WORK / "runs/south5/allied2.png", TERRITORY)
    verify_regions(painted, 2)
    # An unsaved, abandoned third-region trial. Inspect only its input
    # and original panel before selecting a further claim.
    run = WORK / "runs/north9"
    require("V2_WAIST_00.ted - V2_WAIST_00_SOUTH.sob" in (run / "shared.txt").read_text(), "wrong reopen")
    require(np.array_equal(painted, panel(run / "before.png", TERRITORY)), "reopen mismatch")
    result = manifest("SOUTH")
    with Image.open(result["files"][-1]["source"]) as tga:
        require(np.array_equal(np.asarray(tga), np.asarray(preview())), "preview drift")
    with (WORK / "south-checkpoint.json").open("x") as f:
        json.dump(result, f, indent=2)
        f.write("\n")


if __name__ == "__main__":
    main()
