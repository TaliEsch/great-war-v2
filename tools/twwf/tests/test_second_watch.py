"""Copy 2 lifecycle only. No real launcher, systemd, graphics or process table."""

import contextlib
import io
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, Mock, patch

from tools.runner import guard_files
from tools.runner import second_guard as guard
from tools.runner import second_watch as w
from tools.twwf import thermal
from tools.twwf.tests import registered


class SecondWatch(unittest.TestCase):
    def test_peer_budgets_nest_with_room_for_io(self):
        limits = w.FILES
        self.assertEqual(limits["LOCK_SECONDS"], guard_files.LOCK_SECONDS)
        self.assertEqual(limits["REPLAY_SECONDS"], guard_files.REPLAY_SECONDS)
        probe = limits["PROBE_SECONDS"]
        self.assertGreater(probe, w.PEER_SECONDS + 2 * limits["LOCK_SECONDS"])
        self.assertLess(limits["LOCK_SECONDS"], 5)
        self.assertIn(f'timeout -k 1 {probe} python3 -IB "$W" inventory', guard.STATUS)
        self.assertIn(f'timeout -k 1 {probe} python3 -IB "$W" screen', guard.SETUP)
        self.assertGreater(limits["STATUS_SECONDS"], probe + 1)
        self.assertGreater(limits["IDLE_SECONDS"], limits["STATUS_SECONDS"] + 1)
        self.assertEqual(guard.ARM.count(f"timeout -k 1 {limits['IDLE_SECONDS']} "), 2)
        self.assertGreater(limits["REPLAY_SECONDS"], probe + 15 + 6 * 0.7)

    def test_control_and_service_predecessors_are_pinned(self):
        with self.assertRaises(ValueError):
            guard.controls(b"wrong")
        with self.assertRaises(ValueError):
            guard.render(b"control", b"service")

    @staticmethod
    def live(value="42000"):
        sensor = MagicMock()
        sensor.return_value.read_text.return_value = value
        return w.Lifetime(MagicMock(), {"sensor": sensor, "Window": thermal.Window, "HOLD": thermal.HOLD})

    def test_boot_then_close_stops_permissions(self):
        with patch.object(w, "game_state", side_effect=["closed", "starting", "open", "draining"]):
            live = self.live()
            self.assertTrue(live())
            self.assertTrue(live())
            self.assertTrue(live())
            self.assertFalse(live())

    def test_unstarted_job_expires(self):
        with (
            patch.object(w, "game_state", return_value="closed"),
            patch.object(w.time, "monotonic", return_value=0) as clock,
        ):
            live = self.live()
            clock.return_value = w.START_SECONDS
            with self.assertRaises(ValueError):
                live()

    def test_immediate_temperature_protection(self):
        with patch.object(w, "game_state") as state:
            for value in ("0", "95000", "", "48000\n49000", "4_8000", " 48000", "\uff14\uff18\uff10\uff10\uff10"):
                with self.assertRaises(ValueError):
                    self.live(value)()
            state.assert_not_called()

    def test_paired_heat_and_cooler_reset(self):
        for cap in (w.PAIRED_HOT, thermal.HOT):
            live = self.live()
            if cap == thermal.HOT:
                live.paired.lstat.side_effect = FileNotFoundError
            samples = [cap, cap, cap - 1, cap, cap, cap]
            live.thermal["sensor"].return_value.read_text.side_effect = map(str, samples)
            times = [second * thermal.SECOND for second in (0, 8, 9, 10, 20, 20)]
            times[-2] -= 1
            with patch.object(w.time, "monotonic_ns", side_effect=times):
                for _ in samples[:-1]:
                    live.sample()
                with self.assertRaises(ValueError):
                    live.sample()
            self.assertEqual(live.peak, cap)
            live = self.live()
            if cap == thermal.HOT:
                live.paired.lstat.side_effect = FileNotFoundError
            live.thermal["sensor"].return_value.read_text.side_effect = (str(cap), "invalid")
            live.sample()
            with self.assertRaises(ValueError):
                live.sample()

    def test_boot_in_progress_is_neither_closed_nor_ready(self):
        self.assertEqual(guard_files.service_state(3, "activating"), "starting")
        self.assertIsNone(guard_files.service_state(0, "activating"))

    def test_state_fails_closed(self):
        with patch.object(w.subprocess, "run") as run:
            for rc, text in [(0, ""), (1, "inactive"), (3, "active"), (0, "deactivating")]:
                run.return_value = Mock(returncode=rc, stdout=text)
                with self.assertRaises(ValueError):
                    self.live()()

    def test_status_fails_closed(self):
        with patch.object(w.subprocess, "run") as run:
            for text in ("", "CLOSED", "CLOSED\nprograms left: ?", "UNKNOWN\nprograms left: 0"):
                run.return_value.stdout = text
                with self.assertRaises(ValueError):
                    w.status()
            run.side_effect = subprocess.TimeoutExpired("fake", 4)
            with self.assertRaises(subprocess.TimeoutExpired):
                w.status()

    def test_never_assume_a_count_during_drain(self):
        with patch.object(w.subprocess, "run") as run, patch.object(w.time, "sleep") as wait:
            run.side_effect = [
                Mock(stdout=f"{state}\nprograms left: {n}\n")
                for state, n in [("OPEN", 0), ("DRAINING", 0), ("CLOSED", 2), ("CLOSED", 0)]
            ]
            record = MagicMock()
            w.drain(record)
            self.assertEqual(wait.call_count, 3)
            self.assertEqual(record.check.call_count, 5)

    def test_emergency_shutdown_even_without_writable_progress(self):
        record = MagicMock()
        record.check.side_effect = ValueError
        record.stop.side_effect = OSError
        with (
            patch.object(w, "receipt"),
            patch.dict(w.P, Record=Mock(return_value=record)),
            patch.object(w, "close") as close,
            patch.object(w, "drain") as drain,
            self.assertRaises(OSError),
        ):
            w.watch(None, "P255a")
        close.assert_called_once_with("P255a")
        drain.assert_called_once_with()

    def test_same_observations_through_drain(self):
        record, supervise = MagicMock(), Mock()
        with (
            patch.object(w, "receipt"),
            patch.dict(w.P, Record=Mock(return_value=record), supervise=supervise),
            patch.object(w.runpy, "run_path", return_value={"Window": thermal.Window, "HOLD": thermal.HOLD}),
            patch.object(w, "drain") as drain,
        ):
            w.watch(MagicMock(), "P255a")
        self.assertIs(supervise.call_args.args[-1], record)
        drain.assert_called_once_with(record)

    def test_previous_job_cannot_close_another(self):
        record = MagicMock()
        with (
            patch.object(w, "receipt", side_effect=FileExistsError),
            patch.dict(w.P, Record=Mock(return_value=record)),
            patch.object(w, "close") as close,
            self.assertRaises(FileExistsError),
        ):
            w.watch(None, "P255a")
        close.assert_not_called()


