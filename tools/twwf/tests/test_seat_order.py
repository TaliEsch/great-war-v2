"""Exercise both independent jobs with local fake dispatchers, locks and records."""

import fcntl
import tempfile
import time
import unittest
from datetime import UTC, datetime
from pathlib import Path
from unittest.mock import Mock, patch

from tools.runner import seat, seat_peer
from tools.runner import seat_close as c
from tools.runner import seat_order as o
from tools.runner import seat_window as w
from tools.runner.seat_ticket import Ticket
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
        self.generation = o.generation
        self.actor = Mock(return_value=OP)
        self.enterContext(patch.object(o, "generation", self.actor))
        self.auth = Mock(return_value=("ses_A", "msg_X:1", 123))
        self.enterContext(patch.dict(o.origin, authenticate=self.auth, operator=Mock(return_value=OP)))
        self.parent = Mock(return_value=[35, 777, "/tester1"])
        for origin in (o.origin, c.ORDER["origin"]):
            self.enterContext(patch.dict(origin, launcher=self.parent))
        self.check = Mock(return_value=b"{}\n")
        self.job = self.new("1", "P351a", pair="P352a")

    def new(self, seat, run, *, ready=True, pair=""):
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
                pair=pair,
            )
        )
        Q["create"](path / "clearance.json", raw)
        # Use the same ticket and lock exception as the dispatch CLI.
        job = o.T["Ticket"](self.home, self.folder, seat, run, o.digest(raw))
        job.evidence.mkdir(mode=0o700)
        if ready:
            job.ready(OP)
        return job

    def test_canonical_clearance_cannot_be_retargeted(self):
        job = self.job
        digest = job.ticket["clearance"]
        restored = Ticket(self.home, self.folder, job.seat, job.run, digest)
        self.assertEqual(restored.arguments, job.arguments)
        self.assertEqual(restored.ticket, job.ticket)
        with self.assertRaises(ValueError):
            Ticket(self.home, self.folder, "2", job.run, digest)
        path = job.path / "clearance.json"
        path.write_bytes(Q["encode"](dict(job.data, minutes=46)))
        with self.assertRaises(ValueError):
            Ticket(self.home, self.folder, job.seat, job.run, digest)

    def start(self, job):
        # Deterministic millisecond resolution, never flaky on a fast filesystem.
        issued = o.T["load"](job.path / "issued")["issued"]
        stamp = datetime.fromtimestamp(issued + 0.01, UTC).strftime("%Y-%m-%d %H:%M:%S.%f")[:-3] + "Z"
        self.enterContext(patch.object(o.time, "time", return_value=issued + 0.02))
        Q["create"](job.evidence / "phase.log", f"{stamp} LOAD_START {job.run} quiet\n".encode())

    def test_refresh_clock_limits_and_identity(self):
        path = self.setup / "tester-refresh.py"
        source = b"# not executed"
        Q["create"](path, source)
        posts = o.B["Posts"](self.home)
        gen = Mock(return_value=("125", 1500000))
        completed = Mock(return_value=(["p", "q"], None))
        with (
            patch.object(o.runpy, "run_path", return_value=dict(generation=gen, completed=completed)) as load,
            patch.object(o.time, "time", return_value=200),
            patch.object(o.time, "monotonic", return_value=4),
            patch.dict(o.origin, service=lambda seat: (125, "/tester"), ancestry=Mock(return_value=OP)),
        ):

            def read():
                return self.generation(self.home, self.job, posts)

            with self.assertRaises(ValueError):
                read()
            load.assert_not_called()
            with patch.object(o, "REFRESH", o.digest(source)):
                self.assertEqual(read(), OP)
                completed.assert_called_once_with(self.home, 1, 197.5, posts.raw.decode())
                for completed.return_value in [([1, 2, 3], None), ([], "pending")]:
                    with self.assertRaises(ValueError):
                        read()
                completed.return_value = ([], None)
                gen.return_value = ("500", 1500000)
                with self.assertRaises(ValueError):
                    read()
                gen.side_effect = [("125", 1500000), ("125", 1500001)]
                with self.assertRaises(ValueError):
                    read()
                load.side_effect = lambda _path: path.write_bytes(b"# changed")
                with self.assertRaises(ValueError):
                    read()

    def test_rejected_peer_never_reserves_other_seat(self):
        for probes in [[ValueError()], [b"first", ValueError()], [b"first", b"other"]]:
            with self.assertRaises(ValueError):
                o.issue(self.home, self.job, Mock(side_effect=probes))
            self.assertFalse(self.job.schedule.quiet.exists())
            self.assertFalse((self.job.path / "issued").exists())
            self.assertFalse((self.job.path / "peer").exists())

    def test_first_claim_either_seat_not_transferable(self):
        first = self.new("2", "P352")
        self.assertTrue(o.issue(self.home, first, self.check))
        self.auth.assert_called_with(self.home, "prep2", o.command(first))
        with self.assertRaises(ValueError):
            o.issue(self.home, self.job, Mock(side_effect=ValueError("unpaired")))
        self.assertFalse(Q["present"](self.job.schedule.quiet))
        self.assertFalse(Q["present"](self.job.path / "issued"))
        with self.assertRaises(ValueError):
            o.issue(self.home, first, self.check)
        self.start(first)
        with self.assertRaises(ValueError):
            o.spend(first, ["46"], self.check)
        o.spend(first, ["45"], self.check)
        with self.assertRaises(FileExistsError):
            o.spend(first, ["45"], self.check)

    def test_checkpoint_and_receipt_without_private_path(self):
        self.assertTrue(o.issue(self.home, self.job, self.check))
        post = self.board.read_bytes()
        self.assertIn(b"minutes=45 --carryover-capture P351-INTEL", post)
        self.assertNotIn(b"/kit.zip", post)
        self.board.write_bytes(post.replace(b"P351-INTEL", b"P351-OTHER"))
        self.start(self.job)
        with self.assertRaises(ValueError):
            o.spend(self.job, self.job.arguments, self.check)

    def test_wait_outlives_clearance_never_claims_quiet(self):
        with Q["locked"](self.folder / "cpu.lock"):
            self.assertFalse(o.issue(self.home, self.job, self.check))
        with patch.object(o.time, "time", return_value=time.time() + 301), self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)
        self.assertNotIn(b"GO", self.board.read_bytes())
        self.assertFalse(Q["present"](self.job.path / "issued"))
        self.assertFalse(Q["present"](self.job.schedule.quiet))

    def test_maintenance_blocks_issue_and_spend_without_blocking_drain(self):
        hold = self.folder / "hold"
        hold.symlink_to("missing")
        with self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)
        self.assertNotIn(b"GO", self.board.read_bytes())
        hold.unlink()
        self.assertTrue(o.issue(self.home, self.job, self.check))
        self.start(self.job)
        hold.touch()
        with self.assertRaises(ValueError):
            o.spend(self.job, self.job.arguments, self.check)
        self.assertFalse(Q["present"](self.job.path / "spent"))

    def test_uncertain_publication_irrevocable(self):
        with patch.object(o.B["Posts"], "append", side_effect=OSError), self.assertRaises(OSError):
            o.issue(self.home, self.job, self.check)
        self.assertTrue(Q["present"](self.job.path / "issued"))
        self.assertFalse(Q["present"](self.job.schedule.quiet))
        with self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)
        self.assertNotIn(b"GO", self.board.read_bytes())

    def test_lost_delivery_cannot_start_late_or_issue_again(self):
        self.assertTrue(o.issue(self.home, self.job, self.check))
        with patch.object(o.time, "time", return_value=time.time() + 226), self.assertRaises(ValueError):
            o.spend(self.job, self.job.arguments, self.check)
        with self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)
        self.assertEqual(self.board.read_bytes().count(b"GO P351a"), 1)
        self.assertFalse(Q["present"](self.job.schedule.quiet))

    def test_cpu_and_refresh_locks_then_changed_ready(self):
        gate = self.setup / "tester1.refresh.lock"
        with Q["locked"](gate), self.assertRaises(BlockingIOError):
            o.issue(self.home, self.job, self.check)
        with (self.folder / "cpu.lock").open() as cpu:
            fcntl.flock(cpu, fcntl.LOCK_SH)
            self.assertFalse(o.issue(self.home, self.job, self.check))
            self.assertFalse(Q["present"](self.job.schedule.quiet))
        self.actor.return_value = (125, 111, "/tester")
        with self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)
        self.assertNotIn(b"GO", self.board.read_bytes())

    def test_emergency_writer_not_blocked_by_peer_probe(self):
        def post(_job):
            with Q["locked"](self.home / "DLL-HANDOFF.md.lock"):
                self.post("status updated while observing peer")
            return b"{}\n"

        self.assertFalse(o.issue(self.home, self.job, post))
        self.assertFalse(Q["present"](self.job.path / "issued"))
        self.assertFalse(Q["present"](self.job.path / "peer"))
        self.assertNotIn(b"GO", self.board.read_bytes())
        self.assertTrue(o.issue(self.home, self.job, self.check))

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
            o.spend(self.job, self.job.arguments, self.check)
        with self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)

    def active(self):
        self.assertTrue(o.issue(self.home, self.job, self.check))
        self.start(self.job)
        o.spend(self.job, self.job.arguments, self.check)
        self.enterContext(patch.dict(w.ORDER["origin"], operator=Mock(return_value=OP)))
        self.enterContext(patch.dict(w.P, permit=Mock(return_value=self.job.run)))

    def observed(self, index, report=True):
        text = f"SETTLED P351a {index} HQ visible"
        stamp = datetime.fromtimestamp(time.time(), UTC).strftime("%Y-%m-%d %H:%M:%S.%f")[:-3] + "Z"
        with (self.job.evidence / "phase.log").open("a") as log:
            log.write(f"{stamp} {text}\n")
        if report:
            self.post(text)

    def post(self, text):
        o.B["Posts"](self.home).append(("- 2026-12-29 09:12 UTC Tester1 → Prep1: " + text).encode())

    def test_simultaneous_loads_do_not_grant_or_release_exit(self):
        self.active()
        self.observed(0, False)
        self.assertFalse(Q["present"](self.job.schedule.quiet))
        self.post("SETTLED P351a 0 HQ visible")
        for index, kind in ((2, "exit"), (1, "load"), (0, "start")):
            with self.assertRaises(ValueError):
                w.reserve(self.job, index, kind)
        self.observed(1)
        self.assertTrue(w.reserve(self.job, 1, "exit"))
        self.observed(2)
        with self.assertRaises(ValueError):
            w.reserve(self.job, 1, "exit")
        self.assertTrue(Q["present"](self.job.schedule.quiet))

    def test_unstable_peer_does_not_block_exit_or_publish(self):
        self.check.side_effect = [b"{}", b"changed"]
        with self.assertRaises(ValueError):
            o.issue(self.home, self.job, self.check)
        for file in (self.job.schedule.quiet, self.job.path / "issued", self.job.path / "peer"):
            self.assertFalse(Q["present"](file))

    def test_transient_cpu_and_gate_contention_retries_only_acquisition(self):
        self.assertTrue(o.issue(self.home, self.job, self.check))
        self.start(self.job)
        self.check.reset_mock()
        with (self.folder / "gate.lock").open() as gate, (self.folder / "cpu.lock").open() as cpu:
            fcntl.flock(gate, fcntl.LOCK_EX)
            fcntl.flock(cpu, fcntl.LOCK_SH)
            locks = iter((gate, cpu))

            def release(_delay):
                self.assertFalse(Q["present"](self.job.path / "spent"))
                fcntl.flock(next(locks), fcntl.LOCK_UN)

            with patch.object(o.time, "sleep", side_effect=release) as wait:
                o.spend(self.job, self.job.arguments, self.check)
            self.assertEqual(wait.call_count, 2)
        self.check.assert_called_once_with(self.job)
        self.assertTrue(Q["present"](self.job.path / "spent"))

    def test_contention_never_repeats_a_failed_transaction(self):
        self.assertTrue(o.issue(self.home, self.job, self.check))
        self.start(self.job)
        with (
            patch.object(o.time, "sleep") as wait,
            Q["locked"](self.folder / "cpu.lock"),
            self.assertRaises(BlockingIOError),
        ):
            o.spend(self.job, self.job.arguments, self.check)
        self.assertEqual(wait.call_count, 40)
        check = Mock(side_effect=Q["BusyError"]("probe"))
        with self.assertRaises(BlockingIOError):
            o.spend(self.job, self.job.arguments, check)
        check.assert_called_once_with(self.job)
        self.assertFalse(Q["present"](self.job.path / "spent"))

    def test_other_exit_remains_intact_on_start(self):
        ticket = Q["lease"]("2", "P458a", "f" * 64, 1, "exit")
        self.assertTrue(self.job.schedule.reserve(ticket))
        self.assertFalse(o.issue(self.home, self.job, self.check))
        self.assertEqual(Q["read"](self.job.schedule.quiet), Q["encode"](ticket))
        self.assertFalse(Q["present"](self.job.path / "issued"))

    def test_monitor_binds_spent_phase_and_active_seat(self):
        self.active()
        ids = o.T["load"](self.job.path / "spent")["ids"]
        with patch.object(Path, "home", return_value=self.home):
            exact = seat.check_claim(self.home, "1", self.job.run, ids)
            self.assertIn(exact, self.board.read_bytes())
            with self.assertRaises(ValueError):
                seat.check_claim(self.home, "1", self.job.run, [*ids, 1])
            Q["create"](self.job.path / "closed", b"closed")
            with self.assertRaises(ValueError):
                seat.check_claim(self.home, "1", self.job.run, ids)

    def test_lost_monitor_buried_stop_no_release(self):
        self.active()
        self.observed(0)
        with patch.dict(w.P, permit=Mock(side_effect=OSError())), self.assertRaises(OSError):
            w.reserve(self.job, 1, "exit")
        with (self.job.evidence / "phase.log").open("a") as log:
            log.write("STOP\n")
        self.observed(0, False)
        with self.assertRaisesRegex(ValueError, "operator STOP"):
            w.reserve(self.job, 1, "exit")
        self.assertFalse(Q["present"](self.job.schedule.quiet))
        self.assertTrue(Q["present"](self.job.orders / "active-1"))

    def exiting(self):
        self.active()
        self.observed(0)
        self.enterContext(patch.dict(c.ORDER["origin"], operator=Mock(return_value=OP)))
        self.assertTrue(w.reserve(self.job, 1, "exit"))

    def test_standby_blocks_rotation_without_blocking_the_other_cold_seat(self):
        slot = self.job.orders / "active-1"
        self.assertEqual(Q["read"](slot), Q["encode"](self.job.ticket))
        self.assertIsNone(seat_peer.ticket(self.home, self.folder, "1"))
        with self.assertRaises(FileExistsError):
            self.new("1", "P351c")
        Q["create"](self.job.path / "peer", b"partial")
        with self.assertRaises(ValueError):
            seat_peer.ticket(self.home, self.folder, "1")

    def finish_held_exit(self):
        self.assertTrue(Q["present"](self.job.schedule.quiet))
        self.assertTrue(Q["present"](self.job.orders / "active-1"))
        c.handback(self.job, 1, self.check)

    def test_refresh_contention_leaves_exit_and_pilot_reserved(self):
        self.exiting()
        c.finished(self.job)
        self.post("DRAINED P351a CLOSED programs left 0")
        with self.job.refresh_lock(), self.assertRaises(BlockingIOError):
            c.handback(self.job, 1, self.check)
        self.finish_held_exit()

    def test_exit_outpaces_an_unspent_second_order(self):
        self.check.return_value = Q["encode"](dict(peer="", run="", identity={}))
        self.active()
        second = self.new("2", "P352a", pair="P351a")
        proof = Q["encode"](dict(peer="1", run="P351a", identity={"scope": 44}))
        self.assertTrue(o.issue(self.home, second, Mock(return_value=proof)))
        self.enterContext(patch.dict(c.ORDER["origin"], operator=Mock(return_value=OP)))
        self.assertTrue(w.reserve(self.job, 1, "exit"))
        with self.assertRaises(ValueError):
            o.spend(second, second.arguments, Mock(return_value=proof))
        c.finished(self.job)
        self.post("DRAINED P351a CLOSED programs left 0")
        with patch.object(seat_peer, "sample", return_value={}) as sample:
            c.handback(self.job, 1, seat_peer.returned)
        self.assertEqual(sample.call_count, 2)
        sample.assert_called_with(self.home, "", "")
        self.assertFalse(Q["present"](self.job.schedule.quiet))
        self.assertFalse(Q["present"](self.job.orders / "active-1"))
        self.assertTrue(Q["present"](second.orders / "active-2"))
        self.assertFalse(Q["present"](second.path / "spent"))

    def test_handback_requires_both_proofs_and_idle(self):
        self.exiting()
        with self.assertRaises(FileNotFoundError):
            c.handback(self.job, 1, self.check)
        c.finished(self.job)
        self.post("DRAINED P351a CLOSED programs left 1")
        with self.assertRaises(ValueError):
            c.handback(self.job, 1, self.check)
        self.post("DRAINED P351a CLOSED programs left 0")
        with self.assertRaises(OSError):
            c.handback(self.job, 1, Mock(side_effect=OSError()))
        self.finish_held_exit()
        self.assertFalse(Q["present"](self.job.schedule.quiet))
        self.assertFalse(Q["present"](self.job.orders / "active-1"))
        with self.assertRaises(ValueError):
            c.handback(self.job, 1, self.check)

    def test_failed_or_unscheduled_exit_cannot_unlock_the_gate(self):
        self.active()
        with self.assertRaises(ValueError):
            c.finished(self.job)
        self.observed(0)
        self.assertTrue(w.reserve(self.job, 1, "exit"))
        with (self.job.evidence / "phase.log").open("a") as log:
            log.write("STOP\n")
        with self.assertRaisesRegex(ValueError, "operator STOP"):
            c.finished(self.job)
        self.assertTrue(Q["present"](self.job.schedule.quiet))
        self.assertFalse(Q["present"](self.job.path / "drain"))

    def test_no_advance_report_or_concealed_stop(self):
        self.exiting()
        report = "DRAINED P351a CLOSED programs left 0"
        self.post(report)
        c.finished(self.job)
        with self.assertRaises(ValueError):
            c.handback(self.job, 1, self.check)
        o.B["Posts"](self.home).append("- 2026-12-29 09:12 UTC lead → Tester1: [NOW] STOP P351a".encode())
        self.post(report)
        with self.assertRaisesRegex(ValueError, "operator STOP"):
            c.handback(self.job, 1, self.check)
        self.assertTrue(Q["present"](self.job.schedule.quiet))

    def test_other_shell_cannot_write_runner_drain(self):
        self.exiting()
        self.parent.return_value = [35, 778, "/tester1"]
        with self.assertRaises(ValueError):
            c.finished(self.job)
        self.assertFalse(Q["present"](self.job.path / "drain"))

    def test_operator_or_phase_replaced_at_handback(self):
        self.exiting()
        c.finished(self.job)
        self.post("DRAINED P351a CLOSED programs left 0")
        with (
            patch.dict(c.ORDER["origin"], operator=Mock(return_value=(125, 112, "/tester"))),
            self.assertRaises(ValueError),
        ):
            c.handback(self.job, 1, self.check)
        log = self.job.evidence / "phase.log"
        backup = log.rename(log.with_suffix(".old"))
        Q["create"](log, backup.read_bytes())
        with self.assertRaises(ValueError):
            c.handback(self.job, 1, self.check)
        self.assertTrue(Q["present"](self.job.schedule.quiet))

    def test_peer_changed_after_publication_or_substituted_receipt(self):
        self.assertTrue(o.issue(self.home, self.job, self.check))
        self.start(self.job)
        self.check.return_value = b'{"changed":true}\n'
        with self.assertRaises(ValueError):
            o.spend(self.job, self.job.arguments, self.check)
        (self.job.path / "peer").write_bytes(self.check.return_value)
        with self.assertRaises(ValueError):
            o.spend(self.job, self.job.arguments, self.check)
        self.assertFalse(Q["present"](self.job.path / "spent"))

    def test_live_seat_cannot_receive_second_order(self):
        self.active()
        self.observed(0)
        other = self.new("1", "P351b", ready=False)
        with self.assertRaises(FileExistsError):
            other.ready(OP)
        with self.assertRaises(ValueError):
            o.issue(self.home, other, self.check)
        self.assertFalse(Q["present"](other.path / "issued"))


load_tests = registered(DirectDispatch)
