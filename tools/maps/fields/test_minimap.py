import unittest
from hashlib import sha256
from io import BytesIO
from unittest.mock import patch

from PIL import Image, ImageDraw

from tools.maps.selector import LOOKS, minimap

from .minimap import compare


def paint():
    picture = Image.new("RGBA", (1024, 1024), "#d4b276")
    draw = ImageDraw.Draw(picture)
    draw.polygon([(180, 120), (411, 125), (196, 411)], fill="#594529")
    draw.rectangle((840, 473, 890, 914), fill="#233e61")
    return picture


def tga(image):
    out = BytesIO()
    image.save(out, format="TGA")
    return out.getvalue()


class TestMaps(unittest.TestCase):
    def test_projection(self):
        picture = paint()
        frame = Image.new("RGB", (1600, 1600))
        frame.paste(picture.resize((1037, 1272)), (549, 192))
        result = compare(picture, frame)
        self.assertGreater(result["full"], 0.98)
        for alt in ("mirrored", "inverted", "cropped"):
            self.assertGreater(result["full"], result[alt] + 0.1)
        with self.assertRaisesRegex(ValueError, "no visible"):
            compare(picture, Image.new("RGB", frame.size))

    def test_pairing(self):
        picture = paint()
        encoded = tga(picture)
        key = ("example", sha256(b"terrain").hexdigest())
        with patch.dict(LOOKS, {key: {True: sha256(picture.tobytes()).hexdigest()}}):

            def check(data, terrain=b"terrain", sparse=True):
                minimap("example", terrain, data, sparse)

            check(encoded)
            for other in (Image.Transpose.FLIP_TOP_BOTTOM, Image.Transpose.FLIP_LEFT_RIGHT):
                with self.assertRaisesRegex(ValueError, "unreviewed"):
                    check(tga(picture.transpose(other)))
            with self.assertRaisesRegex(ValueError, "unreviewed"):
                check(encoded, b"different")
            with self.assertRaisesRegex(ValueError, "unreviewed"):
                check(encoded, sparse=False)
            with self.assertRaisesRegex(ValueError, "format"):
                check(encoded[:17] + b"\x28" + encoded[18:])
            picture.putpixel((5, 5), (0, 0, 0, 254))
            with self.assertRaisesRegex(ValueError, "transparent"):
                check(tga(picture))
