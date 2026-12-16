import unittest

from tools.editor.integration import prepare
from tools.twwf.tests import registered


class LegacyKit(unittest.TestCase):
    def test_unreviewed(self):
        with self.assertRaisesRegex(ValueError, "not the reviewed"):
            prepare({"unexpected": b"file"})


load_tests = registered(LegacyKit)
