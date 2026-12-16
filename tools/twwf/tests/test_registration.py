"""Keep unittest's name filters and catch missing or repeated groups."""

import unittest
from fnmatch import fnmatchcase

from . import test_sim


class RegistrationTest(unittest.TestCase):
    def test_filtered_discovery(self):
        loader = unittest.TestLoader()
        loader.testNamePatterns = ["*.test_other_seats"]
        suite = loader.loadTestsFromModule(test_sim)
        self.assertFalse(loader.errors)
        self.assertEqual(suite.countTestCases(), 1)
        for group in suite:
            for test in group:
                self.assertTrue(any(fnmatchcase(test.id(), pattern) for pattern in loader.testNamePatterns))
        self.assertIs(test_sim.load_tests(loader, suite, None), suite)
        for groups in ([], [suite, suite]):
            with self.assertRaisesRegex(ValueError, "Comparison"):
                test_sim.load_tests(loader, unittest.TestSuite(groups), None)
