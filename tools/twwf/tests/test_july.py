"""The June shortcut, fresh fallback and July reload never touch a live fixture."""

import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from tools.runner import about, july, listed
from tools.runner import carry_ids as ids
from tools.twwf.tests import registered
from tools.twwf.tests.test_carry_ids import CALLER, WINDOW_EXTENSION, WINDOW_SESSION

OLD = "P109-M3A"
NEW = "P132-M3B"
SLOT = "June.sav"
FIRST = b"June"
SECOND = b"July"
KIT = b"only the sealed kit"


class Sandbox(unittest.TestCase):
    def setUp(self):
        self.addCleanup(os.umask, os.umask(0o077))
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.host = Path(temp.name).resolve()
        self.ev = self.host / "play-evidence"
        self.store = self.ev / "fixtures"
        self.src = self.store / OLD
        self.dst = self.store / NEW
        self.src.mkdir(parents=True)
        self.user = self.host / "data/profile"
        self.slots = self.user / "remote/save_game"
        self.slots.mkdir(parents=True)
        self.june = self.slots / SLOT
        self.july = self.slots / "July.sav"
        self.before = self.host / ".game-session-snapshot"
        self.before.mkdir()
        self.proof = self.host / ".game-session-snapshot.ok"
        self.proof.touch()
        (self.host / ".game-run-active").touch()
        self.manifest = self.host / "data/build/manifest"
        self.manifest.parent.mkdir()
        self.manifest.write_text('"buildid" "17044257"\n')
        self.kit = self.host / july.ARCHIVE
        self.kit.write_bytes(KIT)
        self.pin = self.host / ".game-zip-sha256"
        self.pin.write_text(ids.digest(KIT) + "\n")
        self.pin.chmod(0o400)
        self.receipt = self.src / "meta.txt"
        self.receipt.write_text(
            f"name={OLD}\ncreated=2026-12-23T06:00:00Z\ngame_build=17044257\n"
            f"test_zip_sha256={july.JUNE_ZIP}\nsave_path=remote/save_game/{SLOT}\n"
            f"save_sha256={ids.digest(FIRST)}\n"
        )
        (self.src / SLOT).write_bytes(FIRST)
        self.exe = self.host / "game-fixture"
        self.session = self.host / "game-session"

    def roots(self):
        return (
            f"U=${{TWWF_GUARD_U:-{self.user}}}\nS=${{TWWF_GUARD_S:-{self.host}/before}}\n"
            f"ACF=${{TWWF_ACF:-{self.manifest}}}\n"
        ).encode()

    def install_pair(self, script, extension):
        self.exe.chmod(0o500)
        self.session.write_bytes(script)
        self.session.chmod(0o500)
        self.compile_watch(extension)
        self.watch["pin_bytes"] = self.pin.read_bytes()

    def compile_watch(self, extension):
        self.watch = dict(
            require=ids.require,
            re=re,
            step=4,
            operation="watch",
            home=None,
            fd=None,
            slots=None,
            sys=SimpleNamespace(stdin=SimpleNamespace(buffer=None)),
            time=SimpleNamespace(monotonic=lambda: 1),
        )
        exec(compile(extension, "test-july", "exec"), self.watch)

    def enter(self, run, flags, rc, *, kit=None, seal=None):
        log = self.ev / run / "runner.log"
        log.parent.mkdir(exist_ok=True)
        args = [self.session, "--mod", kit or self.kit, *flags]
        with log.open("wb") as out:
            env = {"TWWF_GUARD_NOLOCK": "1", "series": run, "expected": seal or ids.digest(KIT)}
            result = subprocess.run(args, stdout=out, stderr=subprocess.PIPE, timeout=4, check=False, env=env)
        self.assertEqual(result.returncode, rc, (args, result.stderr))
        self.watch.update(argv=[b"bash", *map(os.fsencode, args), b""], run=log.parent)
        return self.watch["main"]


