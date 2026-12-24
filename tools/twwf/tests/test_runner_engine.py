"""Step 0 on disposable files only. No launcher, game, client data or native code."""

import hashlib
import json
import os
import runpy
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.twwf.tests import registered

RUNNER = Path(__file__).resolve().parents[2] / "runner"
EXT = runpy.run_path(str(RUNNER / "game-extension"))
DAILY = EXT["DAILY"]
SLOTS = EXT["SLOTS"]
STOCK = {k: hashlib.sha256(k.encode()).hexdigest() for k in EXT["STOCK"]}


def snapshot(game):
    return {f.name: (f.stat().st_ino, f.read_bytes()) for f in game.iterdir()}


class ExtensionTest(unittest.TestCase):
    def setUp(self):
        # Synthetic Windows names cannot inherit arbitrary TMPDIR characters.
        scratch = tempfile.TemporaryDirectory(dir="/tmp")
        self.addCleanup(scratch.cleanup)
        self.home = Path(scratch.name).resolve()
        self.host = self.home / "Tali/AI/GreatWar"
        self.run = self.host / "play-evidence/P104"
        self.game = self.home / "fake/TheGreatWar"
        self.bundle = self.host / ".step0"
        self.game.mkdir(parents=True)
        self.host.mkdir(parents=True)
        for folder in (self.run.parent, self.run, self.bundle, self.bundle / SLOTS[0]):
            folder.mkdir(mode=0o700)
        pin = self.host / ".game-log-source"
        pin.write_text("fake/TheGreatWar/log\n")
        pin.chmod(0o400)
        for k in (*STOCK, "unrelated"):
            (self.game / k).write_text(k)
        self.before = snapshot(self.game)
        self.pin = self.bundle / "pin"
        rows = ["P104 " + DAILY]
        for f in EXT["LIBS"]:
            body = b"MZsynthetic " + f.encode()
            (self.bundle / f).write_bytes(body)
            rows.append(hashlib.sha256(body).hexdigest() + "  " + f)
        self.pin.write_text("\n".join([*rows, ""]))
        self.pin.chmod(0o400)
        self.scope = EXT["Trial"].install.__globals__
        self.enterContext(patch.dict(self.scope, STOCK=STOCK))
        self.trial = self.fresh()

    def fresh(self):
        return EXT["Trial"](self.home, self.run)

    def restored(self):
        self.assertEqual(self.before, snapshot(self.game))
        self.assertFalse(self.trial.journal.exists())
        proof = self.trial.stage / "before"
        self.assertEqual((self.trial.stage / "restored").read_text(), hashlib.sha256(proof.read_bytes()).hexdigest())
        self.assertEqual(json.loads(proof.read_bytes())["hashes"], STOCK)

    def test_no_overwrites_and_no_links(self):
        for name in (*SLOTS, "VERSION.DLL. ", "TgWv2_MoDuLeS", "clientg64.EXE"):
            path = self.game / name
            path.write_bytes(b"leave intact")
            with self.assertRaises(ValueError):
                self.trial.install(DAILY)
            self.assertEqual(path.read_bytes(), b"leave intact")
            path.unlink()
            path.symlink_to("dangling")
            with self.assertRaises(ValueError):
                self.trial.install(DAILY)
            path.unlink()
        self.assertEqual(self.before, snapshot(self.game))

    def test_run_archive_and_loader_bound(self):
        with self.assertRaises(ValueError):
            EXT["Trial"](self.home, self.run.with_name("P105"))
        with self.assertRaises(ValueError):
            self.trial.install("0" * 64)
        self.pin.chmod(0o600)
        with self.assertRaises(ValueError):
            self.trial.install(DAILY)
        self.pin.write_text(self.pin.read_text().replace("P104", "P104b"))
        self.pin.chmod(0o400)
        with self.assertRaises(ValueError):
            self.trial.install(DAILY)
        self.assertFalse((self.run / "loader").exists())

    def test_change_or_extra_payload(self):
        extra = self.bundle / "not allowed"
        extra.touch()
        with self.assertRaises(ValueError):
            self.trial.install(DAILY)
        extra.unlink()
        entry = self.bundle / SLOTS[-1]
        entry.write_bytes(b"MZchanged")
        with self.assertRaises(ValueError):
            self.trial.install(DAILY)
        entry.unlink()
        entry.symlink_to(self.pin)
        with self.assertRaises(ValueError):
            self.trial.install(DAILY)
        self.assertFalse(self.trial.journal.exists())

    def test_game_update_before_start(self):
        (self.game / "ClientG64.exe").write_bytes(b"other build")
        with self.assertRaises(ValueError):
            self.trial.install(DAILY)
        self.assertFalse(self.trial.stage.exists())

    def test_verified_placement_then_evidence_lost(self):
        self.trial.install(DAILY)
        for f in EXT["LIBS"]:
            self.assertEqual((self.game / f).read_bytes(), (self.bundle / f).read_bytes())
        drive = "Z:" + str(self.run / "loader").replace("/", "\\")
        self.assertEqual(
            (self.game / SLOTS[1]).read_bytes(), f"enable=1\nstep=0\nrun_id=P104\nlog_dir={drive}\n".encode()
        )
        with self.assertRaises(ValueError):
            self.fresh().install(DAILY)
        self.run.rename(self.host / "gone")
        self.fresh().remove()
        self.restored()

    def test_partial_moves_in_both_directions(self):
        # Simulate termination after each durable rename, including disarming a loaded library.
        real = self.scope["move"]
        order = []

        def stop(src, dest):
            real(src, dest)
            order.append(src.name)
            if len(order) >= after:
                raise InterruptedError

        for after in range(1, len(SLOTS) + 1):
            order.clear()
            with patch.dict(self.scope, move=stop), self.assertRaises(InterruptedError):
                self.trial.install(DAILY)
            self.assertEqual(order, list(SLOTS[:after]))
            self.fresh().remove()
            self.restored()
            self.trial.stage.rename(self.host / f"attempt{after}")
            (self.run / "loader").rmdir()
        self.fresh().install(DAILY)
        after = 1
        order.clear()
        for _ in SLOTS:
            with patch.dict(self.scope, move=stop), self.assertRaises(InterruptedError):
                self.fresh().remove()
        self.assertEqual(order, list(reversed(SLOTS)))
        self.fresh().remove()
        self.restored()

    def test_altered_after_staging(self):
        self.trial.install(DAILY)
        (self.game / SLOTS[-1]).write_bytes(b"unexpected change")
        with self.assertRaises(ValueError):
            self.fresh().remove()
        self.assertEqual(snapshot(self.game), self.before)
        self.assertTrue(self.trial.journal.exists())

    def test_journal_integrity_and_alias_race(self):
        trial = self.trial
        trial.install(DAILY)
        proof = trial.journal.read_bytes()
        trial.journal.write_bytes(b"0" * 64)
        with self.assertRaises(ValueError):
            self.fresh().remove()
        self.assertTrue((self.game / SLOTS[-1]).exists())
        trial.journal.write_bytes(proof)
        alias = self.game / "VERSION.DLL"
        alias.touch()
        with self.assertRaises(ValueError):
            self.fresh().remove()
        self.assertTrue(alias.exists())
        self.assertFalse((self.game / SLOTS[-1]).exists())
        self.assertTrue(trial.journal.exists())

    def test_ownership_before_withdrawal(self):
        self.trial.install(DAILY)
        item = self.game / SLOTS[-1]
        item.rename(self.host / "original")
        item.write_bytes(b"not ours")
        with self.assertRaises(ValueError):
            self.fresh().remove()
        self.assertEqual(item.read_bytes(), b"not ours")
        self.assertTrue(self.trial.journal.exists())

    def test_path_limits_before_evidence(self):
        with patch.dict(self.scope, MAX_PATH=10), self.assertRaises(ValueError):
            self.trial.install(DAILY)
        self.assertFalse(self.trial.stage.exists())
        self.trial.stage.mkdir()
        with self.assertRaises(FileExistsError):
            self.trial.install(DAILY)
        self.assertFalse((self.run / "loader").exists())

    def session(self, end="", *, minutes="15", folder="P104", observer=True):
        # Exercise the real lock chain, parent argv, setup and EXIT trap, replacing all external
        # probes with synthetic ones. Cut the script *before* dispatch; no launcher can be invoked.
        for name in ("guard_files.py", "game-logs", "real-game-run"):
            shutil.copy(RUNNER / name, self.host / name)

        def program(p, body):
            p.write_text(body)
            p.chmod(0o500)

        ext = (RUNNER / "game-extension").read_text()
        if not observer:
            ext = ext.replace("trial.watch()", "sys.exit(75)")
        archive = self.home / "V2-integrated-8591ad762981.zip"
        archive.write_bytes(b"fake")
        pin = hashlib.sha256(b"fake").hexdigest()
        (self.host / ".game-zip-sha256").write_text(pin + "\n")
        self.pin.chmod(0o600)
        self.pin.write_text(self.pin.read_text().replace(DAILY, pin))
        self.pin.chmod(0o400)
        for name, old in EXT["STOCK"].items():
            ext = ext.replace(old, STOCK[name])
        program(self.host / "game-extension", ext.replace(DAILY, pin))
        (self.home / "setup").mkdir()
        program(self.home / "setup/twwf-userdata-guard.sh", '#!/bin/bash\n: >"$TWWF_GUARD_S.ok"\n')
        program(self.host / "real-game-mod", '#!/bin/bash\necho "fake $1"\n')
        program(self.host / "game-ready", "#!/bin/bash\nprintf 'Tctl 1.000 55000\\nclear\\n'\n")
        text, dispatch, unused = (RUNNER / "game-session").read_text().partition("start=$SECONDS; end=")
        self.assertTrue(dispatch and unused and "/usr/games/steam" not in text)
        text = text.replace('pgrep --ns "$ns" --nslist net -u "$UID" -f "$1"', "return 1").replace("pkill ", "false ")
        self.assertNotIn("pgrep", text)
        program(self.host / "game-session", text + end + "\nexit 75\n")
        env = {"HOME": str(self.home), "PATH": "/usr/bin:/bin"}
        refused = subprocess.run(
            [self.host / "game-extension", "install", self.run, pin], env=env, capture_output=True, check=False
        )
        self.assertNotEqual(refused.returncode, 0)
        dest = self.run.with_name(folder)
        dest.mkdir(mode=0o700, exist_ok=True)
        (dest / "phase.log").touch(mode=0o600)
        log = dest / "runner.log"
        with log.open("xb") as output:
            os.fchmod(output.fileno(), 0o600)
            proc = subprocess.run(
                [self.host / "real-game-run", "--mod", archive, "--load-check", minutes],
                env=env,
                stdout=output,
                stderr=subprocess.STDOUT,
                timeout=60,
                check=False,
            )
        return proc.returncode, log.read_text()

    def test_wrong_run(self):
        self.assertEqual(self.session(folder="P105"), (2, ""))
        self.assertFalse(self.trial.stage.exists())

    def test_wrong_time_budget(self):
        self.assertEqual(self.session(minutes="30"), (2, ""))
        self.assertFalse(self.trial.stage.exists())

    def assert_blocked(self, end, message):
        status, report = self.session(end)
        self.assertEqual(status, 75, report)
        self.assertIn(message, report)
        for state in (".game-run-active", ".game-session-snapshot.ok"):
            self.assertTrue((self.host / state).is_file())
        return report

    def test_uncertain_drain_still_disarms(self):
        report = self.assert_blocked("launched=1; drain() { return 1; }", "BLOCKED: game closure unconfirmed")
        self.assertNotIn("fake remove", report)
        self.assertNotIn("extension: refused or incomplete", report)
        self.assertNotIn("restoration confirmed", report)
        self.restored()

    def test_failed_withdrawal_keeps_guards(self):
        report = self.assert_blocked('echo invalid >"$extension"', "BLOCKED: incomplete guarded cleanup")
        self.assertIn("fake remove", report)
        self.assertIn("guard: restoration confirmed", report)
        self.assertTrue(self.trial.journal.is_file())

    def test_missing_observer_refuses_launch(self):
        status, report = self.session("echo unexpected-launch", observer=False)
        self.assertEqual(status, 75, report)
        self.assertNotIn("unexpected-launch", report)
        self.assertIn("stock bytes and empty destinations verified", report)
        self.restored()

    def test_observation_only_our_files(self):
        status, report = self.session(
            'cd "$HOME/fake/TheGreatWar"; cat version.dll unrelated tgwv2_run.marker version.dll >/dev/null'
        )
        self.assertEqual(status, 75, report)
        self.assertIn("open observations host=0 module=0 entry=1 marker=1", report)
        self.restored()

    def test_observation_loss_does_not_block_cleanup(self):
        status, report = self.session('kill -KILL "$SLOTS_PID"; wait "$SLOTS_PID" || :')
        self.assertEqual(status, 75, report)
        self.assertIn("FAILED: incomplete extension open evidence", report)
        self.assertIn("guard: restoration confirmed", report)
        self.restored()

    def test_observation_overflow_or_moved(self):
        read, write = os.pipe2(os.O_NONBLOCK)
        with (
            os.fdopen(read, "rb") as events,
            os.fdopen(write, "wb", buffering=0) as sender,
            tempfile.TemporaryFile() as control,
        ):
            control.write(b"end\n")

            def observe(wd, mask):
                control.seek(0)
                sender.write(EXT["EVENT"].pack(wd, mask, 0, 0))
                return EXT["observe"](events.fileno(), {1: "host"}, control)

            self.assertEqual(observe(1, EXT["IN_OPEN"]), {"host"})
            for wd, mask in ((-1, 0x4000), (1, EXT["IN_MOVE_SELF"]), (2, EXT["IN_OPEN"])):
                with self.assertRaises(ValueError):
                    observe(wd, mask)

    def test_parent_guard_and_session_cleanup(self):
        status, report = self.session()
        self.assertEqual(status, 75, report)
        self.assertIn("four files installed and read back", report)
        self.assertIn("stock bytes and empty destinations verified", report)
        self.assertIn("open observations host=0 module=0 entry=0 marker=0", report)
        self.assertIn("guard: restoration confirmed", report)
        self.restored()


load_tests = registered(ExtensionTest)
