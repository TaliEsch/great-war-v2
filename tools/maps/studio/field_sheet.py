"""Private Bellicourt 0.4 trial reference. No launches or edits to the archive."""

if __name__ == "__main__" and not __package__:
    from _cli import as_module

    as_module(__file__)

import os
import re
from dataclasses import dataclass
from itertools import pairwise
from zipfile import ZipFile

from PIL import Image, ImageDraw, ImageEnhance, ImageFont

from tools.maps.fort_grid import endpoints
from tools.maps.studio.crossing import PRIVATE, TITLE, digest, require
from tools.maps.studio.deployment import reference

LAYOUT_LINES = 8
INVENTORY_SIZE = 18
FIRST_MAGNET = 5
HQ_COUNT = 2


SOURCE = PRIVATE / "solo-smoke-j_rk59tz"
PIN = "1262e7699b57ab34d8ced3dba9bfb85d34350a12d901de4003df68f305b26be0"
ROW = re.compile(
    r'    \{ObjectType="FIRING_TRENCH_BASIC_0([1245])", Position=\{X=(-?\d+), Y=(-?\d+)\}, Facing=(\d+\.\d+)\},'
)
POINTS = ("Station", "Village", "Crossing")


def pairs(text, west):
    lines = text.splitlines()
    require(len(lines) == LAYOUT_LINES and lines[0] == "return {" and lines[-1] == "}", "not the short layout")
    pieces = []
    for i, line in enumerate(lines[1:-1]):
        m = ROW.fullmatch(line)
        require(m and m[1] == ("12" if west else "54")[i % 2], "unexpected variant")
        xy = int(m[2]), int(m[3])
        require((xy[0] < 0) == west, "wrong bank")
        pieces.append(set(endpoints(xy, float(m[4]), 960, "grid")))
    result = []
    for bottom, top in zip(pieces[::2], pieces[1::2], strict=True):
        require(len(bottom & top) == 1, "not a joined pair")
        (tip,) = bottom & top
        a, b = (bottom - {tip}).pop(), (top - {tip}).pop()
        require(
            a[0] == b[0] == tip[0] + (-960 if west else 960) and a[1] + 1600 == tip[1] == b[1] - 1600, "wrong direction"
        )
        result.append([a, tip, b])
    return result


