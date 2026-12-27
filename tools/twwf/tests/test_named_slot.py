"""Exercise the generated session under three real locks in disposable homes only."""

import os
import runpy
import unittest
import zipfile
from unittest.mock import patch

from tools.runner import named_slot
from tools.runner.guard_files import digest
from tools.twwf.tests import registered, test_game_session

CAPTURE = "--carryover-capture"
LOAD = "--carryover-load"
SLOT = "P64-LINE"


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
def clock():
    # Allow up to a 30-minute run
    while True: return deadline
def caller(home,run): pass
def main():
    if step == 4: pass
    trial = Trial(home, run)
regular = Mock()
load_bundle = Mock()
"""


class NamedSlot(unittest.TestCase):
    def test_extension_render(self):
        s = self.session
        with patch.object(named_slot, "EXTENSION", digest(TEMPLATE)):
            code = named_slot.extension(TEMPLATE)
        # The outer wait is 125 minutes: the 120 minute run limit plus setup and drain.
        self.assertIn(b"deadline = time.monotonic() + 125 * 60", code)
        self.assertEqual(code.count(b"125 * 60"), 1)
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
        args(LOAD, "From-another-trial")
        check(s.home, s.run_dir, "watch", seal)
        watch.assert_called_once_with(s.root / ".step4", s.run_dir, seal, 4, ("observer",))
        for minutes in (*map(str, range(1, 10)), *map(str, range(95, 121))):
            args(minutes=minutes)
            check(s.home, s.run_dir, "install", seal)
        for flag, slot, minutes in (
            ("--capture-fixture", SLOT, "45"),
            (CAPTURE, "P640-BAD", "45"),
            (LOAD, "P640-..", "45"),
            (CAPTURE, SLOT, "0"),
            (CAPTURE, SLOT, "121"),
            (CAPTURE, SLOT, "125"),
            (CAPTURE, SLOT, "00"),
            (CAPTURE, SLOT, "012"),
            (CAPTURE, SLOT, "1200"),
            (CAPTURE, SLOT, "-1"),
        ):
            args(flag, slot, minutes)
            with self.assertRaises(ValueError):
                check(s.home, s.run_dir, "install", seal)
        args()
        self.pin.chmod(0o600)
        with self.assertRaises(ValueError):
            check(s.home, s.run_dir, "install", seal)
        self.pin.unlink()
        log.unlink()
        check(s.home, s.run_dir, "remove", seal)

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
        ready.write_text(
            ready.read_text()
            .replace("n == 4", "n == 5")
            .replace("n <= 3", "n <= 4")
            .replace("(( n == 3 ))", "(( n == 4 ))")
        )
        pgrep = root / "pgrep"
        pgrep.write_text(pgrep.read_text().replace("-ge 4", "-ge 5").replace("-ge 3", "-ge 4"))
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

    def run_slot(self, mode, rc=0, slot=SLOT, **settings):
        result, events = self.session.invoke([mode, slot] + (["45"] if mode in (CAPTURE, LOAD) else []), **settings)
        self.assertEqual(result.returncode, rc, result.stdout + result.stderr + str(events))
        self.assertEqual(events[-2:], ["restore", "check"])
        if "install" in events:
            self.assertIn("remove", events)
        if "step-install" in events:
            self.assertIn("step-remove", events)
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

    def march(self, revision, campaign=b"unchanged"):
        folder = self.session.root / "twwf-extended/work" / f"march-{revision * 8}"
        folder.mkdir(parents=True, mode=0o700)
        path = folder / f"V2-TEST-campaign-march-{revision * 12}.zip"
        prefix = "V2_TEST/Data/luaversions/current/lua/"
        with zipfile.ZipFile(path, "w") as z:
            files = {
                "REVISION.txt": (revision * 40 + "\n").encode(),
                prefix + "V2/Push.lua": revision.encode(),
                prefix + "MapScripts/V2_FirstField.lua": b"field",
                prefix + "MapScripts/V2_MarchOrders.lua": b"orders",
                prefix + "campaign.lua": campaign,
            }
            for i in range(49):
                files[str(i)] = b"fixed"
            for name, content in files.items():
                member = zipfile.ZipInfo(name)
                member.external_attr = 0o100600 << 16
                z.writestr(member, content)
        self.session.zip = path
        seal = digest(path.read_bytes())
        self.pin.chmod(0o600)
        self.pin.write_text(seal + "\n")
        self.pin.chmod(0o400)
        return path, seal

    def engine(self, start=0):
        body = "".join(f"{digest(bytes([i]))}  engine{i}\n" for i in range(start, start + 8))
        engine = self.session.root / ".step4/pin"
        engine.parent.mkdir(mode=0o700, exist_ok=True)
        engine.unlink(missing_ok=True)
        engine.write_text(f"P64b {self.pin.read_text()}{body}")
        engine.chmod(0o400)
        return digest(body.encode())

    def changed_kit(self, campaign=b"unchanged"):
        self.extension()
        prior, old = self.march("a")
        self.first = self.engine()
        self.retain(CAPTURE)
        prior.unlink()
        _, new = self.march("b", campaign)
        self.second = self.engine(1)
        return old, new

    def test_tactical_only(self):
        old, new = self.changed_kit()
        metadata = self.store / SLOT / "meta.txt"
        record = metadata.read_bytes()
        for _ in range(2):
            self.assertIn("launch", self.run_slot(LOAD))
            log = self.session.log.read_text()
            self.assertIn(f"old={old} new={new} old_engine={self.first} new_engine={self.second}", log)
            self.assertEqual(metadata.read_bytes(), record)

    def test_changed_campaign(self):
        old, new = self.changed_kit(b"edited")
        metadata = self.store / SLOT / "meta.txt"
        metadata.write_bytes(metadata.read_bytes().split(b"engine_sha256=")[0])
        self.assertIn("launch", self.run_slot(LOAD))
        line = f"old={old} new={new} old_engine=unavailable new_engine={self.second}"
        self.assertIn(line, self.session.log.read_text())

    def test_other_trial(self):
        self.changed_kit()
        result = "P1-OTHER"
        old = self.store / SLOT
        meta = old / "meta.txt"
        meta.write_text(meta.read_text().replace(SLOT, result))
        old.rename(self.store / result)
        (self.session.root / "kept-saves.txt").write_text(result + "\n")
        self.guard.write_text(self.guard.read_text().replace(SLOT, result))
        self.assertIn("launch", self.run_slot(LOAD, slot=result))
        self.assertIn(f"load: slot={result} ", self.session.log.read_text())

    def test_load_only(self):
        self.changed_kit()
        self.assertNotIn("launch", self.run_slot("--save-fixture", 3))
        for path in (self.snapshot, self.saves / "dig.sav", self.store / SLOT / "dig.sav"):
            path.write_bytes(b"wrong")
            self.assertNotIn("step-install", self.run_slot(LOAD, 3))
            self.assertNotIn("load: slot=", self.session.log.read_text())
            self.assertEqual(path.read_bytes(), b"wrong")
            path.write_bytes(b"field")
        self.assertIn("launch", self.run_slot(LOAD))

    def test_bad_ticket(self):
        old, new = self.changed_kit()
        ticket = self.session.root / ".step4/pin"
        ticket.chmod(0o600)
        self.assertNotIn("step-install", self.run_slot(LOAD, 3))
        self.assertIn("stop reason=engine-pin need=private-pin got=unavailable", self.session.log.read_text())
        ticket.chmod(0o400)
        other = ticket.rename(ticket.with_suffix(".other"))
        ticket.symlink_to(other)
        self.assertNotIn("step-install", self.run_slot(LOAD, 3))
        ticket.unlink()
        for data in (
            other.read_text().replace(new, old),
            other.read_text().replace("P64b", "P64a"),
            "bad",
            other.read_text().replace("engine1", "x" * 4100),
        ):
            ticket.write_text(data)
            ticket.chmod(0o400)
            self.assertNotIn("step-install", self.run_slot(LOAD, 3))
            ticket.unlink()

    def test_changed_after_install(self):
        self.changed_kit()
        script = self.session.root / "game-extension"
        script.write_text(script.read_text().replace("echo armed", "rm .step4/pin; echo armed"))
        events = self.run_slot(LOAD, 3)
        self.assertNotIn("launch", events)
        self.assertIn("stop reason=engine-pin need=unchanged got=changed-or-unavailable", self.session.log.read_text())
        self.assertIn("step-remove", events)

    def test_crash_does_not_seal_checkpoint(self):
        self.extension()
        self.engine()
        (self.saves / "dig.sav").write_bytes(b"field")
        events = self.run_slot(CAPTURE, 75, REQUEST="crash")
        self.assertIn("operator STOP", self.session.log.read_text())
        self.assertIn("step-remove", events)
        self.assertNotIn("register", events)
        self.assertFalse((self.store / SLOT).exists())

    def test_capture_and_cold_load(self):
        self.extension()
        self.engine()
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
            ["--capture-fixture", "../bad"],
            ["--save-fixture", "-bad"],
            [CAPTURE, "P" + "6" * 15 + "-" + "A" * 32, "45"],
            [LOAD, SLOT, "121"],
            [CAPTURE, "P65-LINE", "15"],
            [CAPTURE, "P64-../", "43"],
            ["--carryover-test", "30"],
            ["--bridge-check", "20"],
        ):
            result, events = self.session.invoke(args)
            self.assertEqual(result.returncode, 2, result.stdout)
            self.assertFalse(events)


load_tests = registered(NamedSlot)
