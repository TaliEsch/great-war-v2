"""Original Bourlon sector study. No campaign, stock map or historical raster input."""

import json
from pathlib import Path

import numpy as np
from PIL import Image

OBJECTIVE_ROW = 2


ROOT = Path(__file__).resolve().parents[2]
ROWS, COLS = 838, 683  # 22x27 editor patches
LOW, HIGH = -570, 540
SHIFT = 1520  # shift crest and approaches south; hold both spawn rows fixed


def relief():
    r, c = np.indices((ROWS, COLS))
    x, y = (c - COLS // 2) * 40, (ROWS // 2 - r) * 40 + SHIFT

    def knoll(dx, dy, w, h):
        return np.exp(-(((x - dx) / w) ** 2) - ((y - dy) / h) ** 2)

    # Longer northern back slope, harder southern lip. Spur and re-entrant.
    axis = 400 + 1050 * np.cos((x + 1300) / 2600)
    z = 103 + 222 * np.exp(-(((x + 550) / 8060) ** 2) - ((y - axis) / np.where(y < axis, 4460, 7020)) ** 2)
    z += 58 * knoll(2860, -1020, 1720, 3100) + 51 * knoll(-8000, 550, 3200, 5800)
    z -= 41 * knoll(1190, -3220, 1150, 3600) + 32 * knoll(-6200, 7480, 2380, 3600)
    z -= 18 * np.exp(-(((y + 8580 - 0.16 * x) / 450) ** 2))  # shallow road bench
    return np.rint((z - LOW) * 255 / (HIGH - LOW)).astype("uint8")


def approaches(image):
    # Shared east and west shoulders; the crest is not needed to cross the field.
    grid = [
        [(-7600, 11900), (-1400, 12400), (7480, 11900)],
        [(-8460, 6600), (-2600, 5900), (8250, 5900)],
        [(-7350, 1800), (-580, 1060), (7080, 850)],
        [(-8540, -4100), (1160, -3960), (8860, -4700)],
        [(-7380, -10100), (-2010, -8720), (7530, -8500)],
        [(-7120, -12800), (-560, -12600), (7620, -11920)],
    ]
    nodes, edges = [], []
    for i, row in enumerate(grid):
        for j, (x, grid_y) in enumerate(row):
            y = grid_y if i in (0, 5) else grid_y - SHIFT
            name = f"{i}{j}"
            z = LOW + int(image[ROWS // 2 - round(y / 40), COLS // 2 + round(x / 40)]) * (HIGH - LOW) / 255
            node = dict(id=name, x=x, y=y, height=round(z, 2))
            if i in (0, 5):
                node["spawn"] = "central" if i == 0 else "allied"
            if i == OBJECTIVE_ROW:
                node["objective"] = ["West lane", "Wood crest", "East fold"][j]
            nodes.append(node)
            if i:
                edges.append(dict(a=f"{i - 1}{j}", b=name))
            if j:
                edges.append(dict(a=f"{i}{j - 1}", b=name))
    # Allow adjacent approaches to share the cost of a wing commitment.
    for a, b in [
        ("10", "21"),
        ("11", "20"),
        ("11", "22"),
        ("12", "21"),
        ("30", "21"),
        ("31", "20"),
        ("31", "22"),
        ("32", "21"),
    ]:
        edges.append(dict(a=a, b=b))
    return dict(
        version=1,
        units="editor world units",
        name="Bourlon shoulder study",
        scope="partial",
        sources=["docs/research/cambrai-terrain.md"],
        notes="Proposed infantry staging anchors and straight corridors only. "
        "No movement or tree mask. Heights from original design raster.",
        nodes=nodes,
        edges=edges,
    )


if __name__ == "__main__":
    out = ROOT / "work" / "bourlon"
    if out.resolve() != out:
        raise SystemExit("use private work")
    out.mkdir(parents=True, exist_ok=True)
    image = relief()
    Image.fromarray(image).convert("RGB").save(out / "relief.png")
    (out / "corridors.json").write_text(json.dumps(approaches(image), indent=2) + "\n")
