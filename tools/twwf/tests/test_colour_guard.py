"""Cold colour visits on the inert module host. No deployed helper or user data."""

from pathlib import Path
from unittest.mock import patch

from tools.runner import colour_guard, colour_kit, colour_visit, picture_guard
from tools.runner.guard_files import digest
from tools.twwf.tests import registered
from tools.twwf.tests import test_grid_bundle as fixture
from tools.twwf.tests import test_module_guard as menu

PIN = "--colour-pin-sha256"
SWITCH_VISIT = 2
FINAL_VISIT = 3
PREF = "mod_settings.json"
CLEAR = b"utc=2026-12-28T21:48:57Z event=gfx_latch_cleared frames=3\r\n"


def predecessor():
    """Supply just the DX12 and parser contracts added after the menu guard."""
    option = picture_guard.PICTURE.split("def picture_pull")[0]
    source = menu.menu_host().decode().replace("def main(argv):", option + "def main(argv):")
    source = source.replace(
        "    require(set(p.name for p in tree.iterdir()) == (set(SLOTS) if expect_installed else set()))",
        """    picture_option(tree, json.loads(regular(STATE_FILE, 1 << 20)) if expect_installed else None)
    require({p.name for p in tree.iterdir()} - {OPTION} == (set(SLOTS) if expect_installed else set()))""",
    )
    source = source.replace(",'--bridge-pin-sha256'", "").replace(
        "    args = parser.parse_args(argv)",
        """    ins.add_argument("--bridge-pin-sha256")
    sub.add_parser("verify")
    args = parser.parse_args(argv)

    if args.cmd == "install":
        if args.bridge_pin_sha256 is not None:
            require(args.loader_only and SHA256_RE.fullmatch(args.bridge_pin_sha256))
            require(args.bundle == args.bundle.resolve(strict=True))
    if args.cmd == "verify":
        return cmd_verify()""",
    )
    return picture_guard.admission(source).encode()


def payload(root, base):
    for name in (fixture.MODS, "examples"):
        (root / name).mkdir(mode=0o700)
    result = {}
    for key in colour_kit.colour_order(fixture.SERVER):
        leaf = root / key
        if key.endswith(".dll"):
            data = b"MZ inert colour module"
        elif key == colour_kit.MODULE_SPEC:
            data = colour_kit.module_spec(base)
        else:
            data = (Path("engine/specs") / leaf.name).read_bytes()
            if leaf.name.startswith("client_"):
                data = data.replace(b"log_only=1", b"log_only=0")
            if leaf.name == "client_host.spec":
                data += b"enable_graphics=1\n"
        leaf.write_bytes(data)
        leaf.chmod(0o600)
        result[key] = digest(data)
    return result


