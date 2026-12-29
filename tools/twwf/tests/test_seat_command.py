"""Verify strict operator command routing without a session, units, CPU jobs or a board."""

import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from tools.runner import seat
from tools.twwf.tests import registered


class Commands(unittest.TestCase):
    def setUp(self):
        self.home = Path("/mock")
        self.job = Mock(seat="2", run="P412c")
        self.grant = Mock(return_value=False)
        self.consume = Mock()
        self.settle = Mock()
        self.finish = Mock()
        self.enterContext(patch.dict(seat.PEER, ticket=Mock(return_value=self.job)))
        self.enterContext(patch.dict(seat.ORDER, spend=self.consume))
        self.enterContext(patch.dict(seat.W, reserve=self.grant, settled=self.settle))
        self.enterContext(patch.dict(seat.C, handback=self.finish))

    def call(self, *args):
        return seat.dispatch(self.home, self.home / "game", list(args))

    def test_only_true_reservations_authorize_actions(self):
        self.assertFalse(self.call("load", "2", "P412c", "1"))
        self.grant.assert_called_once_with(self.job, 1, "load")
        self.assertTrue(self.call("settled", "2", "P412c", "0"))
        self.settle.assert_called_once_with(self.job, 0)
        self.grant.return_value = True
        self.assertTrue(self.call("exit", "2", "P412c", "2"))
        self.assertTrue(self.call("handback", "2", "P412c", "2"))
        self.finish.assert_called_once_with(self.job, 2, seat.PEER["returned"])
        self.assertTrue(self.call("spend", "2", "P412c", "60"))
        self.consume.assert_called_once_with(self.job, ["60"], seat.check)

    def test_bad_arity_name_index_and_routes_have_no_effect(self):
        for args in [
            ("exit", "2", "P412c", "-1"),
            ("load", "1", "P412c", "01"),
            ("load", "2", "P412d", "1"),
            ("settled", "3", "P412c", "0"),
            ("fire", "2", "P412c", "0"),
            ("drain", "2", "P412c", "one"),
            ("settled", "2", "p412c", "1"),
            ("stop", "2", "P412c"),
        ]:
            with self.subTest(args=args), self.assertRaises(ValueError):
                self.call(*args)
        for call in (self.consume, self.grant, self.settle, self.finish):
            call.assert_not_called()

    def test_only_admission_contention_can_report_wait(self):
        with (
            patch.object(seat, "ROOT", Path.home() / "Tali/AI/GreatWar"),
            patch.object(seat.sys, "flags", Mock(isolated=1, dont_write_bytecode=1)),
            patch.object(seat.os, "umask"),
            patch("builtins.print") as output,
            patch.object(seat, "dispatch", side_effect=seat.Q["BusyError"]()) as launch,
        ):
            for command in ("load", "issue", "spend", "drain"):
                with patch.object(seat.sys, "argv", ["seat.py", command]):
                    if command in ("load", "issue"):
                        seat.main()
                        self.assertTrue(output.call_args.args[0].startswith("WAIT:"))
                    else:
                        with self.assertRaises(BlockingIOError):
                            seat.main()
            launch.side_effect = BlockingIOError()
            with patch.object(seat.sys, "argv", ["seat.py", "issue"]), self.assertRaises(BlockingIOError):
                seat.main()

    def test_issue_checks_actual_niceness_before_transition(self):
        issue = Mock(return_value=True)
        with (
            patch.object(seat.os, "setpriority") as lower,
            patch.object(seat.os, "getpriority", return_value=18) as actual,
            patch.dict(seat.T, Ticket=Mock(return_value=self.job)),
            patch.dict(seat.ORDER, issue=issue),
        ):
            with self.assertRaises(ValueError):
                self.call("issue", "2", "P412c", "a" * 64)
            issue.assert_not_called()
            actual.return_value = 19
            self.assertTrue(self.call("issue", "2", "P412c", "a" * 64))
            lower.assert_called_with(seat.os.PRIO_PROCESS, 0, 19)
            issue.assert_called_once()

    def test_admission_rechecks_memory_temperature_and_disk(self):
        reading = Mock()
        reading.read_text.return_value = "64000"
        drive = Mock(free=seat.MIN_BYTES)
        with (
            patch.object(seat.runpy, "run_path", return_value={"sensor": lambda: reading}),
            patch.object(Path, "read_text", return_value="MemAvailable: 9437184 kB\n") as memory,
            patch.object(seat.shutil, "disk_usage", return_value=drive),
        ):
            seat.capacity(self.home)
            for bad in ["0", "85000", "unknown"]:
                reading.read_text.return_value = bad
                with self.assertRaises(ValueError):
                    seat.capacity(self.home)
            reading.read_text.return_value = "84999"
            memory.return_value = "MemAvailable: 9437183 kB\n"
            with self.assertRaises(ValueError):
                seat.capacity(self.home)
            memory.return_value = "MemAvailable: 9437184 kB\n"
            drive.free -= 1
            with self.assertRaises(ValueError):
                seat.capacity(self.home)


load_tests = registered(Commands)