class July(Sandbox):
    def setUp(self):
        super().setUp()
        roots = self.roots()
        # Call the generated admission guards before the synthetic session asks
        # for a fixture. No background processes, installer, guard or client.
        script = b"#!/bin/bash\n" + WINDOW_SESSION.replace(
            b"D=$1; evidence=$1/play-evidence; run=$evidence/$2; zip=$3; shift 3",
            b"D=${0%/*}; evidence=$D/play-evidence; run=$evidence/$series; zip=$2; shift 2",
        )
        script += b"if [[ $mode == --save-fixture || $mode == --carryover-load ]]; then exit 0; fi\n"
        with (
            patch.object(ids, "SESSION", ids.digest(script)),
            patch.object(ids, "EXTENSION", ids.digest(WINDOW_EXTENSION)),
            patch.multiple(
                july,
                FIXTURE=ids.digest(roots),
                SEAL=ids.digest(KIT),
                JUNE_SAVE=ids.digest(FIRST),
                JUNE_META=ids.digest(self.receipt.read_bytes()),
            ),
        ):
            self.exe.write_bytes(july.fixture(roots))
            self.guard, extension = july.guards(script, WINDOW_EXTENSION)
        self.exe.chmod(0o500)
        self.session.write_text('#!/bin/bash\nset -eu\n"${0%/*}/game-fixture" "$op" "$id" "$2"\nexit 0\n')
        self.session.chmod(0o500)
        self.compile_watch(extension)

    def launch(self, run, mode, name, rc=3, *, minutes=None):
        flag, duration = july.window(run)
        log = self.ev / run / "runner.log"
        log.parent.mkdir(exist_ok=True)
        args = [self.session, "--mod", self.kit, flag, NEW, minutes or duration]
        with log.open("wb") as out:
            result = subprocess.run(
                args, check=False, env={"op": mode, "id": name}, stdout=out, stderr=subprocess.PIPE, timeout=4
            )
        self.assertEqual(result.returncode, rc, result.stderr)

    def test_pair(self):
        self.launch("P132a", "import", OLD, 0)
        self.assertEqual(self.june.read_bytes(), FIRST)
        self.launch("P132a", "import", OLD)
        (self.slots / "noise_AUTO.sav").write_bytes(SECOND)
        self.launch("P132a", "capture", NEW)
        self.july.write_bytes(SECOND)
        self.launch("P132a", "capture", NEW, 0)
        self.assertEqual({p.name for p in self.dst.iterdir()}, {"meta.txt", "July.sav"})
        self.assertIn(ids.digest(KIT), (self.dst / "meta.txt").read_text())
        self.launch("P132a", "capture", NEW)
        self.july.unlink()
        self.june.unlink()
        self.launch("P132g", "import", NEW, 0)
        self.assertEqual(self.july.read_bytes(), SECOND)
        self.assertFalse(self.june.exists())

    def test_fallback(self):
        self.launch("P132d", "import", OLD)
        self.launch("P132d", "import", NEW)
        self.july.write_bytes(SECOND)
        self.launch("P132a", "capture", NEW)
        self.launch("P132d", "capture", NEW, 0)
        self.july.unlink()
        (self.dst / "July.sav").write_bytes(FIRST)
        self.launch("P132g", "import", NEW)
        self.assertFalse(self.july.exists())

    def test_mutations(self):
        self.launch("P132c", "import", OLD, 0)
        self.july.write_bytes(SECOND)
        self.june.write_bytes(b"changed")
        self.launch("P132c", "capture", NEW)
        self.june.write_bytes(FIRST)
        self.july.write_bytes(FIRST)
        self.launch("P132c", "capture", NEW)
        self.july.write_bytes(SECOND)
        extra = self.slots / "june.SAV"
        extra.write_bytes(FIRST)
        self.launch("P132c", "capture", NEW)
        extra.rename(self.slots / "third.sav")
        self.launch("P132c", "capture", NEW)
        self.assertFalse(self.dst.exists())

    def test_source(self):
        self.launch("P132a", "import", NEW)
        self.launch("P132b", "import", OLD, minutes="105")
        self.launch("P132h", "import", OLD)
        for path in (self.kit, self.pin, self.manifest, self.receipt, self.src / SLOT, self.proof):
            original = path.read_bytes()
            path.chmod(0o600)
            path.write_bytes(b"wrong")
            self.launch("P132a", "import", OLD)
            path.write_bytes(original)
            self.pin.chmod(0o400)
        self.receipt.write_bytes(self.receipt.read_bytes().replace(b"06:", b"07:"))
        self.launch("P132a", "import", OLD)
        self.assertFalse(self.june.exists())

    def admit(self, run, kit, values, *, allow=False, seal=None):
        log = self.ev / run / "runner.log"
        log.parent.mkdir(exist_ok=True)
        args = [self.session, "--mod", kit, *values]
        env = {"series": run, "expected": seal or ids.digest(KIT)}
        with log.open("wb") as out:
            result = subprocess.run(args, check=False, env=env, stdout=out, stderr=subprocess.PIPE, timeout=4)
        self.assertEqual(result.returncode, 0 if allow else 2, (args, result.stderr))
        shortcut = allow and values[0] == b"--carryover-capture" and values[2] == b"75"
        self.assertEqual(self.june.exists(), shortcut)
        if shortcut:
            self.assertEqual(self.june.read_bytes(), FIRST)
            self.june.unlink()
        return [b"bash", *map(os.fsencode, args), b""]

    def test_admission(self):
        self.session.chmod(0o700)
        self.session.write_bytes(self.guard)
        pickup, reload_flag = b"--carryover-capture", b"--carryover-load"
        for suffix in "abcdefghi":
            run = "P132" + suffix
            flag = pickup if suffix < "g" else reload_flag
            duration = b"105" if suffix in "def" else b"75"
            good = flag, NEW, duration
            self.admit(run, self.kit, good, seal="0" * 64)
            for op in (pickup, reload_flag):
                for minutes in (b"60", b"75", b"105"):
                    self.check_pair(run, self.kit, (op, NEW, minutes), (op, NEW, minutes) == good)
            self.check_pair(run, self.kit, (flag, OLD, duration))
            self.check_pair(run, self.host / "other.zip", good)

    def check_pair(self, run, kit, values, allow=False):
        argv = self.admit(run, kit, values, allow=allow)
        self.watch.update(run=SimpleNamespace(name=run), argv=argv)
        if allow:
            self.assertEqual(self.watch["main"](), (int(values[2]) + 20) * 60 + 1)
        else:
            with self.assertRaises(ValueError):
                self.watch["main"]()

    def test_reserved(self):
        self.session.chmod(0o700)
        self.session.write_bytes(self.guard)
        other = self.host / "other.zip"
        ordinary = b"--test", "", b"30"
        self.admit("P121", other, ordinary, allow=True)
        self.admit("P121", self.kit, ordinary)
        self.admit("P132d", other, ordinary)
        self.check_pair("P132j", self.kit, (b"--carryover-capture", NEW, b"75"))
        with self.assertRaises(ValueError):
            july.fixture(b"other")
        with self.assertRaises(ValueError):
            july.window("P132j")


