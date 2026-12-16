import unittest
from pathlib import Path
from isolate import inputs, locked, validate

class Gate(unittest.TestCase):
    def test_lock(self):
        with self.assertRaises(SystemExit):
            locked()

    def test_stage(self):
        files = {'v2_bourlon_01.ted'}
        for target in ['V2_BOURLON_01', 'V2_TEST', 'V2_BOURLON_01_BASE.sob']:
            with self.assertRaises(SystemExit):
                validate(files, 'type '+target)
        validate(files, 'type V2_BOURLON_01.ted')

    def test_private(self):
        root = Path(__file__).resolve().parent/'private'
        inputs(root, root/'work')