class ColourVisits(menu.MenuCase):
    def setUp(self):
        original = predecessor()
        with self.assertRaises(ValueError):
            colour_guard.render(original)
        with patch.object(colour_guard, "PREVIOUS", digest(original)), patch.object(menu, "inert_payload", payload):
            self.prepare(colour_guard.render(original), colour_kit.COLOUR_RUN)
        self.args[-2] = PIN
        self.log = self.base / "loader"
        self.store = self.base / "store"
        self.option = self.api["game"] / "CommandLine.txt"

    def record(self, visit):
        active = fixture.FRONT + fixture.ON + fixture.BACK
        self.stager.registry.write_bytes(self.stager.off if visit == FINAL_VISIT else active)
        look = b"neutral_daylight" if visit == 1 else b"warm"
        (self.store / PREF).write_bytes(b'{"schema":1,"ui":{"colour_look":"' + look + b'"},"mods":{}}')
        for pid in range(1 if visit == SWITCH_VISIT else 2):
            (self.log / f"client-step4-{pid + 1}.log").write_bytes(CLEAR)
            (self.log / f"step4-{pid + 3}.log").write_bytes(b"inert server")
        return ["colour-checkpoint", str(visit)]

    def test_spec_drift_before_render(self):
        for leaf, key in (
            ("bridge", b"log_only=1"),
            ("carryover", b"log_only=1"),
            ("client_host", b"enable_bridge=1"),
            ("client_host", b"enable_held_ground=0"),
            ("client_host", b"enable_scars=0"),
            ("client_graphics", b"trial_toggle_vk=0x0"),
            ("client_graphics", b"trial_cycle_ms=0"),
        ):
            name = leaf + ".spec"
            data = (Path("engine/specs") / name).read_bytes()
            self.assertRaises(ValueError, colour_guard._spec, name, data.replace(key, key + b"1"))
        host = "client_host.spec"
        data = (Path("engine/specs") / host).read_bytes()
        for raw in (data.rstrip(), data + b"enable_graphics=1\n"):
            self.assertRaises(ValueError, colour_guard._spec, host, raw)

    def test_install_preflight(self):
        with patch.dict(self.main.__globals__, grid_install=self.fail):
            self.assertRaises(ValueError, self.main, [*self.args, "--loader-only"])
            self.assertRaises(ValueError, self.main, [*self.args, "--bridge-pin-sha256", self.args[-1]])
            self.assertRaises(ValueError, self.main, [*self.args[:2], "P243a", *self.args[3:]])
        self.stager.stock()

    def test_publish_rollback_after_option_move(self):
        with (
            self.stager.interrupt(self.option.name, self.option.parent),
            self.assertRaisesRegex(OSError, "interrupted"),
        ):
            self.main(self.args)
        self.stager.stock()

    def test_interrupted_option_withdrawal(self):
        self.assertEqual(self.main(self.args), 0)
        with (
            self.stager.interrupt(self.option.name, self.api["STAGE_DIR"]),
            self.assertRaisesRegex(OSError, "interrupted"),
        ):
            self.main(["uninstall"])
        self.assertFalse((self.option.parent / self.api["ENTRY"]).exists())
        self.assertFalse(self.option.exists())
        self.assertTrue(self.api["STATE_FILE"].exists())
        self.assertEqual(self.main(["uninstall"]), 0)
        self.stager.stock()

    def test_option_collisions_and_tamper(self):
        alias = self.option.with_name("commandLINE.txt. ")
        for path in (alias, self.option):
            path.write_bytes(b"DX12\n")
            self.assertRaises(ValueError, self.main, self.args)
            self.assertEqual(path.read_bytes(), b"DX12\n")
            path.unlink()
            self.stager.stock()
        self.assertEqual(self.main(self.args), 0)
        alias.write_bytes(b"DX12\n")
        self.assertRaises(ValueError, self.main, ["verify"])
        alias.unlink()
        self.option.write_bytes(b"DX11\n")
        self.assertRaises(ValueError, self.main, ["verify"])
        self.assertRaises(ValueError, self.main, self.record(1))

    def test_visits_require_order_and_exact_enabled_count(self):
        self.assertEqual(self.main(self.args), 0)
        for visit in (1, 2, 3):
            if visit != FINAL_VISIT:
                self.assertRaises(ValueError, self.main, self.record(visit + 1))
                for path in self.log.iterdir():
                    path.unlink()
            args = self.record(visit)
            reg = self.stager.registry
            active = fixture.FRONT + fixture.ON + fixture.BACK
            reg.write_bytes(active if visit == FINAL_VISIT else self.stager.off)
            self.assertRaises(ValueError, self.main, args)
            self.assertFalse((self.base / f"visit{visit}").exists())
            reg.write_bytes(self.stager.off if visit == FINAL_VISIT else active)
            self.assertEqual(self.main(args), 0)
            self.assertRaises(ValueError, self.main, ["verify"])

    def test_unrendered_kit_has_no_approved_specs(self):
        args = (self.root, fixture.SERVER, self.base, self.args[-3], self.args[-1])
        self.assertRaises(ValueError, colour_kit.colour_source, *args)
        with patch.object(colour_kit, "COLOUR_SPECS", self.api["COLOUR_SPECS"]):
            files = colour_kit.colour_source(*args)
            self.assertEqual({key: digest(data) for key, data in files.items()}, self.hashes)

    def test_receipt_requires_a_complete_server_pair(self):
        self.assertRaises(ValueError, colour_visit.colour_preference, 0)
        self.assertRaises(ValueError, colour_visit.colour_logs, self.log, {"step4-1.log"}, 0)
        self.assertEqual(self.main(self.args), 0)
        self.record(1)
        self.assertEqual((self.store / PREF).read_bytes(), colour_visit.colour_preference(1))
        names = {p.name for p in self.log.iterdir()}
        self.assertEqual(set(colour_visit.colour_logs(self.log, names, 1)), names)
        self.assertRaises(ValueError, colour_visit.colour_logs, self.log, names - {"step4-3.log"}, 1)

    def test_two_reloads_and_one_uninterrupted_visit(self):
        self.assertEqual(self.main(self.args), 0)
        self.assertEqual(self.option.read_bytes(), b"DX12\n")
        for number in (1, 2, 3):
            args = self.record(number)
            self.assertEqual(self.main(args), 0)
            self.assertEqual(list(self.log.iterdir()), [])
            self.assertEqual((self.base / f"visit{number}" / PREF).read_bytes(), (self.store / PREF).read_bytes())
            self.assertRaises(ValueError, self.main, args)
        self.assertEqual(self.main(["uninstall"]), 0)
        self.stager.stock()

    def test_refuse_pending_boot_bad_receipt_and_changed_first_visit(self):
        self.assertEqual(self.main(self.args), 0)
        args = self.record(1)
        pending = self.store / "boot_pending_graphics.json"
        pending.write_bytes(b"{}")
        self.assertRaises(ValueError, self.main, args)
        pending.unlink()
        client = self.log / "client-step4-2.log"
        for raw in (b"no latch", CLEAR * 2):
            client.write_bytes(raw)
            self.assertRaises(ValueError, self.main, args)
        client.write_bytes(CLEAR)
        self.assertRaises(ValueError, self.main, ["checkpoint", "1"])
        self.assertEqual(self.main(args), 0)
        (self.base / "visit1" / client.name).write_bytes(b"changed")
        self.assertRaises(ValueError, self.main, self.record(2))
        self.assertFalse((self.base / "visit2").exists())

    def test_reject_wrong_mode_and_spare_example_before_publication(self):
        self.assertRaises(ValueError, self.main, [*self.args[:-2], "--grid-pin-sha256", self.args[-1]])
        (self.root / "examples" / "unexpected").mkdir()
        self.assertRaises(ValueError, self.main, self.args)
        self.stager.stock()


load_tests = registered(ColourVisits)
