"""Original private index diagrams, not geographic surveys or deployment previews."""

import csv
import io
from PIL import Image, ImageDraw, ImageFont

from .field import CTRL, ROLES, SHARED, TEXTURES

TITLE = "TEXT_V2_BELLICOURT_PROBE"
LABELS = {
    TITLE: "Bellicourt and the St Quentin Canal [Test]",
    TITLE + "_DESC": "29 September 1918. Central Powers. Private field check only. "
    "Starts and AI unverified. No scenario objectives. Stop at deployment.",
    TITLE + "_DATE": "29 September 1918",
    TITLE + "_CHECK": "Inspect the station, village and Riqueval Bridge. Do not begin battle.",
}
ART = {
    "MapImageName": ("Key", 583, 620),
    "BattleImageName": ("Sector", 789, 474),
    "LoadingScreenImageName": ("Load", 3548, 2160),
    "ListEntryThumbnailImageName": ("Strip", 592, 192),
}


def filename(label):
    return "V2_Bellicourt_" + label + ".tga"


def table():
    out = io.StringIO(newline="")
    writer = csv.writer(out, quoting=csv.QUOTE_ALL)
    columns = (
        "ENGLISH UNITED_KINGDOM GERMAN FRENCH SPANISH ITALIAN JAPANESE KOREAN CHINESE "
        "RUSSIAN POLISH THAI CZECH TURKISH PORTUGUESE HUNGARIAN DUTCH_NL ARABIC ROMANIAN "
        "CHINESE_TAIWAN"
    ).split()
    writer.writerow(["TEXT ID", "AUDIO TAG", "CHARACTER", *columns])
    for tag, text in LABELS.items():
        writer.writerow([tag, "", "", *([text] * len(columns))])
    return out.getvalue().encode("utf-16")


def draw(label, width, height):
    paper, ink, accent, grid = "#eee5ce", "#183335", "#ffc979", "#396062"
    image = Image.new("RGBA", (width, height), ink)
    pen = ImageDraw.Draw(image)
    scale = height / 474

    def caption(x, y, text, size, color=paper, serif=False, anchor="lm"):
        face = "DejaVuSerif-Bold.ttf" if serif else "DejaVuSans-Bold.ttf"
        font = ImageFont.truetype(face, round(size * scale))
        pen.text((x, y), text, fill=color, font=font, anchor=anchor)

    # W5 relative positions, north up. Squares denote intended commands, not proven HQs.
    if label == "Key":
        cx, cy = width * 0.5, height * 0.49
        unit = height / 36000
        for n in range(-3, 4):
            x, y = cx + n * 4000 * unit, cy + n * 4000 * unit
            pen.line((x, cy - 13000 * unit, x, cy + 13000 * unit), grid, 1)
            pen.line((cx - 12000 * unit, y, cx + 12000 * unit, y), grid, 1)
        caption(cx, height * 0.07, "N   /   INTENDED POSITIONS", 15, accent, anchor="mm")
        for _, x, y in ROLES[SHARED].values():
            pen.circle((cx + x * unit, cy - y * unit), 6 * scale, outline=accent, width=3)
        for idx, (_, x, y) in ROLES[CTRL].items():
            px, py = cx + x * unit, cy - y * unit
            if idx in (3, 5):
                pen.rectangle((px - 9, py - 9, px + 9, py + 9), accent)
                caption(px, py + 30, "Central" if idx == 3 else "Allied", 12, anchor="mm")
            else:
                pen.circle((px, py), 8 * scale, paper)
                caption(px, py - 32, {7: "Station", 14: "Village", 17: "Riqueval Bridge"}[idx], 15, anchor="mm")
        caption(cx, height * 0.93, "Rings: reserves   /   Squares: starts", 14, accent, anchor="mm")
    else:
        strip = label == "Strip"
        left = width * 0.08
        for y in (0.13, 0.87):
            pen.line((left, height * y, width - left, height * y), accent, max(1, round(scale * 2)))
        caption(left, height * 0.25, "CENTRAL POWERS     /     29 SEPT 1918", 28 if strip else 18, accent)
        caption(left, height * 0.48, "Bellicourt", 98 if strip else 74, serif=True)
        text = {
            "Strip": "PRIVATE TEST",
            "Sector": "ST QUENTIN CANAL   /   FIELD CHECK",
            "Load": "PRIVATE TEST   /   STOP AT DEPLOYMENT",
        }[label]
        caption(left, height * 0.73, text, 34 if strip else 22, accent)
    raw = io.BytesIO()
    image.save(raw, format="TGA")
    return raw.getvalue()


def media():
    return {TEXTURES + filename(label): draw(label, w, h) for label, w, h in ART.values()}