class Attribution(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.proc = self.root / "proc"
        self.private(".game-run-active", "")
        self.private(".game-session-screen", ":67 gamescope-2 100\n")
        self.process(100, 50, 3, "gamescope")
        (self.proc / "100/exe").symlink_to("/usr/games/gamescope")
        (self.proc / "100/cmdline").write_bytes(b"/usr/games/gamescope\0--backend\0headless\0")
        self.process(101, 100, 5, "reaper")
        self.process(102, 101, 7, "anchor")
        for name in ("self", "102"):
            ns = self.proc / name / "ns/net"
            ns.parent.mkdir(parents=True)
            ns.touch()
        self.network()

    def private(self, name, text):
        path = self.root / name
        path.write_text(text)
        path.chmod(0o600)

    def network(self):
        ino = (self.proc / "102/ns/net").stat().st_ino
        self.private(".game-session-net", f"102 7 {ino}\n")

    def process(self, pid, parent, tick, name):
        folder = self.proc / str(pid)
        folder.mkdir(parents=True, exist_ok=True)
        stat = f"{pid} ({name}) S {parent} 50 50 " + "0 " * 15 + f"{tick} 0\n"
        (folder / "stat").write_text(stat)

    def pair(self):
        return w.paired(self.root, self.proc)

    def boot(self):
        for leaf in (".game-session-screen", ".game-session-net"):
            (self.root / leaf).unlink()
        self.process(51, 50, 2, "python3")
        self.process(50, 1, 1, "bash")
        cmd = b"python3\0-IB\0" + os.fsencode(self.root / "progress.py") + b"\0watch\0001\0P286b\00050\0"
        (self.proc / "51/cmdline").write_bytes(cmd)
        (self.proc / "50/cmdline").write_bytes(b"/bin/bash\0" + os.fsencode(self.root / "game-session") + b"\0--mod\0")
        client = self.enterContext(patch.object(w.socket, "socket")).return_value.__enter__.return_value
        client.getsockopt.return_value = w.struct.pack("3i", 51, os.getuid(), 0)
        self.enterContext(patch.dict(w.P, permit=Mock(return_value="P286b")))
        return self.enterContext(patch.object(w.time, "sleep"))

    def use_test_processes(self):
        other = w.other
        self.enterContext(patch.object(w, "other", side_effect=lambda root, *_, **kw: other(root, self.proc, **kw)))
        attribute = w.attribute
        self.enterContext(
            patch.object(w, "attribute", side_effect=lambda root, _, pair: attribute(root, self.proc, pair))
        )

    def split_inventory(self, fault=None):
        delay = self.boot()
        (self.root / ".game-run-active").unlink()
        self.use_test_processes()
        members = self.enterContext(patch.object(w, "members"))

        ready_after = 11
        elapsed = 0
        active = self.root / ".game-run-active"

        def results(pattern):
            if "gamescop" not in pattern:
                return ()
            if not active.exists():
                self.private(active.name, "")
                return (109,) if fault == "residual" else ()
            if fault == "identity":
                self.process(51, 50, 4, "python3")
            elif fault == "disappeared":
                (self.root / ".game-session-net").unlink(missing_ok=True)
            elif fault == "pid":
                self.process(100, 50, 4, "gamescope")
            return (100,)

        def publish(seconds):
            nonlocal elapsed
            elapsed += seconds
            if elapsed >= ready_after:
                self.private(".game-session-screen", ":67 gamescope-2 100\n")
                self.network()

        members.side_effect = results
        delay.side_effect = publish
        with contextlib.redirect_stdout(io.StringIO()) as report:
            w.main(self.root, ["inventory"])
        self.assertEqual(report.getvalue(), "programs left: 0\nraw: 1 Copy 1 PID: 100\n")
        self.assertGreaterEqual(elapsed, ready_after)

    def test_first_idle_empty_then_authenticated_peer(self):
        self.split_inventory()

    def test_split_residual(self):
        self.assertRaises(ValueError, self.split_inventory, "residual")

    def test_split_identity(self):
        self.assertRaises(ValueError, self.split_inventory, "identity")

    def test_split_pid(self):
        self.assertRaises(ValueError, self.split_inventory, "pid")

    def test_split_lost_network(self):
        self.assertRaises(ValueError, self.split_inventory, "disappeared")

    def overlap(self, fault=None):
        delay = self.boot()
        directory = self.root / "tester2"
        directory.mkdir()
        record = Mock(folder=directory / "P281e")
        record.folder.mkdir()
        self.enterContext(patch.dict(w.P, Record=Mock(return_value=record)))
        self.enterContext(patch.object(w, "game_state", return_value="closed"))
        self.enterContext(patch.object(w.signal, "alarm"))
        self.enterContext(patch.object(w, "status", return_value=(False, True)))
        w.main(self.root, ["idle", "P281e"])
        self.use_test_processes()
        self.enterContext(patch.object(w, "members", side_effect=[(), (100,)] * 2))
        fd = os.open(directory, os.O_RDONLY)
        self.addCleanup(os.close, fd)
        stop = os.open(directory, os.O_RDONLY)
        self.addCleanup(os.close, stop)
        w.fcntl.flock(fd, w.fcntl.LOCK_EX)

        ready_after = 6
        elapsed = 0

        def publish(seconds):
            nonlocal elapsed
            elapsed += seconds
            w.fcntl.flock(stop, w.fcntl.LOCK_EX | w.fcntl.LOCK_NB)
            w.fcntl.flock(stop, w.fcntl.LOCK_UN)
            if elapsed < ready_after:
                return
            self.private(".game-session-screen", ":67 gamescope-2 100\n")
            self.network()
            if fault == "owner":
                self.process(51, 50, 8, "python3")
            if fault == "STOP":
                record.check.side_effect = ValueError("operator STOP")
            if fault == "spent":
                (record.folder / "operator.started").touch()

        delay.side_effect = publish
        w.locked_idle(self.root, "P281e", fd)
        self.assertGreaterEqual(elapsed, ready_after)
        with self.assertRaises(BlockingIOError):
            w.fcntl.flock(stop, w.fcntl.LOCK_EX | w.fcntl.LOCK_NB)

    def test_peer_after_idle_releases_stop_lock_and_rechecks(self):
        self.overlap()

    def test_peer_changed_while_unlocked(self):
        with self.assertRaises(ValueError):
            self.overlap("owner")

    def test_stop_while_unlocked(self):
        with self.assertRaisesRegex(ValueError, "operator STOP"):
            self.overlap("STOP")

    def test_spent_during_wait(self):
        with self.assertRaises(ValueError):
            self.overlap("spent")

    def test_starting_peer_screen_then_network_same_watcher_and_session(self):
        delay = self.boot()

        def publish(_seconds):
            if delay.call_count == 1:
                self.private(".game-session-screen", ":67 gamescope-2 100\n")
            else:
                self.network()

        delay.side_effect = publish
        self.assertEqual(self.pair()[:5], (100, 3, 50, 102, 7))
        self.assertEqual(delay.call_count, 2)
        w.P["permit"].assert_called_with(self.root, "1", watcher=51)

    def test_never_wait_for_stale_marker_or_unrelated_monitor(self):
        delay = self.boot()
        w.P["permit"].return_value = "P286c"
        self.assertRaises(ValueError, self.pair)
        w.P["permit"].return_value = "P286b"
        os.utime(self.root / ".game-run-active", ns=(1, 1))
        self.assertRaises(ValueError, self.pair)
        delay.assert_not_called()

    def test_peer_deadline_or_changed_active_marker_fails_closed(self):
        delay = self.boot()
        with patch.object(w.time, "monotonic", side_effect=[2, 62]):
            self.assertRaisesRegex(ValueError, "missing paired screen", self.pair)
        active = self.root / ".game-run-active"

        def replace(_seconds):
            active.rename(self.root / "old")
            self.private(active.name, "")

        delay.side_effect = replace
        self.assertRaises(ValueError, self.pair)
        delay.assert_called_once()

    def test_strict_chain_through_reaper_not_sibling(self):
        self.assertEqual(self.pair()[:5], (100, 3, 50, 102, 7))
        self.process(101, 50, 5, "sibling")
        self.process(50, 1, 1, "parent")
        with self.assertRaises(ValueError):
            self.pair()

    def test_compositor_name_change_during_drain(self):
        before = self.pair()
        self.process(100, 50, 3, "gamescope-wl")
        self.assertEqual(self.pair(), before)
        self.process(100, 50, 3, "gamescope-other")
        with self.assertRaises(ValueError):
            self.pair()

    def test_compositor_name_alone_never_identifies_executable(self):
        exe = self.proc / "100/exe"
        cmd = self.proc / "100/cmdline"
        for name in ("gamescope", "gamescope-wl"):
            self.process(100, 50, 3, name)
            exe.unlink()
            exe.symlink_to("/tmp/gamescope")
            cmd.write_bytes(b"/usr/games/gamescope\0")
            with self.assertRaises(ValueError):
                self.pair()
            exe.unlink()
            exe.symlink_to("/usr/games/gamescope")
            cmd.write_bytes(b"/usr/games/gamescope-wl\0")
            with self.assertRaises(ValueError):
                self.pair()

    def test_host_namespace_even_when_inode_matches(self):
        net = self.proc / "102/ns/net"
        net.unlink()
        net.symlink_to(self.proc / "self/ns/net")
        self.network()
        with self.assertRaises(ValueError):
            self.pair()

    def test_reused_anchor(self):
        self.process(102, 101, 9, "anchor")
        with self.assertRaises(ValueError):
            self.pair()

    def test_only_known_scope_is_exempt(self):
        for launchers, scopes, left in [((), (100,), 0), ((), (100, 111), 1), ((202,), (100,), 1)]:
            with (
                patch.object(w, "paired", return_value=self.pair()),
                patch.object(w, "members", side_effect=[launchers, scopes] * 2),
                contextlib.redirect_stdout(io.StringIO()) as report,
            ):
                w.inventory(self.root)
            self.assertEqual(report.getvalue(), f"programs left: {left}\nraw: {left + 1} Copy 1 PID: 100\n")

    def test_concurrent_exit_pid_reuse_or_changed_set(self):
        first = self.pair()
        self.process(100, 50, 6, "gamescope")
        second = self.pair()
        for pair, scopes in [(second, (100,)), (None, ()), (first, ()), (first, (100, 111))]:
            with (
                patch.object(w, "paired", side_effect=[first, pair]),
                patch.object(w, "members", side_effect=[(), (100,), (), scopes]),
                self.assertRaises(ValueError),
            ):
                w.inventory(self.root)

    def test_missing_or_unattributable_scope(self):
        with (
            patch.object(w, "paired", return_value=self.pair()),
            patch.object(w, "members", side_effect=[(), (999,)] * 2),
            self.assertRaises(ValueError),
        ):
            w.inventory(self.root)


class Screen(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.enterContext(patch.object(Path, "home", return_value=self.root))
        self.enterContext(patch.dict(w.P, permit=Mock()))
        self.name = "P255a"
        self.job = self.root / "tester2" / self.name
        for path in (self.job.parent, self.job, self.root / "setup"):
            path.mkdir(mode=0o700)
        self.file = self.root / "setup/gw-second.env"
        self.mate = self.root / ".game-session-screen"
        self.phase = self.job / "phase.log"
        self.write(self.phase, "initial")
        self.write(self.job / "operator.started", w.identity(w.P["Record"](self.root, "2", self.name)).decode())
        self.write(self.file, ":70 gamescope-5\n")

    @staticmethod
    def write(path, data):
        path.write_text(data)
        path.chmod(0o600)

    def screen(self):
        with contextlib.redirect_stdout(io.StringIO()) as out:
            w.screen(self.root, self.name, 33)
        return out.getvalue()

    def test_pin_and_recheck(self):
        for _ in range(2):
            self.assertEqual(self.screen(), ":70 gamescope-5\n")
        w.P["permit"].assert_called_with(self.root, "2", self.name, 33)
        self.assertTrue((self.job / "operator.screen").read_bytes().endswith(b" :70 gamescope-5"))
        self.write(self.file, ":71 gamescope-6\n")
        with self.assertRaises(ValueError):
            self.screen()

    def test_stale_screen_and_replaced_record(self):
        os.utime(self.file, ns=(1, 1))
        with self.assertRaises(ValueError):
            self.screen()
        self.phase.rename(self.job / "old")
        self.write(self.phase, "replacement")
        with self.assertRaises(ValueError):
            w.bound(self.root, self.name)
        w.P["permit"].assert_not_called()

    def test_missing_or_shared_display(self):
        (self.root / ".game-run-active").touch()
        with self.assertRaises(ValueError):
            self.screen()
        for mate in (":70 gamescope-4", ":69 gamescope-5", ":1 gamescope-1"):
            self.write(self.mate, mate + " 77\n")
            with self.assertRaises(ValueError):
                self.screen()
        w.P["permit"].assert_not_called()

    def test_successful_wait_withholds_action_even_during_second_point_gate(self):
        pair = (b":69", b"gamescope-4", b"77")
        for initial in (True, False):
            deadlines = []

            def transitioning(_root, *, probe, first=initial, observed=deadlines):
                until, waited = probe
                observed.append(until)
                if first or len(observed) > 1:
                    if not waited:
                        waited.append(pair)
                    return pair
                return None

            with patch.object(w, "other", side_effect=transitioning):
                self.assertRaises(w.PeerSettledError, self.screen)
                self.assertEqual(deadlines, [deadlines[0]] * 2)
            self.assertEqual(self.phase.read_text(), "initial")

    def test_display_changed_during_permit(self):
        w.P["permit"].side_effect = lambda *_: self.write(self.mate, ":69 gamescope-4 77\n")
        with self.assertRaises(ValueError):
            self.screen()
        w.P["permit"].side_effect = lambda *_: self.write(self.file, ":72 gamescope-7\n")
        with self.assertRaises(ValueError):
            self.screen()


class Controls(unittest.TestCase):
    def test_synthetic_predecessors(self):
        ctl = b"""#!/bin/bash
# old control
U=fake.service; L=/dev/null
up(){ return 0; }
case $1 in
start) M=${2:-15}; (( M >= 1 && M <= 120 )) || { echo "minutes 1 to 120"; exit 2; };
  systemd-run --user -q --unit=${U%.service} -p RuntimeMaxSec=$((M*60+30)) bash \
copy2-run.sh $M && echo "started, limit $M min" || { echo "start failed, try once more"; exit 1; }; exit;;
stop) exit;;
status) echo status; free -m; exit;; esac
# old up
# old screen
# old actions
"""
        service = b"""#!/bin/bash
# old service
# old risk
# caps
risk(){ local t=$1 m=$2 s=$3 p=$4
 if [[ ! $t ]];then echo missing
  elif (( m < 700 ));then echo low
  elif (( s < 50 ));then echo swap
  else :; fi; }
# diagnostic
LIM=${1:-15}; rm -f ~/setup/gw-second.env;
while false; do
  t=1; read -r m s
  p=1
  w=$(risk "$t" "$m" "$s" "$p")
  # old comment
  (( $(date +%s) - t0 > LIM*60 )) || :
  :
done
"""
        with patch.object(guard, "CONTROL", guard.digest(ctl)), patch.object(guard, "SERVICE", guard.digest(service)):
            files = guard.render(ctl, service)
        for name in ("copy2.sh", "copy2-run.sh"):
            subprocess.run(["bash", "-n"], input=files[name], check=True)
        body = files["copy2.sh"].decode()
        self.assertIn('copy2-run.sh "$M" "$job" && exec 9>&-', body)
        self.assertIn("BindsTo=copy2-watch.service", body)
        self.assertIn("stop --no-block", body)
        self.assertNotIn("flush", guard.STOP)
        self.assertIn('watching "$@"; read', files["copy2-run.sh"].decode())
        self.assertIn(b"def watch(", files["second_watch.py"])
        self.assertIn(b"(( LIM && ", files["copy2-run.sh"])
        self.exercise_control(body)

    def exercise_control(self, body):
        with tempfile.TemporaryDirectory() as directory:
            # No bus or display: only shell functions are visible to the rendered commands.
            (Path(directory) / "Tali/AI/GreatWar/tester2").mkdir(parents=True)
            prelude = """set -eu
op=$1
systemctl(){
 case $2 in
  is-active) if [[ $op = start ]]; then echo inactive;return 3;fi;echo active;;
  stop) echo "$*";;
  show) [[ $4 = Description ]] && echo Copy2-P255a || echo 123;;
 esac
}
systemd-run(){ echo "$*"; }
flock(){ :; }
timeout(){ if [[ "$*" = *screen* ]];then echo ':66 gamescope-4';else echo "${@:5}";fi; }
sleep(){ :; }
"""

            def invoke(*args):
                return subprocess.run(
                    ["/bin/bash", "-c", prelude + body, "stub", *args, "P255a"],
                    check=False,
                    env={"PATH": "", "HOME": directory},
                    capture_output=True,
                    text=True,
                )

            start = invoke("start", "20")
            self.assertEqual(start.returncode, 0, start.stderr)
            self.assertIn("copy2-run.sh 20 P255a", start.stdout)
            self.assertEqual(start.stdout.count("copy2-run.sh"), 1)
            self.assertIn("idle P255a locked", start.stdout)

            self.assertIn("RuntimeMaxSec=1230", start.stdout)
            unlimited = invoke("start", "0")
            self.assertEqual(unlimited.returncode, 0, unlimited.stderr)
            self.assertIn("copy2-run.sh 0 P255a", unlimited.stdout)
            self.assertIn("no play limit", unlimited.stdout)
            self.assertNotIn("RuntimeMaxSec", unlimited.stdout)
            self.assertEqual(invoke("start", "121").returncode, 75)
            stop = invoke("stop")
            self.assertEqual(stop.returncode, 0, stop.stderr)
            self.assertEqual(
                stop.stdout.splitlines(),
                ["--user stop --no-block fake.service", "stop requested; check status for drain"],
            )
            self.assertEqual(invoke("click", "11", "44").stdout.splitlines(), ["mousemove 11 44", "click 1"])
            # If the peer arrived between motion and click, never send the click or flush STOP.
            normal = prelude
            prelude = prelude.replace("then echo ':66", "then [[ -z $armed ]] || return 76; echo ':66")
            held = invoke("click", "11", "44")
            self.assertEqual((held.returncode, held.stdout), (76, "mousemove 11 44\n"))
            prelude = normal

            for direction, code in (("zoom-in", 4), ("zoom-out", 5)):
                self.assertEqual(
                    invoke(direction, "640", "360").stdout.splitlines(), ["mousemove 640 360", f"click {code}"]
                )
                self.assertEqual(invoke(direction, "640", "360", "2").returncode, 75)
            self.assertEqual(invoke("move", "1280", "5").returncode, 75)
            self.assertEqual(invoke("key", "").returncode, 75)

            job = Path(directory) / "Tali/AI/GreatWar/tester2/P255a"
            job.mkdir()
            spent = job / "operator.started"
            spent.touch()
            for kind in ("file", "dangling symlink"):
                with self.subTest(kind=kind):
                    if kind == "dangling symlink":
                        spent.unlink()
                        spent.symlink_to("missing")
                    rejected = invoke("start", "20")
                    self.assertEqual(rejected.returncode, 75, rejected.stderr)
                    self.assertEqual(rejected.stdout, "")  # Neither a service submission nor a flush.

    def test_main_dispatch(self):
        root = MagicMock()
        with (
            patch.object(w.os, "umask"),
            patch.object(w, "watch") as watch,
            patch.object(w, "screen") as screen,
            patch.object(w, "status", return_value=(False, True)),
            patch.object(w, "inventory") as inventory,
        ):
            w.main(root, ["watch", "P255a"])
            watch.assert_called_once_with(root, "P255a")
            w.main(root, ["screen", "P255a", "44"])
            screen.assert_called_once_with(root, "P255a", 44)
            w.main(root, ["idle", "P255a"])
            w.main(root, ["inventory"])
            inventory.assert_called_once_with(root)
            for args in (["watch", "../P255a"], ["flush", "P255a", "n"], ["permit", "P255a", "0"]):
                with self.assertRaises(ValueError):
                    w.main(root, args)

    def test_close_failure_does_not_wait_in_drain(self):
        record = MagicMock()
        record.check.side_effect = ValueError
        with (
            patch.object(w, "receipt"),
            patch.dict(w.P, Record=Mock(return_value=record)),
            patch.object(w.subprocess, "run", side_effect=subprocess.CalledProcessError(1, "stub")) as run,
            patch.object(w, "drain") as drain,
            self.assertRaises(subprocess.CalledProcessError),
        ):
            w.watch(None, "P255a")
        run.assert_called_once_with([w.CONTROL, "stop", "P255a"], timeout=12, check=True)
        record.stop.assert_called_once()
        drain.assert_not_called()

    def test_transient_inventory_failure_not_a_progress_retry(self):
        record = MagicMock()
        with (
            patch.object(w, "status", side_effect=[subprocess.CalledProcessError(75, "stub"), (False, True)]) as status,
            patch.object(w.time, "sleep"),
        ):
            w.drain(record)
            self.assertEqual(status.call_count, 2)
            record.check.side_effect = ValueError
            with self.assertRaises(ValueError):
                w.drain(record)
            self.assertEqual(status.call_count, 2)
        with self.assertRaises(ValueError):
            w.terminate()

    def test_unique_members_only(self):
        res = Mock(returncode=0, stdout=b"55\n22\n", stderr=b"")
        with (
            patch.object(w.subprocess, "run", return_value=res) as run,
            patch.object(w, "paired", return_value=None),
            contextlib.redirect_stdout(io.StringIO()) as out,
        ):
            self.assertEqual(w.members("fake"), (22, 55))
            w.inventory(None)
            self.assertIn("programs left: 2\n", out.getvalue())
            self.assertIn(r"steam-link\.p[y]", run.call_args_list[1].args[0][-1])
            with patch.object(w, "paired", return_value=(55,)), self.assertRaises(ValueError):
                w.inventory(None)


load_tests = registered(SecondWatch, Attribution, Screen, Controls)
