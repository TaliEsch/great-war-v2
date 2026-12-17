"""Inert controls for runner, editor and evidence temperature aborts."""

import unittest
from unittest.mock import Mock, patch

from tools.maps.mapio import temperatures
from tools.twwf import thermal
from tools.twwf.tests import registered
from tools.twwf.thermal import SECOND, Window, monitor, read


class Watch(unittest.TestCase):
    def test_preflight(self):
        for value in [0, 95000, 95001, -1, "bad", OSError()]:
            probe = Mock()
            probe.read_text.side_effect = [value]
            with self.assertRaises(RuntimeError):
                read(probe, Window())

    def test_start_boundary(self):
        for temp in [58001, 74000, 85000, 91999, 92000, 92001, 94999]:
            read(Mock(read_text=Mock(return_value=temp)), Window())

    def test_invalid_start(self):
        with self.assertRaises(ValueError):
            Window("bad")
        for start in ("-1", "101"):
            self.assertFalse(Window(start).accept(100, 91000))

    def test_elapsed_not_sample_count(self):
        window = Window()
        for i in range(100):
            self.assertTrue(window.accept(i, 92000))
        self.assertTrue(window.accept(10 * SECOND - 1, 94999))
        self.assertFalse(Window(window.token()).accept(10 * SECOND, 92000))
        self.assertFalse(Window(window.token()).accept(10 * SECOND + 1, 92001))

    def test_evidence_matches_live_limit(self):
        trace = ["Tctl 1.0 85000", "driver message", "Tctl 1.5 91999"]
        self.assertEqual(temperatures(trace), [85000, 91999])
        spike = ["Tctl 2.0 92625", "Tctl 11.999999999 94999", "Tctl 12 91999", "Tctl 13 92000", "Tctl 22 92000"]
        self.assertEqual(temperatures([*trace, *spike]), [85000, 91999, 92625, 94999, 91999, 92000, 92000])
        for bad in [
            [],
            ["Tctl 1.0 95000"],
            [*trace, "Tctl 2.0 95000"],
            [*spike, "Tctl 23 92000"],
            [*trace, "Tctl 1.4 85000"],
            [*trace, "Tctl 2.0 0"],
            [*trace, "Tctl"],
            [*trace, "Tctl bad 65000"],
            [*trace, "Tctl 2.0"],
            [*trace, "Tctl 2.0 bad"],
        ]:
            with self.assertRaises(ValueError):
                temperatures(bad)

    def test_stops(self):
        for last in [95000, 95001, 0, "", OSError()]:
            probe, sleep, stop = Mock(), Mock(), Mock()
            probe.read_text.side_effect = [85000, 91999, last]
            watch = Window()
            read(probe, watch)
            with self.assertRaises(RuntimeError):
                monitor(probe, watch, sleep, stop)
            stop.assert_called_once_with(75)
            self.assertEqual(sleep.call_count, 2)

    def test_admission_carries_into_monitor(self):
        probe, stop = Mock(), Mock()
        probe.read_text.side_effect = [92000, 93000, 92000]
        watch = Window()
        with patch.object(thermal.time, "monotonic_ns", side_effect=[100, SECOND, 10 * SECOND + 100]):
            read(probe, watch)
            with self.assertRaises(RuntimeError):
                monitor(probe, Window(watch.token()), Mock(), stop)
        stop.assert_called_once_with(75)
        self.assertEqual(probe.read_text.call_count, 3)


load_tests = registered(Watch)


if __name__ == "__main__":
    unittest.main()
