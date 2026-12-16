import unittest
from tools.editor.integration import prepare


class LegacyKit(unittest.TestCase):
    def test_unreviewed(self):
        with self.assertRaisesRegex(ValueError, 'not the reviewed'):
            prepare({'unexpected': b'file'})
