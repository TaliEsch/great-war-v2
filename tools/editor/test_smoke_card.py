from io import BytesIO
import unittest
from PIL import Image

from tools.editor.smoke_card import artwork


class ManagerCard(unittest.TestCase):
    def test_four_distinct_baseline_cards(self):
        images = set()
        for depth in (False, True):
            for solo in (False, True):
                raw = artwork(depth, solo)
                self.assertEqual(raw, artwork(depth, solo))
                with Image.open(BytesIO(raw)) as card:
                    self.assertEqual((card.format, card.mode, card.size), ('JPEG', 'RGB', (600, 429)))
                    self.assertFalse(card.info.get('progressive'))
                    images.add(card.tobytes())
        self.assertEqual(len(images), 4)
