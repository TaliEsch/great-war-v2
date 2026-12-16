"""No game or Steam process, host service or sensor used."""
from pathlib import Path
import runpy
import unittest


guard = runpy.run_path(str(Path(__file__).with_name('smoke-guard.py')))['guard']


class Probe:
    def __init__(self, *values):
        self.values = iter(values)

    def read_text(self):
        return next(self.values)


class Guard(unittest.TestCase):
    def test_refuse_without_starting(self):
        for v in (0, -1, 92000, 92001):
            self.assertEqual(guard(Probe(v), ['must-not-start']), 75)

    def test_start_and_then_hot(self):
        self.assertEqual(guard(Probe(85000, 91999, 92000), ['sleep', '3']), 75)

    def test_missing_read(self):
        self.assertEqual(guard(Probe(61000, ''), ['sleep', '3']), 75)

    def test_keep_status(self):
        self.assertEqual(guard(Probe(91999), ['false']), 1)
        self.assertEqual(guard(Probe(91999), ['true']), 0)


if __name__ == '__main__':
    unittest.main()
