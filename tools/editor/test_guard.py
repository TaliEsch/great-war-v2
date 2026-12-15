"""No display, editor, game, service or signal calls."""
import io
import signal
import unittest
from unittest.mock import Mock, patch

import isolate


class Guard(unittest.TestCase):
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
