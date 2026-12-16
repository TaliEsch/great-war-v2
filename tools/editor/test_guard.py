"""No display, editor, game, service or signal calls."""
import io
import os
import signal
import unittest
from unittest.mock import Mock, patch

import isolate


class Guard(unittest.TestCase):
    def test_slot(self):
        stat = Mock(st_dev=os.makedev(8, 1), st_ino=123)
        line = 'lock: 1: FLOCK ADVISORY WRITE 345 08:01:123 0 EOF'
        self.assertTrue(isolate.exclusive(line, stat))
        for old, bad in [('123','124'), ('WRITE','READ'), ('FLOCK','POSIX'), ('0 EOF','0 9')]:
            self.assertFalse(isolate.exclusive(line.replace(old,bad), stat))
        self.assertFalse(isolate.exclusive('', stat))

    def test_editor_peer(self):
        peer = ('2 bwrap bwrap --unshare-all /drive.py\n'
                '2 Public_PGTerrai Public_PGTerrainEditor64.exe\n'
                '2 steam.exe steam.exe Public_PGTerrainEditor64.exe\n2 wineserver wineserver\n')
        isolate.check_processes(peer, '1')
        command = ' bwrap bwrap --unshare-all --clearenv /TheGreatWar/local /drive.py\n'
        isolate.check_processes(peer + '1'+command + '2'+command, '1')
        for invalid in [peer + '1'+command, peer.replace('2 ', '1 '), peer.split('\n',1)[1],
                        peer + '2 game.exe game.exe', peer + '1 wine wine',
                        peer + '2 steam.exe steam.exe TheGreatWar.exe',
                        peer + peer.replace('2 ', '3 '), 'garbage']:
            with self.assertRaises(SystemExit):
                isolate.check_processes(invalid, '1')

    @patch('isolate.time.sleep')
    def test_settling(self, sleep):
        path = Mock()
        path.read_text.side_effect = [69000, 70500, 71000, 69500, 69000, 69999]
        isolate.settle(path)
        self.assertEqual(sleep.call_count, 5)
        path.read_text.side_effect = [71500] * 80
        with self.assertRaises(SystemExit):
            isolate.settle(path)
        path.read_text.side_effect = [0]
        with self.assertRaises(SystemExit):
            isolate.settle(path)

    def test_start(self):
        for value, ok in [('73999', True), ('74000', False), ('0', False),
                          ('-', False), (OSError(), False)]:
            path = Mock()
            path.read_text.side_effect = [value]
            self.assertEqual(isolate.cool(path, 74000, io.StringIO()), ok)
        root = Mock()
        root.glob.return_value = []
        with self.assertRaises(SystemExit):
            isolate.sensor(root)

    @patch('isolate.signal.pidfd_send_signal')
    def test_abort_and_reap(self, kill):
        for value in ['85000', '90001', '', OSError()]:
            kill.reset_mock()
            child, path = Mock(), Mock()
            child.poll.return_value = None
            path.read_text.side_effect = ['84999', value]
            child.wait.side_effect = [isolate.sp.TimeoutExpired('dummy', .5), 137]
            self.assertEqual(isolate.supervise(child, 99, path, io.StringIO()), 75)
            kill.assert_called_once_with(99, signal.SIGKILL)
            child.wait.assert_called_with()

    @patch('isolate.signal.pidfd_send_signal')
    def test_complete(self, kill):
        child, path = Mock(), Mock()
        child.poll.return_value = child.wait.return_value = 0
        path.read_text.return_value = '72875'
        self.assertEqual(isolate.supervise(child, 99, path, io.StringIO()), 0)
        kill.assert_not_called()


if __name__ == '__main__':
    unittest.main()
