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

    def test_copy_two_spends_after_idle_and_clearance_names_partner(self):
        source = b"""  [[ $(state) = CLOSED ]] && timeout -k 1 5 python3 -IB "$W" idle "$job" || reject
  M=$2
  [[ ! -e $D/tester2/.operator.sock && ! -L $D/tester2/.operator.sock ]] || reject
  systemd-run"""
        with patch.object(r, "CONTROL", r.digest(source)):
            rendered = r.control(source)
        self.assertLess(rendered.index(b"operator.started"), rendered.index(b'idle "$job"'))
        self.assertLess(rendered.index(b".operator.sock"), rendered.index(b'spend 2 "$job" "$M" || reject'))
        self.assertLess(rendered.index(b"spend 2"), rendered.index(b"systemd-run"))
        self.assertEqual(rendered.count(b"spend 2"), 1)
        clear = b'''"$HOME/setup/copy2.sh" status 2>&1 | grep -q '^CLOSED'; say $? "copy 2 closed"'''
        with patch.object(r, "CLEAR", r.digest(clear)):
            self.assertEqual(
                r.clearance(clear),
                b'python3 -IB "$G/seat.py" preflight 1 "$run"; say $? "Copy 2 absent or paired and attributed"',
            )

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