PUSH = "P135-M4"
LISTED_SESSION = (
    b"#!/bin/bash\n"
    + WINDOW_SESSION.replace(
        b"D=$1; evidence=$1/play-evidence; run=$evidence/$2; zip=$3; shift 3",
        b"D=${0%/*}; evidence=$D/play-evidence; run=$evidence/$series; zip=$2; shift 2",
    )
    .replace(b"mode=$1;", b"unset TWWF_GUARD_U TWWF_GUARD_S\nmode=$1;")
    .replace(b"exit 2;;", b"exit 2\n    ;;")
    + b"""
if [[ $mode == --save-fixture || $mode == --carryover-load ]]; then exit 2; fi
guard() { [[ $1 == register && $2 == P135-M4 && -f $evidence/fixtures/$2/meta.txt ]] || return 1
    [[ ! -v TWWF_GUARD_NOLOCK && ! -f $D/refuse ]] || return 1
    echo "$2" > "$D/kept-saves.txt"; }
guard=guard
if [[ $mode == --carryover-capture ]]; then
    if "$D/game-fixture" capture "$name" "$zip" >/dev/null; then true; else exit 6; fi
fi
"""
)


class Listed(Sandbox):
    series = "P135"
    slot = PUSH
    minutes = "75"
    hold = False

    def setUp(self):
        super().setUp()
        self.dst = self.store / self.slot
        self.load = ("--carryover-load", self.slot, "75")
        self.fresh = ("--carryover-capture", self.slot, self.minutes)
        script_in = (TURN_SESSION if self.hold else LISTED_SESSION).replace(PUSH.encode(), self.slot.encode())
        extension_in = TURN_EXTENSION if self.hold else WINDOW_EXTENSION
        self.kit = self.host / (listed.HOLD_ARCHIVE if self.hold else listed.ARCHIVE)
        self.kit.write_bytes(KIT)
        self.before_slot = self.before / "remote/save_game/July.sav"
        self.before_slot.parent.mkdir(parents=True)
        self.sealed = self.dst / "July.sav"
        self.meta = self.dst / "meta.txt"
        self.listing = self.host / "kept-saves.txt"
        roots = self.roots()
        with (
            patch.object(ids, "EXTENSION", ids.digest(extension_in)),
            patch.object(july, "FIXTURE", ids.digest(roots)),
            patch.multiple(listed, SESSION=ids.digest(script_in), SEAL=ids.digest(KIT), HOLD_SEAL=ids.digest(KIT)),
        ):
            self.exe.write_bytes(listed.fixture(roots, hold=self.hold))
            script, extension = listed.guards(script_in, extension_in, hold=self.hold)
        self.install_pair(script, extension)

    def test_windows(self):
        for suffix in "abc":
            self.assertEqual(self.enter(self.series + suffix, self.fresh, 6)(), (int(self.minutes) + 20) * 60 + 1)
        for suffix in "def":
            self.assertEqual(self.enter(self.series + suffix, self.load, 3)(), 5701)
        self.enter(self.series + "a", self.fresh, 2, seal=july.SEAL)
        with self.assertRaises(ValueError):
            self.enter(self.series + "d", self.load, 2, kit=self.host / july.ARCHIVE)()
        for suffix, flags in [
            ("a", self.load),
            ("f", self.fresh),
            ("g", self.load),
            ("d", ("--carryover-load", NEW, "75")),
            ("a", ("--carryover-capture", self.slot, "105")),
            ("b", ("--carryover-test", self.slot, "75")),
        ]:
            with self.assertRaises(ValueError):
                self.enter(self.series + suffix, flags, 2)()

    def test_failed_registration_is_not_a_successful_capture(self):
        self.july.write_bytes(SECOND)
        (self.host / "refuse").touch()
        self.enter(self.series + "a", self.fresh, 6)
        self.assertEqual(self.sealed.read_bytes(), SECOND)
        self.assertFalse(self.listing.exists())

    def test_manual_then_read_only(self):
        (self.slots / "only_AUTO.sav").write_bytes(FIRST)
        self.enter(self.series + "a", self.fresh, 6)
        self.assertFalse(self.listing.exists())
        self.july.write_bytes(SECOND)
        self.june.write_bytes(FIRST)
        self.enter(self.series + "b", self.fresh, 6)
        self.june.unlink()
        self.enter(self.series + "c", self.fresh, 0)
        self.assertEqual(self.sealed.read_bytes(), SECOND)
        self.assertEqual(self.listing.read_text(), self.slot + "\n")
        self.enter(self.series + "a", self.fresh, 2)
        self.enter(self.series + "d", self.load, 3)
        self.assertFalse(self.before_slot.exists())
        self.before_slot.write_bytes(SECOND)
        self.enter(self.series + "d", self.load, 0)
        for path in (self.july, self.sealed, self.before_slot, self.listing, self.meta, self.kit, self.proof):
            original = path.read_bytes()
            path.write_bytes(b"wrong")
            self.enter(self.series + "e", self.load, 3)
            self.assertEqual(path.read_bytes(), b"wrong")
            path.write_bytes(original)
        self.listing.chmod(0o660)
        self.enter(self.series + "e", self.load, 3)
        self.listing.chmod(0o600)
        self.july.unlink()
        self.enter(self.series + "f", self.load, 3)
        self.assertFalse(self.july.exists())
        self.assertNotIn(b"import_save", self.exe.read_bytes())
        with self.assertRaises(ValueError):
            listed.fixture(b"wrong", hold=self.hold)
        with self.assertRaises(ValueError):
            listed.guards(b"wrong", b"wrong", hold=self.hold)


