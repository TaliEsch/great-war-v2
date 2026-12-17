"""Private, receipt-bound sparse setup sheet. Not a card, spawn forecast or height check."""

import hashlib
import os
from dataclasses import KW_ONLY, dataclass
from io import BytesIO

from PIL import Image, ImageDraw, ImageFont

from tools.maps.selector import minimap

from .deploy import BOURLON, WAIST
from .intake import ROOT, collect, fetch, inspect, require
from .survey import approaches, surveyed
from .tile import CARDS

FIRST_HIGHLIGHT = 6


NOTES = {
    WAIST: (
        "Watch M0\N{EN DASH}M2",
        "Can all three leave the south edge?",
        "Check both corners for a way around.",
        "Can arrivals reach the narrow middle?",
    ),
    BOURLON: (
        "Compare M4 with M1",
        "Does either HQ obstruct arrivals?",
        "Compare the two outer entries too.",
        "Note any detour at the village turn.",
    ),
}


def project(p):
    x, y = p
    return 470 + round(x / 32), 654 - round(y / 32)


INK = "#162d31"


@dataclass(frozen=True, slots=True)
class LabelStyle:
    c: str = INK
    anchor: str = "lm"
    _: KW_ONLY
    serif: bool = False
    bold: bool = True
    w: int = 655


def draw(stem, texture, anchors, receipt):
    ink, paper, gold = INK, "#f6f0e3", "#ffd892"
    allied, central = "#a7ecff", "#ffbf76"
    sheet = Image.new("RGB", (1640, 1280), paper)
    sheet.paste(texture.resize((854, 1048), Image.Resampling.LANCZOS), (43, 130))
    d = ImageDraw.Draw(sheet)

    def label(x, y, text, n=29, *args, **kwargs):
        style = LabelStyle(*args, **kwargs)
        font = ImageFont.truetype(
            "DejaVu" + ("Serif" if style.serif else "Sans") + ("-Bold" if style.bold else "") + ".ttf", n
        )
        require(d.textlength(text, font) < style.w, "text overflow: " + text)
        d.text((x, y), text, font=font, fill=style.c, anchor=style.anchor)

    label(43, 68, CARDS[stem][0], 58, serif=True)
    label(425, 75, "RESERVE CHECK   /   SPARSE", 26)
    label(945, 75, "PRIVATE   /   NOT GAME-VERIFIED", 26)
    d.rectangle((945, 130, 1597, 314), ink)
    for y, side, bank, c in [(183, "Allies", "South", allied), (260, "Central Powers", "North", central)]:
        label(975, y, side, 36, c)
        label(1566, y, bank + "   3 / 6", 30, paper, "rm")

    def box(x, y, r):
        return (x - r, y - r, x + r, y + r)

    for role in "SNABXY":
        x, y = project(anchors[role]["xy"])
        c = allied if role in "SAB" else central
        if role in "SN":
            d.rectangle(box(x, y, 32), ink, c, 5)
            label(x, y, "HQ", 25, c, "mm")
        else:
            d.ellipse(box(x, y, 29), ink, c, 5)
            label(x, y, role, 31, c, "mm")
    for i, (role, _, end) in enumerate(approaches(stem)):
        x, y = project(anchors[f"M{i:03}"]["xy"])
        a, b = project(end)
        c = allied if role in "SAB" else central
        d.ellipse(box(x, y, 26), ink, c, 3)
        label(x, y, "M" + str(i), 21, gold if i >= FIRST_HIGHLIGHT else paper, "mm")
        d.ellipse(box(a, b, 7), paper, ink, 3)
    for y, lines in [
        (
            376,
            (
                "Read the opening",
                "North is up. Squares mark HQ starts.",
                "Check A and B for the Allies, X and Y",
                "for the Central Powers. Both HQs count.",
            ),
        ),
        (
            643,
            (
                "Trace each entry",
                "M0\N{EN DASH}2: south Home. M3\N{EN DASH}5: north Home.",
                "M6: A     M7: B     M8: X     M9: Y",
                "Check side access after a point flips.",
            ),
        ),
        (906, NOTES[stem]),
    ]:
        label(945, y, lines[0], 39, serif=True)
        for j, line in enumerate(lines[1:]):
            label(945, y + 61 + 44 * j, line, 30, bold=False)
        d.line((945, y + 207, 1597, y + 207), ink, 2)
    label(945, 1160, "White dots: places to check, not spawns.", 28, bold=False)
    label(43, 1229, "Editor receipt  /  " + receipt[:16] + "   ·   Reference only", 25, w=850)
    label(945, 1229, "Setup only. No woodland cover.", 26)
    return sheet


def render(stem, base, receipt, views):
    files = collect(stem, base, base / "receipt.json", *receipt)
    raw = {k: fetch(base, base / (k + ".png"), *v) for k, v in views.items()}
    surveyed(stem, files, raw)
    terrain = files[f"Data/Art/Maps/{stem}.ted"]
    picture = files[f"Data/Art/Textures/SRGB/{stem}.tga"]
    minimap(stem, terrain, picture, True)
    anchors = inspect(stem, files)["anchors"]
    with Image.open(BytesIO(picture)) as im:
        page = draw(stem, im.convert("RGB"), anchors, receipt[1])
    out = base / ("reserve-" + receipt[1][:16] + ".png")
    with out.open("xb") as f:
        page.save(f, format="PNG")
    print(hashlib.sha256(out.read_bytes()).hexdigest(), out)


if __name__ == "__main__":
    from .bourlon_sparse import DIRECTORY, RECEIPT, VIEWS

    os.umask(0o077)
    render(BOURLON, ROOT / "work" / DIRECTORY, RECEIPT, VIEWS)
