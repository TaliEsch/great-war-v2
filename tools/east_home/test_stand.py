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
        sensor.read_text.return_value = '57999'
        stand.cold(sensor)
        for t in [0, 58000, 80000]:
            sensor.read_text.return_value = str(t)
            with self.assertRaises(SystemExit):
                stand.cold(sensor)
        sensor.read_text.side_effect = FileNotFoundError
        with self.assertRaises(FileNotFoundError):
            stand.cold(sensor)

    def test_thermal_exit(self):
        import watch
        sensor = Mock()
        for last in ['80000', OSError(), '0', '']:
            sensor.read_text.side_effect = ['79999', last]
            stop = Mock()
            with self.assertRaises(RuntimeError):
                watch.monitor(sensor, Mock(), stop, cold=True)
            stop.assert_called_once_with(75)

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
