"""Inert controls for editor temperature abort."""

import unittest
from unittest.mock import Mock

from tools.twwf.mapio import temperatures
from tools.twwf.tests import registered
from tools.twwf.thermal import monitor, read


class Watch(unittest.TestCase):
    def test_preflight(self):
        for value in [0, 92000, 92001, -1, "bad", OSError()]:
            probe = Mock()
            probe.read_text.side_effect = [value]
            with self.assertRaises(RuntimeError):
                read(probe)

    def test_start_boundary(self):
        for temp in [58001, 74000, 85000, 91999]:
            read(Mock(read_text=Mock(return_value=temp)))

    def test_evidence_matches_live_limit(self):
        trace = ["Tctl 1.0 85000", "driver message", "Tctl 1.5 91999"]
        self.assertEqual(temperatures(trace), [85000, 91999])
        for bad in [
            [],
            ["Tctl 1.0 92000"],
            [*trace, "Tctl 2.0 92000"],
            [*trace, "Tctl 2.0 0"],
            [*trace, "Tctl"],
            [*trace, "Tctl bad 65000"],
            [*trace, "Tctl 2.0"],
            [*trace, "Tctl 2.0 bad"],
        ]:
            with self.assertRaises(ValueError):
                temperatures(bad)

    def test_stops(self):
        for last in [92000, 92001, 0, "", OSError()]:
            probe, sleep, stop = Mock(), Mock(), Mock()
            probe.read_text.side_effect = [85000, 91999, last]
            read(probe)
            with self.assertRaises(RuntimeError):
                monitor(probe, sleep, stop)
            stop.assert_called_once_with(75)
            self.assertEqual(sleep.call_count, 2)


load_tests = registered(Watch)


if __name__ == "__main__":
    unittest.main()
