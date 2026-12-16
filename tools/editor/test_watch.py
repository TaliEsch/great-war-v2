"""Inert controls for editor temperature abort."""
import unittest
from unittest.mock import Mock
from watch import monitor, read


class Watch(unittest.TestCase):
    def test_preflight(self):
        for value in [0, 74000, -1, 'bad', OSError()]:
            probe = Mock()
            probe.read_text.side_effect = [value]
            with self.assertRaises(RuntimeError):
                read(probe, 74000)

    def test_cold_editor_preflight(self):
        probe = Mock()
        probe.read_text.side_effect = [61999, 62000, 74375]
        read(probe, 62000)
        for _ in range(2):
            with self.assertRaises(RuntimeError):
                read(probe, 62000)

    def test_stops(self):
        for last in [85000, 0, '', OSError()]:
            probe, sleep, stop = Mock(), Mock(), Mock()
            probe.read_text.side_effect = [73999, 84999, last]
            read(probe, 74000)
            with self.assertRaises(RuntimeError):
                monitor(probe, sleep, stop)
            stop.assert_called_once_with(75)
            self.assertEqual(sleep.call_count, 2)


    def test_cold_seam_rejects_eighty(self):
        probe, sleep, stop = Mock(), Mock(), Mock()
        probe.read_text.side_effect = [57999, 58000, 79999, 80000]
        read(probe, 58000)
        with self.assertRaises(RuntimeError):
            read(probe, 58000)
        with self.assertRaises(RuntimeError):
            monitor(probe, sleep, stop, cold=True)
        stop.assert_called_once_with(75)
        self.assertEqual(sleep.call_count, 2)


if __name__ == '__main__':
    unittest.main()