def inputs():
    path = SOURCE / "V2-Bellicourt-private-13201fc574c4.zip"
    require(path.resolve() == path and digest(path.read_bytes()) == PIN, "wrong trial archive")
    with ZipFile(path) as archive:
        names = [name for name in archive.namelist() if name.startswith("V2/")]
        require(len(names) == len(set(names)) == INVENTORY_SIZE, "wrong inventory")
        for name in names:
            file = SOURCE / name
            require(file.resolve() == file and file.read_bytes() == archive.read(name), "control changed")
    folder = SOURCE / "V2"
    refs = list(reference(folder)[0].values())
    require([r[3] for r in refs[:5]] == [0, 1, 0, 1, 1], "wrong teams")
    reserves = [
        (i, next((label for label, r in zip(POINTS, refs[2:5], strict=False) if r[2] == m[2]), None))
        for i, m in enumerate(refs[5:])
    ]
    require([(i, k) for i, k in reserves if k] == [(1, "Station"), (7, "Village"), (8, "Crossing")], "review exits")
    require(all(k or refs[5 + i][2] == refs[i // 5][2] for i, k in reserves), "review Home")
    offers = []
    for side in ("SOUTH", "NORTH"):
        file = folder / f"Data/luaversions/current/lua/TrenchTemplates/{TITLE}_TMP_{side}_000.lua"
        require(file.read_bytes() == file.with_name(file.stem + "_PLAYER.lua").read_bytes(), "unequal offers")
        offers.append(pairs(file.read_text(), side == "SOUTH"))
    with Image.open(folder / f"Data/Art/Textures/SRGB/{TITLE}.tga") as tex:
        return tex.convert("RGB"), refs, offers


def project(x, y):
    return 470 + round(x / 32), 654 - round(y / 32)


INK = "#172f34"


@dataclass(frozen=True, slots=True)
class LabelStyle:
    colour: str = INK
    anchor: str = "lm"
    limit: int = 655
    face: str = "Sans"
    bold: bool = True


def draw(texture, refs, offers):
    ink, paper, gold, dark = INK, "#f8f0dd", "#f6c379", "#0d2629"
    west, east = "#b4e7f1", "#ffcb86"
    sheet = Image.new("RGB", (1640, 1280), paper)
    base = ImageEnhance.Color(texture).enhance(0.8).resize((854, 1048), Image.Resampling.LANCZOS)
    sheet.paste(base, (43, 130))
    d = ImageDraw.Draw(sheet)

    def label(x, y, s, n=29, *args, **kwargs):
        style = LabelStyle(*args, **kwargs)
        font = ImageFont.truetype("DejaVu" + style.face + ("-Bold" if style.bold else "") + ".ttf", n)
        require(d.textlength(s, font) < style.limit, "text overflow: " + s)
        d.text((x, y), s, fill=style.colour, anchor=style.anchor, font=font)

    label(43, 68, "Bellicourt", 58, face="Serif")
    label(422, 75, "THREE APPROACHES   /   0.4", 26)
    label(945, 75, "PRIVATE   /   NOT GAME-VERIFIED", 26)
    d.rectangle((945, 130, 1597, 321), fill=ink)
    label(975, 184, "Allies", 37, west)
    label(1566, 184, "West    2 / 5", 31, paper, "rm")
    label(975, 263, "Central Powers", 37, east)
    label(1566, 263, "East    3 / 5", 31, paper, "rm")

    def box(x, y, r):
        return (x - r, y - r, x + r, y + r)

    for bank, colour in zip(offers, (west, east), strict=True):
        for pair in bank:
            pts = [project(*xy) for xy in pair]
            d.line(pts, dark, 17, joint="curve")
            d.line(pts, colour, 8, joint="curve")
            for a, b in pairwise(pts):
                d.ellipse(box((a[0] + b[0]) // 2, (a[1] + b[1]) // 2, 5), dark)
    for i, (x, y, _, side) in enumerate(refs):
        a, b = project(x, y)
        if i >= FIRST_MAGNET:
            d.ellipse(box(a, b, 26), dark, paper, 2)
            label(a, b, "M" + str(i - 5), 21, gold if i in (6, 12, 13) else paper, "mm")
            continue
        colour = (west, east)[side]
        if i < HQ_COUNT:
            d.rectangle(box(a, b, 32), ink, colour, 5)
            label(a, b, "HQ", 26, colour, "mm")
        else:
            d.ellipse(box(a, b, 20), colour, ink, 6)
            d.rounded_rectangle((a - 104, b - 84, a + 104, b - 30), 7, ink)
            label(a, b - 57, POINTS[i - 2], 30, colour, "mm", 203)
    d.rounded_rectangle((57, 142, 146, 188), 6, ink)
    label(68, 165, "N ↑", 27, paper)
    for y, title, body in [
        (
            388,
            "Check the opening",
            (
                "Both headquarters count. Look for",
                "one Allied point and two Central",
                "points. The colours here are a key,",
                "not a prediction of the game UI.",
            ),
        ),
        (
            665,
            "Check the offer",
            (
                "Each bend shows two requests, not",
                "confirmed placements. Count actual",
                "pieces on each bank. Record supply",
                "before and after the choice.",
            ),
        ),
        (
            940,
            "Check reserves",
            (
                "M1 · Station     M7 · Village",
                "M8 · Crossing     Others · Home",
                "These are saved sectors. Note where",
                "reserves actually appear.",
            ),
        ),
    ]:
        label(945, y, title, 40, face="Serif")
        for j, s in enumerate(body):
            label(945, y + 61 + 45 * j, s, 30, bold=False)
        d.line((945, y + 237, 1597, y + 237), ink, 2)
    label(43, 1229, "13201fc574c4    /    Ordinary skirmish, six pieces per side", 23, limit=845)
    label(945, 1229, "Reference only. No launch clearance.", 25)
    return sheet


if __name__ == "__main__":
    os.umask(0o077)
    page = draw(*inputs())
    out = PRIVATE / "Bellicourt-0.4-sheet.png"
    with out.open("xb") as f:
        page.save(f, format="PNG")
    print(digest(out.read_bytes()), out)
