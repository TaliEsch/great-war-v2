"""No host probes. Verify both launch orders and the matched peer at drain."""

import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock, patch

from tools.runner import seat_peer as p
from tools.twwf.tests import registered


class PeerProof(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.files = self.root / "orders"
        self.files.mkdir()
        self.scopes = Mock(return_value=(None, (), ()))
        self.state = Mock(return_value="closed")
        self.enterContext(patch.dict(p.S, sample=self.scopes, game_state=self.state))
        self.permit = Mock()
        self.enterContext(patch.dict(p.P, permit=self.permit))
        self.enterContext(patch.dict(p.C["WINDOW"], live=Mock()))
        self.peer = Mock(return_value=None)
        self.enterContext(patch.object(p, "ticket", self.peer))

    def assign(self, seat, run):
        folder = self.files / run
        folder.mkdir()
        lease = p.Q["lease"](seat, run, "c" * 64, 0, "start")
        self.peer.return_value = SimpleNamespace(
            seat=seat, run=run, data={"pair": "P402b"}, orders=self.files, path=folder, ticket=lease
        )
        p.Q["create"](self.files / ("active-" + seat), p.Q["encode"](lease))

    def check(self, seat, allowed="P401a"):
        return p.snapshot(self.root, self.root, (seat, "P402b"), allowed)

    def test_cold_requires_no_unattributed_process_or_socket(self):
        self.assertEqual(self.check("2")["peer"], "")
        for raw in ((None, (80,), ()), (None, (), (81,)), ((80,), (), (80,))):
            self.scopes.return_value = raw
            with self.assertRaises(ValueError):
                self.check("1")
        self.scopes.return_value = (None, (), ())
        sock = p.P["endpoint"](self.root, "1")
        sock.parent.mkdir()
        sock.symlink_to("gone")
        with self.assertRaises(ValueError):
            self.check("2")

    def test_copy_one_first_requires_same_isolated_ancestor(self):
        self.assign("1", "P401a")
        pair = (44, 77, 2, 55, 88, 66, [], (b":31", b"gamescope-1", b"44"))
        self.scopes.return_value = (pair, (), (44,))
        self.assertEqual(self.check("2")["identity"]["scope"], 44)
        self.permit.assert_called_with(self.root, "1", "P401a")
        for raw in ((pair, (), (45,)), (pair, (), (44, 45)), (pair, (44,), (44,)), (None, (), ())):
            self.scopes.return_value = raw
            with self.assertRaises(ValueError):
                self.check("2")
        self.scopes.side_effect = [(pair, (), (44,)), ((44, 78, *pair[2:]), (), (44,))]
        with self.assertRaises(ValueError):
            self.check("2")

    def test_scope_identity_before_and_after_wayland_rename(self):
        scope = self.root / "66"
        scope.mkdir()
        exe = scope / "exe"
        exe.symlink_to("/usr/games/gamescope")
        command = scope / "cmdline"
        command.write_bytes(b"gamescope\0--backend\0")
        proc = Mock()
        self.enterContext(patch.dict(p.S, process=proc))
        for name in (b"gamescope", b"gamescope-wl"):
            proc.return_value = (b"66 (" + name, 44, 66, 200)
            self.assertEqual(p.scope_tick(self.root, 66, 150), 200)
            self.assertRaises(ValueError, p.scope_tick, self.root, 66, 201)
        proc.return_value = (b"66 (gamescope-wlx", 44, 66, 200)
        self.assertRaises(ValueError, p.scope_tick, self.root, 66, 150)
        proc.return_value = (b"66 (gamescope-wl", 44, 66, 200)
        command.write_bytes(b"gamescope-wl\0")
        self.assertRaises(ValueError, p.scope_tick, self.root, 66, 150)
        command.write_bytes(b"gamescope\0")
        exe.unlink()
        exe.symlink_to("/other/gamescope")
        self.assertRaises(ValueError, p.scope_tick, self.root, 66, 150)

    def test_copy_two_first_requires_operator_service_and_scope(self):
        self.assign("2", "P401a")
        self.scopes.return_value = (None, (44,), (66,))
        self.state.return_value = "open"
        unit = self.enterContext(
            patch.object(p, "service", side_effect=lambda name, run=None: (11, "/game") if run else (33, "/watch"))
        )
        proc = Mock(return_value=(b"66 (gamescope", 44, 66, 200))
        scope = self.root / "66"
        scope.mkdir()
        (scope / "exe").symlink_to("/usr/games/gamescope")
        (scope / "cmdline").write_bytes(b"gamescope\0")
        tick = p.scope_tick
        self.enterContext(patch.object(p, "scope_tick", side_effect=lambda _, pid, start: tick(self.root, pid, start)))
        binding = Mock(return_value=(SimpleNamespace(folder=self.root), 100))
        self.enterContext(patch.dict(p.S, process=proc, bound=binding))
        walk = Mock(side_effect=lambda path, pid, main, group: (main, 150, group))
        self.enterContext(patch.dict(p.T["ORIGIN"], ancestry=walk))
        info = SimpleNamespace(st_dev=1, st_ino=2, st_ctime_ns=3, st_mtime_ns=110)
        self.enterContext(patch.dict(p.S, private_screen=Mock(return_value=((b":42", b"gamescope-2"), info))))
        # Prove the isolated display during loading, even before the first shot.
        early = self.check("1")
        info.st_mtime_ns = 99
        with self.assertRaises(ValueError):
            self.check("1")
        info.st_mtime_ns = 110
        socket = p.P["endpoint"](self.root, "1")
        socket.parent.mkdir()
        socket.symlink_to("stale")
        with self.assertRaises(ValueError):
            self.check("1")
        socket.unlink()
        p.Q["create"](self.root / "operator.screen", b"1:2:3 :42 gamescope-2")
        self.assertEqual(early, self.check("1"))
        self.assertEqual(self.check("1")["identity"]["tick"], 200)
        unit.assert_any_call("copy2-game.service", "P401a")
        self.permit.assert_called_with(self.root, "2", "P401a", 33)
        screen = self.root / "operator.screen"
        screen.write_bytes(b"1:2:3 junk")
        with self.assertRaises(ValueError):
            self.check("1")
        screen.write_bytes(b"1:2:3 :42 gamescope-2")
        info.st_ctime_ns = 4
        with self.assertRaises(ValueError):
            self.check("1")
        info.st_ctime_ns = 3
        proc.return_value = (b"66 (gamescope", 44, 66, 120)
        with self.assertRaises(ValueError):
            self.check("1")
        walk.side_effect = ValueError("wrong cgroup")
        with self.assertRaisesRegex(ValueError, "wrong cgroup"):
            self.check("1")

    def test_only_matched_watcher_can_report_copy_two_closure(self):
        job = SimpleNamespace(seat="2", root=self.root, run="P401a")
        with (
            patch.object(p.os, "getpid", return_value=102),
            patch.object(p, "service", return_value=(103, "/watch")) as unit,
            patch.dict(p.T["ORIGIN"], ancestry=Mock()),
            patch.dict(p.S, bound=Mock()),
            patch.dict(p.C, finished=Mock()),
        ):
            with self.assertRaises(ValueError):
                p.witness(job)
            unit.return_value = (102, "/watch")
            p.witness(job)
            p.C["finished"].assert_called_once_with(job)

    def test_requires_both_clearances_but_not_settlement(self):
        self.assign("1", "P401a")
        with self.assertRaises(ValueError):
            self.check("2", "P401b")
        self.peer.return_value.data["pair"] = "P403"
        with self.assertRaises(ValueError):
            self.check("2")
        self.peer.return_value.data["pair"] = "P402b"
        with patch.object(p, "sample", return_value={"scope": 44}):
            self.assertEqual(self.check("2")["peer"], "1")
            p.Q["create"](self.files / "P401a/drain", b"closed")
            with self.assertRaises(ValueError):
                self.check("2")

    def test_unspent_peer_can_only_be_idle_on_return(self):
        self.assign("1", "P401a")
        folder = self.files / "P401a"
        p.Q["create"](folder / "issued", b"issued")
        p.Q["create"](folder / "peer", p.Q["encode"](dict(peer="2", run="P402b")))
        self.enterContext(patch.dict(p.C["ORDER"], header=Mock()))
        self.enterContext(patch.dict(p.C["WINDOW"], live=Mock(side_effect=FileNotFoundError)))
        with self.assertRaises(FileNotFoundError):
            self.check("2")

        def closing():
            return p.snapshot(self.root, self.root, ("2", "P402b"), "P401a", closing=True)

        self.assertEqual(closing(), dict(peer="", run="", identity={}))
        self.scopes.side_effect = [(None, (), ()), (None, (30,), ())]
        with self.assertRaises(ValueError):
            closing()
        self.scopes.side_effect = None
        (folder / "peer").write_bytes(p.Q["encode"](dict(peer="2", run="P402c")))
        with self.assertRaises(ValueError):
            closing()
        (folder / "peer").write_bytes(p.Q["encode"](dict(peer="2", run="P402b")))
        p.Q["create"](folder / "drain", b"drained")
        with self.assertRaises(ValueError):
            closing()

    def test_replaced_peer_and_missing_handback_block_exit(self):
        before = dict(peer="1", run="P401a", identity={"scope": 44, "tick": 51})
        job = SimpleNamespace(path=self.root, orders=self.files)
        p.Q["create"](self.root / "peer", p.Q["encode"](before))
        probe = self.enterContext(patch.object(p, "inspect_peer", return_value=p.Q["encode"](before)))
        p.returned(job)
        probe.return_value = p.Q["encode"](dict(peer="", run="", identity={}))
        with self.assertRaises(FileNotFoundError):
            p.returned(job)
        self.assign("1", "P401a")
        p.Q["create"](self.files / "P401a/closed", p.Q["encode"](dict(lease=dict(seat="1", run="P401a"))))
        p.returned(job)
        probe.return_value = p.Q["encode"](dict(before, identity={"scope": 44, "tick": 52}))
        with self.assertRaises(ValueError):
            p.returned(job)


load_tests = registered(PeerProof)
