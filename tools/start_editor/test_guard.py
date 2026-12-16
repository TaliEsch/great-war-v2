"""Inert only. No editor, no client, no prefix."""
import os
from pathlib import Path
import subprocess as sp
import tempfile
import time
import unittest
from unittest.mock import Mock
from tools.start_editor import guard, isolate


class Guards(unittest.TestCase):
    def test_sensor(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name in ['hwmon0', 'hwmon1']:
                p = root/name
                p.mkdir()
                (p/'name').write_text('k10temp')
                (p/'temp1_label').write_text('Tdie')
                (p/'temp1_input').write_text('74000')
            with self.assertRaises(ValueError):
                guard.sensor(root)
            (p/'temp1_label').write_text('Tctl')
            self.assertFalse(guard.safe(guard.sensor(root), 74000))
            (root/'hwmon0/temp1_label').write_text('Tctl')
            with self.assertRaises(ValueError):
                guard.sensor(root)

    def test_cutoff(self):
        path = Mock()
        path.read_text.side_effect = ['73999', '84999', '85000', '0', 'bad', OSError()]
        self.assertTrue(guard.safe(path, 74000))
        child = Mock()
        child.wait.side_effect = sp.TimeoutExpired('dummy', .5)
        for n in (2, 3):
            self.assertEqual(guard.monitor(child, path, time.monotonic()+2), 75)
            self.assertEqual(child.wait.call_count, n)
        for error in ValueError, OSError:
            with self.assertRaises(error):
                guard.monitor(child, path, time.monotonic()+2)

    def test_lock(self):
        with self.assertRaises(SystemExit):
            isolate.locked()

    def test_namespace_deadline(self):
        with tempfile.TemporaryDirectory() as tmp:
            with unittest.mock.patch.object(guard, 'sensor', return_value=Mock(read_text=lambda: '50000')):
                args = ['bwrap', '--unshare-all', '--die-with-parent', '--ro-bind', '/usr', '/usr',
                        '--symlink', 'usr/lib', '/lib', '--symlink', 'usr/lib64', '/lib64',
                        '--clearenv', '/usr/bin/sleep', '10']
                self.assertEqual(guard.run(args, Path(tmp), 0), 75)
                pid = guard.json.loads((Path(tmp)/'namespace.json').read_bytes())['child-pid']
                self.assertFalse(Path(f'/proc/{pid}').exists())


if __name__ == '__main__':
    unittest.main()