TURN_SESSION = LISTED_SESSION.replace(b"mode=$1; name=$2; minutes=$3", b"mode=$1; name=${2-}; minutes=${!#}").replace(
    b"--carryover-capture|--carryover-load)",
    b"""--carryover-test)
    [[ $# == 2 && ( $2 == 15 || $2 == 20 || $2 == 30 ) ]] || exit 2
    name=;;
--carryover-capture|--carryover-load)""",
)
# The real host checks the fixture inside the old step-4 branch, not after it.
TURN_EXTENSION = (
    WINDOW_EXTENSION.replace(b"        pass", b"        require(" + CALLER.split(" and ", 1)[1].encode() + b")")
    .replace(CALLER.encode(), CALLER.split(" and ", 1)[0].encode())
    .replace(
        b"\n\ndef main():",
        b'\n        if operation != "remove":\n'
        b'            require(re.fullmatch(rb"[0-9a-f]{64}\\n", pin_bytes) is not None)\n\n\ndef main():',
    )
)


class Hold(Listed):
    series = "P211"
    slot = "P211-HOLD"
    minutes = "90"
    hold = True

    def test_exact_selector(self):
        for other in (1, 0, None, "P211"):
            with self.assertRaises(ValueError):
                listed._visit(other)

    def test_single_seal(self):
        for run, flags in [
            ("P135a", self.fresh),
            ("P211a", ("--carryover-test", "30")),
            ("P211b", (self.fresh[0], PUSH, "90")),
            ("P211c", (self.fresh[0], self.slot, "75")),
            ("P211d", (self.load[0], self.slot, "90")),
        ]:
            with self.assertRaises(ValueError):
                self.enter(run, flags, 2)()
        with self.assertRaises(ValueError):
            self.enter("P211a", self.fresh, 2, kit=self.host / listed.ARCHIVE)()
        self.watch["pin_bytes"] = (listed.SEAL + "\n").encode()
        with self.assertRaises(ValueError):
            self.enter("P211c", self.fresh, 2, seal=listed.SEAL)()
        self.watch["operation"] = "remove"
        self.assertEqual(self.watch["main"](), 6601)


