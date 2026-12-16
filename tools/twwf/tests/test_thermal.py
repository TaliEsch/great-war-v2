"""Inert controls for editor temperature abort."""
import unittest
from unittest.mock import Mock
from tools.twwf.thermal import monitor, read


class Watch(unittest.TestCase):
    def test_preflight(self):
        for value in [0, 74000, -1, 'bad', OSError()]:
            probe = Mock()
            probe.read_text.side_effect = [value]
            with self.assertRaises(RuntimeError):
                read(probe)

    def test_start_boundary(self):
        for temp in [58001, 62750, 67250, 73999]:
            read(Mock(read_text=Mock(return_value=temp)))

    def test_stops(self):
        for last in [85000, 0, '', OSError()]:
            probe, sleep, stop = Mock(), Mock(), Mock()
            probe.read_text.side_effect = [73999, 84999, last]
            read(probe)
            with self.assertRaises(RuntimeError):
                monitor(probe, sleep, stop)
            stop.assert_called_once_with(75)
            self.assertEqual(sleep.call_count, 2)


if __name__ == '__main__':
    unittest.main()
