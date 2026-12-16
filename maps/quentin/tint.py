"""Original vertex colours for the portal. Tints, not cover or a path mask."""

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

if __package__:
    from . import field
else:  # direct script
    import field


def palette():
    x, y = field.grid()
    rng = np.random.default_rng(29)
    # Strips of harvested and fallow land turn with the roads on the plateau.
    u, v = x + 0.14 * y, y - 0.14 * x
    strips = np.floor((v - 90 * np.sin(u / 2600)) / 1160).astype(int)
    plot = np.floor((u + 1940 * (strips % 2)) / 4450).astype(int)
    swatches = np.array(
        [(228, 211, 164), (246, 227, 182), (199, 205, 158), (218, 203, 165), (226, 227, 178), (213, 191, 155)]
    )
    rgb = swatches[rng.integers(len(swatches), size=(40, 16))[strips, plot]]
    wash = 4 * np.cos(u / 19) + rng.normal(0, 5, u.shape)
    wash -= 38 * field.bell((x - 1130) / 420) * field.bell((y - 4850) / 5100)
    wash -= 31 * field.bell((y - 2400 + 0.28 * x) / 1150) * field.bell((x + 6000) / 4600)
    out = Image.fromarray((rgb + wash[..., None]).clip(0, 255).astype("uint8"))
    d = ImageDraw.Draw(out)

    def stroke(points, color, width):
        d.line([field.pixel(*p) for p in points], fill=color, width=width)

    def oval(x0, y0, w, h, color):
        d.ellipse([field.pixel(x0 - w, y0 + h), field.pixel(x0 + w, y0 - h)], fill=color)

    for cx, cy, r in [(-4860, -5250, 690), (6000, 5300, 550), (-7650, 7810, 400)]:
        for dx, dy in rng.normal(0, r * 0.49, (21, 2)):
            oval(cx + dx, cy + dy, 245, 150, "#768461")
    oval(2900, -6630, 670, 470, "#fff5dd")
    # Hipped blocks and yards suggest settlement, not destructible buildings.
    for cx, cy in [(-950, 7980), (-1750, 1000), (-500, 1320), (850, 1300), (-1310, -380), (0, -540), (1580, -240)]:
        for dx in (-340, 0, 340):
            stroke([(cx + dx, cy - 220), (cx + dx, cy + 240)], "#a76c54", 6)
    for road in [
        [(-600, 14200), (-280, 8600), (320, 400), (5100, -4200), (9200, -5350)],
        [(-12400, -1240), (-3200, 400), (1600, 400), (5800, 1780), (12400, 4200)],
        [(-12400, -10600), (0, -9220), (12400, -7820)],
    ]:
        stroke(road, "#a8805e", 11)
        stroke(road, "#ffefcc", 6)
    for track in [
        [(-12400, 11420), (-3500, 9000), (700, 9000), (3800, 10400), (6600, 14500)],
        [(-3200, 9000), (-1700, 8450), (500, 8450)],
    ]:
        stroke(track, "#746463", 6)
        stroke(track, "#c9b4a3", 2)
    z = field.relief()
    out.paste("#947f6c", mask=Image.fromarray(z < 130))
    out.paste("#557c86", mask=Image.fromarray(z < 0))
    return out.filter(ImageFilter.GaussianBlur(0.85))


def preview():
    # Unchecked playable bounds: draw the entire relief including its skirt.
    # Fit to the square exactly; no baked-in markers or partisan overlays.
    z = field.relief()
    gy, gx = np.gradient(z, field.STEP)
    shade = 0.91 + 0.35 * np.tanh(6 * (gx + gy))
    shade[z < 0] = 1
    rgb = np.asarray(palette()) * shade[..., None]
    return (
        Image.fromarray(rgb.clip(0, 255).astype("uint8")).resize((1024, 1024), Image.Resampling.LANCZOS).convert("RGBA")
    )


if __name__ == "__main__":
    if not (field.OUT.resolve() == field.OUT and field.OUT.is_dir()):
        raise SystemExit("use private work/inputs")
    palette().save(field.OUT / "V2_BELLICOURT.tga")
    preview().save(field.OUT / "V2_BELLICOURT_00.tga")
