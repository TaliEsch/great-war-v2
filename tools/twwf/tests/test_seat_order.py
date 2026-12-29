"""Exercise both independent jobs with local fake dispatchers, locks and records."""

import fcntl
import tempfile
import time
import unittest
from datetime import UTC, datetime
from pathlib import Path
from unittest.mock import Mock, patch

from tools.runner import seat_order as o
from tools.twwf.tests import registered

Q = o.Q
OP = (125, 110, "/tester")


class DirectDispatch(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.setup = self.home / "setup"
        self.setup.mkdir()
        self.folder = self.setup / "gw-schedule"
        self.folder.mkdir(mode=0o700)
        (self.folder / "orders").mkdir(mode=0o700)
        for lock in ("gate.lock", "cpu.lock"):
            Q["create"](self.folder / lock, b"")
        for n in ("1", "2"):
            Q["create"](self.setup / f"tester{n}.refresh.lock", b"")
        for name in ("play-evidence", "tester2"):
            (self.home / name).mkdir(mode=0o700)
        Q["create"](self.home / "DLL-HANDOFF.md.lock", b"")
        self.board = self.home / "DLL-HANDOFF.md"
        self.board.write_bytes(b"# Holds\n" + o.B["P"]["EDGE"])
        self.actor = Mock(return_value=OP)
        self.enterContext(patch.object(o, "generation", self.actor))
        self.auth = Mock(return_value=("ses_A", "msg_X:1", 123))
        self.enterContext(patch.dict(o.origin, authenticate=self.auth, operator=Mock(return_value=OP)))
        self.check = Mock()
        self.job = self.new("1", "P351a")

    def new(self, seat, run):
        path = self.folder / "orders" / run
        path.mkdir(mode=0o700)
        Q["create"](path / "proof", b"final")
        extra = ["/kit.zip", "c" * 64, "--carryover-capture", "P351-INTEL"] if seat == "1" else []
        raw = Q["encode"](
            dict(
                seat=seat,
                run=run,
                minutes=45,
                extra=extra,
                proof=o.digest(b"final"),
                approved=int(time.time()),
                pair="",
            )
        )
        Q["create"](path / "clearance.json", raw)
        job = o.T["Ticket"](self.home, self.folder, seat, run, o.digest(raw))
        job.evidence.mkdir(mode=0o700)
        job.ready(OP)
        return job

    def start(self, job):
        stamp = datetime.now(UTC).strftime("%Y-%m-%d %H:%M:%S.%f")[:-3] + "Z"
        Q["create"](job.evidence / "phase.log", f"{stamp} LOAD_START {job.run} quiet\n".encode())

    def test_first_claim_either_seat_not_transferable(self):
        first = self.new("2", "P352")
        self.assertTrue(o.issue(self.home, first, self.check))
        self.auth.assert_called_with(self.home, "prep2", o.command(first))
        self.assertFalse(o.issue(self.home, self.job, self.check))
        self.assertFalse(Q["present"](self.job.path / "issued"))
        with self.assertRaises(ValueError):
            o.issue(self.home, first, self.check)
        self.start(first)
        with self.assertRaises(ValueError):
            o.spend(first, ["46"])
        o.spend(first, ["45"])
        with self.assertRaises(FileExistsError):
            o.spend(first, ["45"])

    def test_cpu_and_refresh_locks_then_changed_ready(self):
        gate = self.setup / "tester1.refresh.lock"
        with Q["locked"](gate), self.assertRaises(BlockingIOError):
            o.issue(self.home, self.job, self.check)
        with (self.folder / "cpu.lock").open() as cpu:
            fcntl.flock(cpu, fcntl.LOCK_SH)
            self.assertFalse(o.issue(self.home, self.job, self.check))
            self.assertEqual(Q["read"](self.job.schedule.quiet), Q["encode"](self.job.ticket))
        self.actor.return_value = (125, 111, "/tester")
        with self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)
        self.assertNotIn(b"GO", self.board.read_bytes())

    def test_legacy_go_bad_receipt_and_stale(self):
        old = self.board.read_bytes()
        line = b"- 2000-12-21 00:00 UTC lead: [NOW] GO P351a Tester2\n"
        self.board.write_bytes(line + old)
        with self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)
        self.board.write_bytes(old)
        with patch.object(o.time, "time", return_value=time.time() + 400), self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)
        (self.job.path / "proof").write_bytes(b"changed")
        with self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)

    def test_stop_before_launch_also_spends_order(self):
        self.assertTrue(o.issue(self.home, self.job, self.check))
        self.start(self.job)
        o.B["Posts"](self.home).append("- 2026-12-29 09:12 UTC lead → Tester1: [NOW] STOP P351a".encode())
        with self.assertRaisesRegex(ValueError, "operator STOP"):
            o.spend(self.job, self.job.arguments)
        with self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)


load_tests = registered(DirectDispatch)
