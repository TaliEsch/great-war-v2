"""The public tree renders guards, never packs the host's private originals."""

import unittest
from unittest.mock import patch

from tools.runner import release_guard as r
from tools.twwf.tests import registered


class ReleaseRenderer(unittest.TestCase):
    def test_successor_needs_exactly_the_supplied_predecessor(self):
        for method in (r.control, r.clearance):
            with self.assertRaises(ValueError):
                method(b"#!/bin/bash\n")
        for name in (r.STANDARD, r.HELD):
            with self.assertRaises(ValueError):
                r.session(b"#!/bin/bash\n", name)
        with self.assertRaises(ValueError):
            r.session(b"", r.digest(b""))

    def test_spend_before_watcher_and_ack_only_after_cleanup(self):
        fake = b'operator_socket=$evidence/.operator.sock\n    rm -- "$proof" "$flag" || exit 75\n'
        with patch.object(r, "HELD", r.digest(fake)):
            code = r.session(fake, r.HELD)
        self.assertLess(code.index(b"spend 1"), code.index(b"operator_socket"))
        self.assertGreater(code.index(b"drain 1"), code.index(b"rm --"))
        self.assertIn(b'"$minutes" "$zip" "$expected" "$mode" "$name" || exit 75', code)
        with patch.object(r, "HELD", r.digest(fake + fake)), self.assertRaises(ValueError):
            r.session(fake + fake, r.HELD)

    def test_both_monitors_fail_closed_on_lost_authority(self):
        shared = r.shared()
        watcher = r.watcher()
        compile(shared, "progress.py", "exec")
        compile(watcher, "second_watch.py", "exec")
        self.assertIn(b"self.board.receipt(self.ids)\n            self.board.read(start)", shared)
        self.assertNotIn(b'post[2] == "lead"', shared)
        self.assertIn(b"record.stop()", shared)
        self.assertIn(b"record.stop()", watcher)
        self.assertLess(watcher.index(b"drain(record)\n"), watcher.index(b'["drain", "2", name]'))
        self.assertEqual(watcher.count(b'["drain", "2", name]'), 1)
        self.assertIn(b"close(name)\n            drain()\n        raise", watcher)


load_tests = registered(ReleaseRenderer)