class Turn(Sandbox):
    load = ("--carryover-load", NEW, "90")
    fresh = ("--carryover-test", "90")

    def setUp(self):
        super().setUp()
        self.kit = self.host / about.ARCHIVE
        self.kit.write_bytes(KIT)
        self.dst.mkdir()
        self.sealed = self.dst / "July.sav"
        self.before_slot = self.before / "remote/save_game/July.sav"
        self.before_slot.parent.mkdir(parents=True)
        for path in (self.sealed, self.before_slot, self.july):
            path.write_bytes(SECOND)
        self.listing = self.host / "kept-saves.txt"
        self.listing.write_text(f"{OLD}\n{NEW}\n{PUSH}\n")
        self.meta = self.dst / "meta.txt"
        self.meta.write_text(
            self.receipt.read_text()
            .replace(OLD, NEW)
            .replace(july.JUNE_ZIP, july.SEAL)
            .replace(SLOT, "July.sav")
            .replace(ids.digest(FIRST), ids.digest(SECOND))
        )
        roots = self.roots()
        with (
            patch.object(ids, "EXTENSION", ids.digest(TURN_EXTENSION)),
            patch.object(july, "FIXTURE", ids.digest(roots)),
            patch.object(listed, "SESSION", ids.digest(TURN_SESSION)),
            patch.multiple(
                about, SEAL=ids.digest(KIT), SAVE=ids.digest(SECOND), META=ids.digest(self.meta.read_bytes())
            ),
        ):
            self.exe.write_bytes(about.fixture(roots))
            script, extension = about.guards(TURN_SESSION, TURN_EXTENSION)
        self.install_pair(script, extension)

    def test_windows(self):
        for suffix in "abcdef":
            flags = self.load if suffix in "abc" else self.fresh
            self.assertEqual(self.enter("P202" + suffix, flags, 0)(), 6601)
        for suffix, flags in [
            ("a", self.fresh),
            ("d", self.load),
            ("g", self.fresh),
            ("a", ("--carryover-load", PUSH, "90")),
            ("a", ("--carryover-capture", NEW, "90")),
            ("a", ("--carryover-load", NEW, "75")),
            ("d", ("--carryover-test", "20")),
        ]:
            with self.assertRaises(ValueError):
                self.enter("P202" + suffix, flags, 2)()
        with self.assertRaises(ValueError):
            self.enter("P202b", self.load, 2, kit=self.host / july.ARCHIVE)()
        self.watch["pin_bytes"] = (july.SEAL + "\n").encode()
        with self.assertRaises(ValueError):
            self.enter("P202c", self.load, 2, seal=july.SEAL)()
        self.watch["operation"] = "remove"
        self.assertEqual(self.watch["main"](), 6601)

    def test_exact_manual_read_only(self):
        for token in (b"write_file", b"os.mkdir", b"capture(", b"import_save", b"os.rename"):
            self.assertNotIn(token, self.exe.read_bytes())
        self.enter("P202b", self.load, 0)
        for path in (self.sealed, self.july, self.before_slot, self.listing, self.meta, self.proof, self.kit):
            original = path.read_bytes()
            changed = original.replace(b"06:00", b"07:00") if path == self.meta else b"wrong"
            path.write_bytes(changed)
            self.enter("P202c", self.load, 3)
            self.assertEqual(path.read_bytes(), changed)
            path.write_bytes(original)
        self.july.unlink()
        self.enter("P202c", self.load, 3)
        self.enter("P202d", self.fresh, 0)
        self.assertFalse(self.july.exists())
        with self.assertRaises(ValueError):
            about.fixture(b"other")
        with self.assertRaises(ValueError):
            about.guards(b"other", b"other")


