import os
from pathlib import Path
from unittest.mock import patch
import unittest
import isolate as i


class Gates(unittest.TestCase):
    def test_no_slot(self):
        with self.assertRaises(SystemExit):
            i.locked()

    def test_parent(self):
        with patch.object(i, 'held', side_effect=[10, 11]), self.assertRaises(SystemExit):
            i.locked()

    def test_process(self):
        with patch.object(i.sp, 'check_output', return_value='7 2 wine wine32'), self.assertRaises(SystemExit):
            i.idle(10)

    def test_peer(self):
        parents = {'2': ('1', '/bin/bash '+str(i.LOCK)+' python3 -I isolated')}
        with patch.object(i, 'held', return_value=20):
            self.assertTrue(i.peer('2', parents, 10))
            self.assertFalse(i.peer('2', parents, 20))

    def test_input(self):
        original = Path.cwd()/'work/original/maps'
        i.source['verify'](original)
        with self.assertRaises(SystemExit):
            i.source['verify'](original,'unapproved')
        i.source['verify_data'](Path.cwd()/'work/game/Data')

    def test_steps(self):
        root = Path(i.__file__).parent
        for p in root.glob('*.steps'):
            self.assertTrue(i.approved(p).endswith(b'end\n'))
        with self.assertRaises(SystemExit):
            i.approved(root/'launch')
