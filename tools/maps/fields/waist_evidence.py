"""Compare both authenticated Waist reopens using the caller's survey checks."""

import hashlib
from io import BytesIO

import numpy as np
from PIL import Image

from tools.maps.screen import MOVE, classify, extension, fit_residual, same_movement

from .intake import ROOT, WAIST, collect, fetch, require
from .relief import check

FRAME_PIXELS = 817
HEIGHT = (55793, "c584fe1c070ac59f8b15fc2d7122511f6425902f4d8640bf01511a7c31dc57fe")
BASE = "V2_WAIST_00-tmp11vx6"
ORIGINAL = (6108, "ae1d9abee854286ffd95ea32d0f94e65b192d35bda368c4f4101ccb2b13b969b")
BEFORE = {
    "grid": (1484501, "523b6338a51f0d24fe5fa44b6dc82612b39fa251e4f9e84de754599e855120ee"),
    "movement": (268742, "d91deff49a9247235e85ff87e709474c8af193d208ddcfc6e1f7e9f20f6d8936"),
    "regions": (244967, "3327c7feea6701d1287ae04b40ce3e364afbad9833b153eca05027a76a11ce81"),
    "ground": (269826, "b9394f31da1eca2113221c012f1c4c54b8642ea65eed55e968be0fdf90f79a69"),
    "vehicle": (269603, "128c4583f3d260bb32b70773c4f823c9eb9589ba74e47f2731645e5a439bcfd9"),
    "height": HEIGHT,
}
LABELS = {
    "ground": "843bec013e73620c565b59216c47f663a4a56ce8ebb443a141589f4425ec1402",
    "vehicle": "c24648b1eedc356d94f7822ccdb235c950d4c597d859d4f3b8eeaf3f95f09974",
}


def classes(raw, moves, extended):
    for key, digest in LABELS.items():
        with Image.open(BytesIO(raw[key])) as im:
            require(im.size == (1600, 1600) and im.mode == "RGB" and im.format == "PNG", "wrong class view")
            label = im.crop((100, 794, 206, 817)).tobytes()
            require(hashlib.sha256(label).hexdigest() == digest, "wrong class " + key)
            pane = np.asarray(im.crop(MOVE))
            require(same_movement(moves, pane).sum() == FRAME_PIXELS, "class frame drift")
            green, blue, _ = classify(np.asarray(im.crop((536, 1428, 1598, 1450))))
            count = {"ground": 43, "vehicle": 42}[key] if extended else 4829
            require(green.sum() == count, "south lip changed")
            if extended:
                fit_residual(green, blue)


def compare(files, raw, *, panes, surveyed):
    base = ROOT / "work" / BASE
    old = collect(WAIST, base, base / "receipt.json", *ORIGINAL)
    require(
        set(old) == set(files)
        and {k for k in old if old[k] != files[k]}
        == {f"Data/Art/Maps/Passability/{WAIST}_SHARED.{ext}" for ext in ("cpd", "gpd")},
        "expected only SHARED companions to change",
    )
    prior = {k: fetch(base, base / (k + ".png"), *v) for k, v in BEFORE.items()}

    def view(data):
        return panes(data["grid"], data["regions"], data["movement"], stem=WAIST)

    _, r, m = view(prior)
    _, region, moves = view(raw)
    require(np.array_equal(r, region) and prior["height"] == raw["height"], "terrain or region drift")
    extension(m, moves)
    classes(prior, m, False)
    classes(raw, moves, True)
    a = surveyed(WAIST, old, prior)
    b = surveyed(WAIST, files, raw)
    require(a == b, "deployment drift")
    return check(WAIST, raw["height"], b[1], b[2])