class Occupation(Sandbox):
    fresh = ("--carryover-test", "90")

    def setUp(self):
        super().setUp()
        self.kit = self.host / about.OCCUPATION
        self.kit.write_bytes(KIT)
        with (
            patch.object(ids, "EXTENSION", ids.digest(TURN_EXTENSION)),
            patch.object(listed, "SESSION", ids.digest(TURN_SESSION)),
            patch.object(about, "OCCUPATION_SEAL", ids.digest(KIT)),
        ):
            script, extension = about.occupation(TURN_SESSION, TURN_EXTENSION)
        self.session.write_bytes(script)
        self.session.chmod(0o500)
        self.compile_watch(extension)
        self.watch["pin_bytes"] = self.pin.read_bytes()

    def test_fresh(self):
        for suffix in "abc":
            self.assertEqual(self.enter("P212" + suffix, self.fresh, 0)(), 6601)
        self.assertFalse(self.exe.exists())
        self.assertFalse(self.july.exists())
        with self.assertRaises(ValueError):
            about.occupation(b"other", b"other")

    def test_no_fixture(self):
        for run, args in [
            ("P212d", self.fresh),
            ("P210a", self.fresh),
            ("P210c", self.fresh),
            ("P202d", self.fresh),
            ("P212", self.fresh),
            ("P212a", Turn.load),
            ("P212b", ("--carryover-capture", NEW, "90")),
            ("P212a", ("--carryover-test", "30")),
            ("P212a", ("--carryover-test", "90", "90")),
            ("P212a", ("--carryover-check", "90")),
        ]:
            with self.assertRaises(ValueError):
                self.enter(run, args, 2)()
        with self.assertRaises(ValueError):
            self.enter("P212a", self.fresh, 2, kit=self.host / about.ARCHIVE)()
        self.watch["pin_bytes"] = (about.SEAL + "\n").encode()
        with self.assertRaises(ValueError):
            self.enter("P212c", self.fresh, 2, seal=about.SEAL)()
        self.watch["operation"] = "remove"
        self.assertEqual(self.watch["main"](), 6601)


load_tests = registered(July, Listed, Hold, Turn, Occupation)
