"""Exercise the private session using real flock and only inert child commands."""

import hashlib
import subprocess
import tempfile
import unittest
from pathlib import Path

from tools.twwf.tests import registered

SOURCE = Path(__file__).resolve().parents[2] / "runner"
ENTRY = "real-game-run"


class Session(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.home = Path(scratch.name)
        self.root = self.home / "Tali/AI/GreatWar"
        self.root.mkdir(parents=True)
        (self.home / "setup").mkdir()
        self.zip = self.root / "V2-TEST-attacker-1-deadbeef1234.zip"
        self.zip.write_bytes(b"fake")
        (self.root / ".game-zip-sha256").write_text(hashlib.sha256(b"fake").hexdigest() + "\n")
        self.events = self.root / "events"
        self.fake(
            "game-ready",
            """echo ready >>events
[[ $(grep -c ready events) != "${STOP_AT:-0}" ]]""",
        )
        self.fake("steam", "echo launch >>events")
        self.fake("game-markers", ":")
        self.fake("real-game-mod", 'echo "$1" >>events; [[ $1 != "${FAIL:-}" ]]')
        self.fake("game-fixture", 'echo "$1" >>events; [[ $1 != "${FAIL:-}" ]]')
        self.fake(
            self.home / "setup/twwf-userdata-guard.sh",
            """echo "$1" >>events
if [[ $1 == snapshot ]]; then touch userdata-run-snapshot.ok; fi
[[ $1 != "${FAIL:-}" ]]""",
        )
        self.fake(
            "pgrep",
            """if [[ $(grep -c ready events) == 3 && ! -f seen ]]; then touch seen; exit 0; fi
exit 1""",
        )
        self.fake("pkill", "echo stop >>events")
        for name in [ENTRY, "game-session"]:
            script = (SOURCE / name).read_text().replace("PATH=/usr/bin:/bin", 'PATH="$PWD:/usr/bin:/bin"')
            script = (
                script.replace("/usr/games/steam ", '"$D/steam" ')
                .replace(" < 65 ", " < 1 ")
                .replace(" >= 65 ", " >= 1 ")
            )
            if "/usr/games/" in script or "/home/" in script or "/usr/bin/pkill" in script:
                self.fail("unexpected live command")
            self.fake(name, script)

    def fake(self, name, body):
        path = self.root / name
        path.write_text("#!/bin/bash\n" + body + "\n")
        path.chmod(0o700)

    def play(self, **settings):
        result = subprocess.run(
            [self.root / ENTRY, "--mod", self.zip, "--capture-fixture", "DF-1916-05-19-32", "2"],
            cwd=self.root,
            env={"HOME": str(self.home), **settings},
            timeout=12,
            capture_output=True,
            text=True,
            check=False,
        )
        events = self.events.read_text().splitlines()
        return result, [event for event in events if event != "ready"]

    def test_order(self):
        result, events = self.play()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["snapshot", "install", "launch", "capture", "remove", "restore", "check"])
        self.assertIn("restoration confirmed", result.stdout)

    def test_failed_admission(self):
        result, events = self.play(STOP_AT="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(events, [])

    def test_abort_at_restart(self):
        result, events = self.play(STOP_AT="4")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("capture", events)
        self.assertEqual(events[-3:], ["remove", "restore", "check"])

    def test_failed_cleanup(self):
        result, events = self.play(FAIL="restore", STOP_AT="2")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("launch", events)
        self.assertNotIn("restoration confirmed", result.stdout)
        self.assertTrue((self.root / ".game-run-active").exists())


load_tests = registered(Session)
