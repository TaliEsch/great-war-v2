"""No X, editor, Wine or service interaction."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch

from . import stand
from intake import private


class Launch(unittest.TestCase):
    def test_cool(self):
        sensor = Mock()
        sensor.read_text.side_effect = [61999,62000,60000,61000,60000]
        stand.cooldown(sensor, 5, Mock())
        for t in [0,85000,62000]:
            sensor.read_text.side_effect = [t,61000]
            with self.assertRaises(SystemExit):
                stand.cooldown(sensor,2,Mock())

    def test_lock(self):
        with patch('isolate.held', return_value=None):
            with self.assertRaises(SystemExit):
                stand.main('inert','init')

    def test_bind(self):
        with tempfile.TemporaryDirectory() as path, patch.object(stand, 'field'):
            work = Path(path).resolve()
            for name in ['proton','x','home','prefix','inputs','game','game/Data']:
                (work/name).mkdir(mode=0o700)
            (work/'game/Public_PGTerrainEditor64.exe').touch()
            args = stand.bind(work,False)
            for dst in ['/game/Data','/'+stand.DOCS]:
                self.assertEqual(args[args.index(dst)-2], '--ro-bind')
            self.assertLess(args.index('/game'), args.index('/game/Data'))
            (work/'prefix/pfx').symlink_to(work)
            with self.assertRaises(SystemExit):
                stand.bind(work,False)
            (work/'game/Data/foo').symlink_to(work)
            with self.assertRaises(SystemExit):
                stand.bind(work,True)
            with self.assertRaises(ValueError):
                private(work/'prefix/pfx')

    def test_edit_is_disjoint(self):
        with tempfile.TemporaryDirectory() as path, patch.object(stand,'field'):
            work = Path(path).resolve()
            for name in ['proton','x','home','prefix','inputs','game','game/Data','field']:
                (work/name).mkdir(mode=0o700)
            (work/'game/Public_PGTerrainEditor64.exe').touch()
            f = work/'field/example.sob'
            f.write_text('baseline')
            args = stand.bind(work,False,work/'copy')
            self.assertNotIn(str(work/'field'),args)
            self.assertEqual(args[-3:],['--bind',str(work/'copy'),'/'+stand.DOCS])
            (work/'copy/example.sob').write_text('edit')
            self.assertEqual(f.read_text(),'baseline')
            with self.assertRaises(FileExistsError):
                stand.bind(work,False,work/'copy')
