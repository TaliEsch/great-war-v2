"""Exercise the generated session under three real locks in disposable homes only."""

import os
import runpy
import unittest
from unittest.mock import patch

from tools.runner import named_slot
from tools.runner.guard_files import digest
from tools.twwf.tests import registered, test_game_session

CAPTURE = "--carryover-capture"
LOAD = "--carryover-load"
SLOT = "P64-LINE"
MARCH = "P218-MARCH"
KIT = "V2-TEST-campaign-march-deadbeef1234.zip"


# Minimal pre-migration layout. No engine, loader, installer or native code.
TEMPLATE = b"""import os, re, stat
from pathlib import Path as RealPath
def Path(value):
    return RealPath(__file__).parent / "proc" if value == "/proc" else RealPath(value)
from unittest.mock import Mock
from tools.runner.guard_files import require
SEALED = 0o400
STEP_CONFIG = {
    0: (".step0", ()),
    4: (".step4", ("observer",)),
}
def choose(name):
    if re.fullmatch("P104",name): return 0
PRIVATE = 0o600
# Use the unmodified Day 6
MAX_PATH = 250
def check(step, archive, bundle):
    require(archive == DAILY)
    private(bundle)
def watch(self):
    return observe(fd, slots, sys.stdin.buffer)
def observe(fd, slots, control):
    # Allow up to a 30-minute run
    while True: return deadline
def caller(home,run): pass
def main():
    if step == 4: pass
    trial = Trial(home, run)
    trial.watch()
regular = Mock()
load_bundle = Mock()
"""


class NamedSlot(unittest.TestCase):
    def test_extension_render(self):
        s = self.session
        with patch.object(named_slot, "EXTENSION", digest(TEMPLATE)):
            code = named_slot.extension(TEMPLATE)
        target = s.root / "game-extension"
        target.write_bytes(code)
        spec = runpy.run_path(str(target))
        self.assertEqual(spec["choose"]("P64b"), 4)
        check = spec["caller"]
        regular, watch = spec["regular"], spec["load_bundle"]
        seal = self.pin.read_text().strip()
        regular.side_effect = lambda path, _size: b"" if path.name == ".game-run-active" else self.pin.read_bytes()
        proc = s.root / "proc" / str(os.getppid())
        proc.mkdir(parents=True)
        (proc / "exe").symlink_to("/usr/bin/bash")

        def args(flag=CAPTURE, slot=SLOT, minutes="45"):
            values = ["bash", s.root / "game-session", "--mod", s.zip, flag, slot, minutes, ""]
            (proc / "cmdline").write_bytes(b"\0".join(map(os.fsencode, values)))

        log = proc / "fd/1"
        log.parent.mkdir()
        log.symlink_to(s.run_dir / "runner.log")
        args()
        check(s.home, s.run_dir, "install", seal)
        watch.assert_not_called()
        args(LOAD)
        self.assertEqual(check(s.home, s.run_dir, "watch", seal), 50)
        watch.assert_called_once_with(s.root / ".step4", s.run_dir, seal, 4, ("observer",))
        for flag, slot in (("--capture-fixture", SLOT), (LOAD, "P640-BAD")):
            args(flag, slot)
            with self.assertRaises(ValueError):
                check(s.home, s.run_dir, "install", seal)
        visit = s.run_dir.with_name("P218a")
        args(CAPTURE, MARCH, "60")
        with self.assertRaises(ValueError):
            check(s.home, visit, "remove", seal)
        s.zip = s.zip.with_name(KIT)
        log.unlink()
        log.symlink_to(visit / "runner.log")
        for flag, minutes in ((LOAD, "60"), (CAPTURE, "59"), (CAPTURE, "61")):
            args(flag, MARCH, minutes)
            with self.assertRaises(ValueError):
                check(s.home, visit, "watch", seal)
        args(CAPTURE, MARCH, "60")
        self.assertEqual(check(s.home, visit, "watch", seal), 65)
        with self.assertRaises(ValueError):
            check(s.home, visit.with_name("P218b"), "remove", seal)
        self.pin.chmod(0o600)
        with self.assertRaises(ValueError):
            check(s.home, visit, "install", seal)
        self.pin.unlink()
        log.unlink()
        check(s.home, visit, "remove", seal)

    def test_repeated_anchor(self):
        ambiguous = TEMPLATE + b"    if step == 4: pass\n"
        with patch.object(named_slot, "EXTENSION", digest(ambiguous)), self.assertRaises(ValueError):
            named_slot.extension(ambiguous)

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
        result, events = self.session.invoke([mode, SLOT] + (["45"] if mode in (CAPTURE, LOAD) else []), **settings)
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

    def test_long_capture(self):
        s = self.session
        self.extension()
        self.guard.write_text(self.guard.read_text().replace(SLOT, MARCH))
        logs = s.root / "game-logs"
        logs.write_text(logs.read_text().replace("P64b", "P218a"))
        (self.saves / "dig.sav").write_bytes(b"field")
        for visit, file, flag, name, duration in (
            ("P218b", KIT, CAPTURE, MARCH, "60"),
            ("P218a", s.zip.name, CAPTURE, MARCH, "60"),
            ("P218a", KIT, LOAD, MARCH, "60"),
            ("P218a", KIT, CAPTURE, "P218-OTHER", "60"),
            ("P218a", KIT, CAPTURE, MARCH, "59"),
            ("P218a", KIT, CAPTURE, MARCH, "61"),
        ):
            s.run_dir = s.run_dir.rename(s.run_dir.with_name(visit))
            s.log = s.run_dir / "runner.log"
            s.zip = s.zip.rename(s.zip.with_name(file))
            result, events = s.invoke([flag, name, duration])
            self.assertEqual(result.returncode, 2, result.stdout)
            self.assertFalse(events)
        result, events = s.invoke([CAPTURE, MARCH, "60"])
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("session limit: 60 min", result.stdout)
        self.assertIn("register", events)
        self.assertIn("restore", events)

    def test_binding(self):
        for args in (
            [CAPTURE, SLOT],
            ["--capture-fixture", "../bad"],
            ["--save-fixture", "-bad"],
            [CAPTURE, "P" + "6" * 15 + "-" + "A" * 32, "45"],
            [LOAD, SLOT, "46"],
            [LOAD, "P65-LINE", "15"],
            [CAPTURE, "P64-../", "43"],
            ["--carryover-test", "30"],
            ["--bridge-check", "20"],
        ):
            result, events = self.session.invoke(args)
            self.assertEqual(result.returncode, 2, result.stdout)
            self.assertFalse(events)


load_tests = registered(NamedSlot)
