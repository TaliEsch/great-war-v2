"""Exercise the generated session under three real locks in disposable homes only."""

import unittest
from unittest.mock import patch

from tools.runner import named_slot
from tools.runner.guard_files import digest
from tools.twwf.tests import test_game_session

CAPTURE = "--carryover-capture"
LOAD = "--carryover-load"
SLOT = "P64-LINE"


class NamedSlot(unittest.TestCase):
    def test_unknown_source(self):
        for render in (named_slot.session, named_slot.extension, named_slot.fixture):
            with self.assertRaises(ValueError):
                render(b"changed")

    def setUp(self):
        s = self.session = test_game_session.Session()
        self.addCleanup(s.doCleanups)
        s.setUp()
        with patch.object(named_slot, "SESSION", digest(b"inert")):
            s.prepare(named_slot.session(b"inert").decode())
        root = s.root
        root.chmod(0o700)
        self.pin = root / ".game-zip-sha256"
        self.pin.chmod(0o400)
        self.before = root / ".game-session-snapshot"
        self.before.mkdir(mode=0o700)
        self.store = s.run_dir.parent / "fixtures"
        self.store.mkdir(mode=0o700)
        steam = s.home / "sandbox"
        user = steam / "users/local"
        manifest = steam / "apps/build"
        manifest.parent.mkdir(parents=True)
        manifest.write_text('"buildid" "17044257"\n')
        self.saves = user / "remote/save_game"
        self.saves.mkdir(parents=True)
        base = (
            f"U=${{TWWF_GUARD_U:-{user}}}\nS=${{TWWF_GUARD_S:-{self.before}}}\nACF=${{TWWF_ACF:-{manifest}}}\n"
        ).encode()
        with patch.object(named_slot, "FIXTURE", digest(base)):
            code = named_slot.fixture(base)
        (root / "game-fixture").write_bytes(code)
        self.guard = s.home / "setup/twwf-userdata-guard.sh"
        self.guard.write_text(self.guard.read_text().replace("DF-1916-05-19-32", SLOT))

    def extension(self):
        root = self.session.root
        ready = root / "game-ready"
        ready.write_text(ready.read_text().replace("n == 4", "n == 5").replace("n <= 3", "n <= 4"))
        pgrep = root / "pgrep"
        pgrep.write_text(pgrep.read_text().replace("== 3", "== 4").replace("-ge 4", "-ge 5"))
        self.session.fake(
            "game-extension",
            """echo "step-$1" >>events
case $1 in
 install) touch .step4-active;;
 watch) echo armed; read -r stop; [[ $stop == end ]] || exit 1
        echo 'host=1 module=1 bridge=1 spec=1 maps=1 bridge_spec=1 carryover_spec=1 entry=1 marker=1';;
 remove) rm .step4-active;;
 *) exit 2;;
esac""",
        )

    def run_slot(self, mode, rc=0, **settings):
        result, events = self.session.invoke([mode, SLOT, "45"], **settings)
        self.assertEqual(result.returncode, rc, result.stdout + result.stderr + str(events))
        self.assertIn("restore", events)
        self.session.events.write_text("")
        (self.session.root / "seen").unlink(missing_ok=True)
        return events

    def retain(self, capture):
        path = self.saves / "dig.sav"
        path.write_bytes(b"field")
        events = self.run_slot(capture)
        self.assertIn("register", events)
        self.assertEqual((self.store / SLOT / path.name).read_bytes(), path.read_bytes())
        kept = self.session.root / "kept-saves.txt"
        kept.write_text(SLOT + "\n")
        kept.chmod(0o600)
        self.snapshot = self.before / "remote/save_game" / path.name
        self.snapshot.parent.mkdir(parents=True)
        self.snapshot.write_bytes(path.read_bytes())
        return path

    def test_capture_and_cold_load(self):
        self.extension()
        path = self.retain(CAPTURE)
        events = self.run_slot(LOAD)
        self.assertEqual(
            events,
            [
                "snapshot",
                "install",
                "step-install",
                "step-watch",
                "launch",
                "step-remove",
                "remove",
                "restore",
                "check",
            ],
        )
        self.assertEqual(path.read_bytes(), b"field")
        path.unlink()
        self.assertNotIn("step-install", self.run_slot(LOAD, 3))
        self.assertFalse(path.exists())

    def test_non_extension_slot(self):
        path = self.retain("--capture-fixture")
        self.assertIn("launch", self.run_slot("--save-fixture"))
        self.snapshot.write_bytes(b"changed")
        self.assertNotIn("launch", self.run_slot("--save-fixture", 3))
        self.assertEqual(path.read_bytes(), b"field")

    def test_one_manual_only(self):
        (self.saves / "slot_AUTO.sav").write_bytes(b"only")
        self.assertNotIn("register", self.run_slot("--capture-fixture", 6))
        for name in ("one", "two"):
            (self.saves / f"{name}.sav").write_bytes(b"two")
        self.assertNotIn("register", self.run_slot("--capture-fixture", 6))
        self.assertEqual(list(self.store.iterdir()), [])

    def test_stale_pin(self):
        self.guard.write_text(
            self.guard.read_text() + """\nif [[ $1 == snapshot ]]; then chmod 600 .game-zip-sha256; fi\n"""
        )
        self.assertNotIn("launch", self.run_slot(CAPTURE, 3))

    def test_binding(self):
        for args in (
            [CAPTURE, SLOT],
            [LOAD, SLOT, "46"],
            [LOAD, "P65-LINE", "15"],
            [CAPTURE, "P64-../", "43"],
            ["--carryover-test", "30"],
            ["--bridge-check", "20"],
        ):
            result, events = self.session.invoke(args)
            self.assertEqual(result.returncode, 2, result.stdout)
            self.assertFalse(events)
