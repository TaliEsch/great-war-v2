"""Close the spent campaign windows and exercise the remaining save safeguards."""

from tools.twwf.tests import registered, test_carry_ids, test_runner_fixture

OLD = "P109-M3A"
NEW = "P132-M3B"
PUSH = "P135-M4"
PICK = "--carryover-capture"
LOAD = "--carryover-load"
FRESH = "--carryover-test"


class Sandbox(test_carry_ids.Closed):
    def setUp(self):
        super().setUp()
        self.data = test_runner_fixture.GuardedFixture()
        self.addCleanup(self.data.doCleanups)
        self.data.setUp()

    def tamper(self, mode, *paths):
        for path in paths:
            with self.subTest(file=path.name):
                original = path.read_bytes()
                path.write_bytes(b"wrong")
                stamp = path.stat().st_ctime_ns
                self.data.call(mode)
                self.assertEqual(path.stat().st_ctime_ns, stamp)
                path.write_bytes(original)

    def retained(self):
        f = self.data
        f.retained()
        f.call("verify", 0)
        self.tamper("verify", f.save, f.copy, f.previous, f.listing, f.meta, f.archive, f.acf)
        f.call("verify", 0)
        return f


class July(Sandbox):
    archive = "V2-TEST-ornes-50ba3ed08060.zip"

    def test_pair(self):
        f = self.data
        f.capture()
        f.call("import", 0)
        f.call("import")
        self.assertEqual(f.save.read_bytes(), test_runner_fixture.DATA)
        second = f.slots / "July.sav"
        second.write_bytes(b"second")
        f.call("capture", name=NEW)
        self.assertFalse((f.store / NEW).exists())
        self.refused("P132a", PICK, NEW, "75")

    def test_fallback(self):
        self.refused("P132d", PICK, NEW, "105")
        f = self.data
        f.capture()
        f.copy.write_bytes(b"changed")
        f.call("import")
        self.assertFalse(f.save.exists())

    def test_mutations(self):
        f = self.data
        for name in ("July.sav", f.save.name.upper(), "third.sav"):
            extra = f.slots / name
            extra.write_bytes(test_runner_fixture.DATA if name == "July.sav" else b"second")
            f.call("capture")
            self.assertFalse(f.fixture.exists())
            extra.unlink()

    def test_source(self):
        f = self.data
        f.capture()
        self.tamper("import", f.archive, f.acf, f.copy, f.meta)
        f.meta.write_bytes(f.meta.read_bytes().replace(test_runner_fixture.NAME.encode(), OLD.encode()))
        f.call("import")
        self.assertFalse(f.save.exists())

    def test_admission(self):
        for suffix in "abcdefghi":
            run = "P132" + suffix
            for op in (PICK, LOAD):
                for minutes in ("60", "75", "105"):
                    self.refused(run, op, NEW, minutes)
                self.refused(run, op, OLD, "75")

    def test_reserved(self):
        self.refused("P121", "--test", "30")
        self.refused("P132j", PICK, NEW, "75")
        self.change_kit("other.zip")
        self.refused("P132d", PICK, NEW, "105")


class Listed(Sandbox):
    archive = "V2-TEST-verdun-0386ddbcd800.zip"
    series = "P135"
    slot = PUSH
    minutes = "75"

    def test_windows(self):
        for suffix in "abcdefg":
            run = self.series + suffix
            self.refused(run, PICK, self.slot, self.minutes)
            self.refused(run, LOAD, self.slot, "75")
        self.refused(self.series + "d", LOAD, NEW, "75")
        self.refused(self.series + "a", PICK, self.slot, "105")
        self.refused(self.series + "b", FRESH, self.slot, "75")

    def test_failed_registration_is_not_a_successful_capture(self):
        s = self.session
        self.change_kit("V2-TEST-attacker-1-deadbeef1234.zip")
        result, events = s.play(FAIL="register")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(events[-5:], ["capture", "register", "remove", "restore", "check"])
        f = self.data
        f.retained()
        f.listing.unlink()
        f.call("verify")
        self.assertFalse(f.listing.exists())
        self.assertEqual(f.copy.read_bytes(), test_runner_fixture.DATA)

    def test_manual_then_read_only(self):
        f = self.data
        auto = f.save.rename(f.slots / "only_AUTO.sav")
        f.call("capture", env=dict(f.env, TWWF_KEEP_MANUAL="1"))
        self.assertFalse(f.fixture.exists())
        f.save.write_bytes(test_runner_fixture.DATA)
        self.retained()
        self.assertTrue(auto.exists())
        f.previous.unlink()
        f.call("verify")
        self.assertFalse(f.previous.exists())


class Hold(Listed):
    archive = "V2-TEST-holdline-88682d032a1f.zip"
    series = "P211"
    slot = "P211-HOLD"
    minutes = "90"

    def test_exact_selector(self):
        for other in ("1", "0", "", "P211", PUSH):
            self.refused("P211a", PICK, other, "90")
        self.refused("P135a", PICK, self.slot, "90")
        self.refused("P211a", FRESH, "30")

    def test_single_seal(self):
        self.refused("P211c", PICK, self.slot, "75")
        self.refused("P211d", LOAD, self.slot, "90")
        self.change_kit(Listed.archive)
        self.refused("P211c", PICK, self.slot, "90")
        self.data.retained()
        test_runner_fixture.kit(self.data.archive, root="V2_OTHER")
        self.data.call("verify")


class Turn(Sandbox):
    archive = "V2-TEST-about-e647b785bd20.zip"
    load = (LOAD, NEW, "90")
    fresh = (FRESH, "90")

    def test_windows(self):
        for suffix in "abcdefg":
            self.refused("P202" + suffix, *self.load)
            self.refused("P202" + suffix, *self.fresh)
        self.refused("P202a", LOAD, PUSH, "90")
        self.refused("P202a", PICK, NEW, "90")
        self.refused("P202a", LOAD, NEW, "75")
        self.refused("P202d", FRESH, "20")
        self.change_kit(July.archive)
        self.refused("P202b", *self.load)

    def test_exact_manual_read_only(self):
        f = self.retained()
        f.save.unlink()
        f.call("verify")
        self.refused("P202d", *self.fresh)
        self.assertFalse(f.save.exists())


class Occupation(Sandbox):
    archive = "V2-TEST-occupation-1b91a082685d.zip"

    def test_fresh(self):
        for suffix in "abc":
            self.refused("P212" + suffix, *Turn.fresh)
        self.assertFalse((self.root / "play-evidence/fixtures").exists())

    def test_no_fixture(self):
        for run in ("P212d", "P210a", "P210c", "P202d", "P212"):
            self.refused(run, *Turn.fresh)
        self.refused("P212a", *Turn.load)
        self.refused("P212b", PICK, NEW, "90")
        self.refused("P212a", FRESH, "30")
        self.refused("P212a", *Turn.fresh, "90")
        self.refused("P212a", "--carryover-check", "90")


load_tests = registered(July, Listed, Hold, Turn, Occupation)
