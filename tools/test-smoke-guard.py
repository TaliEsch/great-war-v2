"""No game or Steam process, host service or sensor used."""

import runpy
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

if __package__:
    from tools.twwf.tests import registered
else:
    from twwf.tests import registered

guard = runpy.run_path(str(Path(__file__).with_name("smoke-guard.py")))["guard"]


def probe(*samples):
    """Supply readings or sensor exceptions in the specified order."""
    return Mock(read_text=Mock(side_effect=samples))


class Guard(unittest.TestCase):
    def test_refuse_without_starting(self):
        with patch("subprocess.Popen") as start:
            for v in (0, -1, 95000, 95001, "", "bad", OSError()):
                self.assertEqual(guard(probe(v), ["must-not-start"]), 75)
            start.assert_not_called()

    def test_start_and_then_hot(self):
        self.assertEqual(guard(probe(85000, 91999, 95000), ["sleep", "3"]), 75)

    def test_missing_read(self):
        self.assertEqual(guard(probe(61000, ""), ["sleep", "3"]), 75)

    def test_keep_status(self):
        self.assertEqual(guard(probe(91999), ["false"]), 1)
        self.assertEqual(guard(probe(91999), ["true"]), 0)
        self.assertEqual(guard(probe(92000), ["true"]), 0)


load_tests = registered(Guard)


if __name__ == "__main__":
    unittest.main()
