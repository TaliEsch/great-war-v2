"""Check fresh soil, road contrast and water paint at the actual captured bank."""

import argparse
import json
from dataclasses import dataclass
from hashlib import sha256
from importlib import import_module
from pathlib import Path

import numpy as np

from tools.twwf.validation import require

from . import cpd, finish, ground_review, scene, ted, water_region

# Round 4 compares a single step in the finished diffuse colours and two
# 56-row strips of vertex colour, ending just before and after the step.
BAND, WHITE = 56, 255
# Same cyan thresholds as the layout probe: absolute blue, contrast to red
# and the tolerated offset to green. The water plane marks ponds with 4.
BLUE, CONTRAST, POND = 85, 18, 4
MAX_CHANGE, MAX_UNTINTED = 14, 20
COMPOSITION = "dd9d78be0d5c7aaeb074117fbe3b16a1d888bda6783af47662a459cedf5a7047"

COLOUR = "f521f99c174b317e40ac559027a287a33f249b509357575abf66e6bb946af8a2"
CALIBRATION = "ac17dbca41fe353dfd41347715470bface13119bcd7f785651d8688c9b0e6c6c"
SETTINGS = "color_model_calibration.json"


@dataclass(frozen=True)
class PaintView:
    """The colour probe reads only these bytes and the display name. Never stage this view."""

    name: str
    data: bytes

    def read_bytes(self):
        """Return a bank-oriented terrain for the original measurement functions."""
        return self.data


def transition(colours, vertices, rim, row):
    """Measure the matching pair of rows, not always 246/247 on the screen's lower half."""
    require(
        vertices.shape == colours.shape
        and vertices.shape[1] > 2 * rim > 0
        and rim + BAND < row <= len(vertices) - rim - BAND,
        "incomplete paint bands",
    )
    a, b = colours[row - 1 : row + 1, rim:-rim].astype(float)
    step = float(np.linalg.norm(a - b, axis=1).mean())
    white = (vertices[:, rim:-rim] == WHITE).all(axis=2)
    before = white[row - 1 - BAND : row - 1]
    after = white[row : row + BAND]
    bare = float(abs(before.mean() - after.mean()) * 100)
    return {"step_rgb": step, "white_change_pct": bare, "failed": not (step <= MAX_CHANGE and bare <= MAX_UNTINTED)}


def dry_ponds(bgra, dry, playable, start):
    """Test every newly playable dry cell including small layouts' first eight rows."""
    b, g, r = bgra[:, :, :3].astype(int).transpose(2, 0, 1)
    pond = (b - r >= CONTRAST) & (b >= g - 6) & (b >= BLUE)
    return int(np.count_nonzero((pond & dry & playable)[start:]))


def _view(folder, meta):
    leaf = meta["leaf"]
    path = folder / (leaf + ".ted")
    front = meta["attack_direction"] == "north"
    data = path.read_bytes()
    lanes = cpd.Passability((folder / (leaf + "_SHARED.cpd")).read_bytes())
    play = finish.seen((lanes.movement.T & cpd.OUTSIDE) == 0, front)
    if not front:
        data = scene.reverse_paint(ted.Terrain(data))
    return PaintView(path.name, data), play


def check(folder, layout, probes, composition, *, reviews=None):
    """Run this in addition to the original twelve gates. Retain both reports."""
    surface = ground_review.inspect(folder, layout, probes, reviews=reviews)
    meta = json.loads((folder / finish.META).read_bytes())
    row = meta["seam_row"]
    view, play = _view(folder, meta)
    field = ted.Terrain(view.data)
    dry = field.layers[37, ted.SURFACE] != POND
    count = dry_ponds(field.bgra, dry, play, row)
    soil = composition.check_ted_composition(view, seam_row=row)
    report = dict(field=meta["map_id"], surface=surface, dry_ponds=count, soil=soil)
    survey = json.loads(layout.read_bytes())
    report["water"] = water_region.review(folder, survey, meta)
    if row:
        rim, _, _ = finish.span(survey, meta, field.shape[0])
        colour = composition.cm
        cal = json.loads((composition.R4_SRC / SETTINGS).read_bytes())
        painted, _ = colour.terrain_finished_rgb(field, cal, colour.load_tex_stats(), with_hillshade=False)
        report["bank"] = transition(painted, field.bgra[:, :, :3], rim, row)
    report["failed"] = bool(
        report["water"]["failed"]
        or surface["failed"]
        or count
        or soil["overall"] != "PASS"
        or report.get("bank", {}).get("failed")
    )
    return report


def main():
    """Report each checked field and fail the batch if any bank is out of bounds."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fields", nargs="+", type=Path)
    parser.add_argument("--reviews", type=ground_review.read_reviews)
    args = parser.parse_args()
    probes = ground_review._probes()
    probe = import_module("check_ground_composition")
    require(sha256(Path(probe.__file__).read_bytes()).hexdigest() == COMPOSITION, "composition probe changed")
    require(sha256(Path(probe.cm.__file__).read_bytes()).hexdigest() == COLOUR, "colour probe changed")
    require(sha256((probe.R4_SRC / SETTINGS).read_bytes()).hexdigest() == CALIBRATION, "calibration changed")
    failed = False
    for root in args.fields:
        report = check(root / "clean", root / "input" / (root.name + ".json"), probes, probe, reviews=args.reviews)
        failed |= report["failed"]
        print(json.dumps(report, allow_nan=False), flush=True)
    require(not failed, "ground or bank failed review")


if __name__ == "__main__":
    main()
