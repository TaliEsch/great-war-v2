"""Exercise the whole three-visit menu renderer on an inert host. No real profile or game paths."""

import json
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.runner import module_guard, module_kit
from tools.runner.guard_files import digest
from tools.twwf.tests import registered
from tools.twwf.tests import test_grid_bundle as fixture
from tools.twwf.tests import test_grid_guard as prior

RUN = "P239a"
CLIENT_LOG = "client-step4-10.log"
SERVER_LOG = "step4-20.log"


def menu_host():
    # Exercise the same real predecessor as the grid interrupt tests, never an installed tool.
    previous = prior.render(prior.HOST)
    with patch.object(module_guard, "PREVIOUS_GRID", digest(previous)):
        return module_guard.render(previous)


def inert_payload(root, base):
    files = {}
    for name in module_kit.module_order(fixture.SERVER):
        if name.endswith(".dll"):
            data = b"MZ-inert"
        elif name.endswith(".maps"):
            data = Path("engine/specs/step2.maps").read_bytes()
        elif name == module_kit.MODULE_SPEC:
            data = module_kit.module_spec(base)
        else:
            fields = fixture.grid.grid_fields()[Path(name).name].copy()
            if "enable_held_ground" in fields:
                fields["enable_held_ground"] = "0"
            data = ("build=17044257\n" + "".join(f"{key}={value}\n" for key, value in fields.items())).encode()
        files[name] = data
    for number, (name, dll) in module_kit.MODULE_EXAMPLES.items():
        folder = f"examples/{number}/"
        item = {"mod_id": name, "name": "test", "version": "1.0", "dll": dll, "target_build": 17044257, "abi": 1}
        files[folder + dll] = b"MZ-inert-" + number.encode()
        files[folder + "tgwv2_dll.json"] = json.dumps(item).encode()
    for directory in (fixture.MODS, "examples", "examples/2001", "examples/2002"):
        (root / directory).mkdir(mode=0o700)
    for leaf, data in files.items():
        (root / leaf).write_bytes(data)
        (root / leaf).chmod(0o600)
    return {key: digest(data) for key, data in files.items()}


class MenuCase(unittest.TestCase):
    def prepare(self, host, run):
        self.stager = prior.Stager()
        self.addCleanup(self.stager.doCleanups)
        with patch.object(prior, "render", return_value=host):
            self.stager.setUp()
        self.api = self.stager.api
        self.main = self.stager.main
        self.base = self.api["COPY2_EVIDENCE"] / run
        self.root = self.stager.root / "private"
        self.root.mkdir(mode=0o700)
        archive = self.stager.root / "menu.zip"
        raw = fixture.synthetic_zip(dict.fromkeys(self.api["MODULE_FILES"], b"V2_TEST inert"))
        archive.write_bytes(raw)
        self.hashes = inert_payload(self.root, self.base)
        pin = fixture.grid.grid_pin(run, digest(raw), self.hashes)
        (self.root / "pin").write_bytes(pin)
        (self.root / "pin").chmod(0o400)
        self.args = [
            "install",
            "--run-id",
            run,
            "--bundle",
            str(self.root),
            "--mod",
            str(archive),
            "--mod-sha256",
            digest(raw),
            "--module-pin-sha256",
            digest(pin),
        ]


class ColdVisits(MenuCase):
    def setUp(self):
        self.prepare(menu_host(), RUN)

    def cold(self, visit):
        self.stager.registry.write_bytes(fixture.FRONT + fixture.ON + fixture.BACK)
        self.api["settings"].write_bytes(b"changes after start")
        for leaf in (CLIENT_LOG, SERVER_LOG):
            (self.base / "loader" / leaf).write_text(f"inert {visit}")
        rows = [{"workshop_id": "0", "mod_id": "tgwv2_core", "enabled": True, "status": "loaded", "sha256": ""}]
        for number, (name, dll) in module_kit.MODULE_EXAMPLES.items():
            disabled = "pending_off" if number == "2001" else "init_failed"
            rows.append(
                {
                    "workshop_id": number,
                    "mod_id": name,
                    "enabled": visit == 1,
                    "status": "pending_on" if visit == 1 else disabled,
                    "sha256": self.hashes[f"examples/{number}/{dll}"],
                }
            )
        store = self.base / "store"
        (store / module_kit.MODULE_CHOICES).write_text(json.dumps({"mods": rows}))
        (store / module_kit.MODULE_PREFS).write_text('{"schema":1,"ui":{"do_not_show_dll_warning":false},"mods":{}}')
        if visit != 1:
            (store / module_kit.MODULE_REPORT).write_text(
                "[TGWV2] mod=example_hello status=loaded detail=1.0\n"
                "[TGWV2] mod=example_broken status=init_failed detail=tgwv2_workshop_init_returned_0\n"
            )

    def test_binding_before_publish_matches_guarded_checkpoints(self):
        # The operator can independently check the signed source without invoking the stager.
        files, examples = module_kit.module_source(self.root, fixture.SERVER, self.base, self.args[-3], self.args[-1])
        self.assertEqual(set(files), set(module_kit.module_order(fixture.SERVER)))
        self.assertEqual(len(examples), 4)
        self.main(self.args)
        self.cold(1)
        prefs = (self.base / "store" / module_kit.MODULE_PREFS).read_bytes()
        self.assertLess(len(prefs), module_kit.MODULE_STORE_LIMIT)
        module_kit.module_preferences(prefs)
        choices = (self.base / "store" / module_kit.MODULE_CHOICES).read_bytes()
        module_kit.module_choices(choices, examples, True)
        with self.assertRaises(ValueError):
            module_kit.module_choices(choices, examples, False)
        self.main(["uninstall", "--unexpected-grid-exit"])
        self.stager.stock()

    def test_same_pids_fresh_files_three_starts(self):
        self.assertEqual(self.main(self.args), 0)
        self.assertEqual(self.api["cmd_verify"](), 0)
        for visit in (1, 2):
            self.cold(visit)
            self.assertEqual(self.main(["checkpoint", str(visit)]), 0)
            self.assertFalse(any((self.base / "loader").iterdir()))
            self.assertEqual((self.base / f"visit{visit}" / CLIENT_LOG).read_text(), f"inert {visit}")
            self.assertEqual(self.api["settings"].read_bytes(), b"changes after start")
            with self.assertRaises(ValueError):
                self.main(["checkpoint", str(visit)])
        self.stager.registry.write_bytes(self.stager.off)
        self.assertEqual(self.main(["uninstall"]), 0)
        self.stager.stock()

    def test_no_suppressed_warning_or_imported_preferences(self):
        self.main(self.args)
        self.cold(1)
        prefs = self.base / "store" / module_kit.MODULE_PREFS
        raw = prefs.read_bytes()
        for wrong in (
            raw.replace(b"false", b"true"),
            raw.replace(b"false", b"0"),
            raw.replace(b"1", b"true"),
            raw.replace(b"{}", b'{"stale":true}'),
            raw.replace(b'"mods":', b'"mods":{},"mods":'),
        ):
            prefs.write_bytes(wrong)
            with self.assertRaises(ValueError):
                self.main(["checkpoint", "1"])
            self.assertFalse((self.base / "visit1").exists())
        self.main(["uninstall", "--unexpected-grid-exit"])
        self.stager.stock()
        self.assertEqual(prefs.read_bytes(), wrong)

    def test_wrong_pin_or_inventory_before_publication(self):
        with self.assertRaises(ValueError):
            module_guard.render(b"not the known guard")
        with self.assertRaises(ValueError):
            self.main([*self.args[:-1], "0" * 64])
        (self.root / "examples/2002/extra").touch()
        with self.assertRaises(ValueError):
            self.main(self.args)
        self.stager.stock()

    def test_no_advance_after_latch_or_wrong_archive(self):
        self.main(self.args)
        self.cold(1)
        for leaf in (
            "store/boot_pending.json",
            "store/client_disabled.json",
            "loader/unexpected",
            "examples/2001/extra",
        ):
            path = self.base / leaf
            path.touch()
            with self.assertRaises(ValueError):
                self.main(["checkpoint", "1"])
            self.assertFalse((self.base / "visit1").exists())
            path.unlink()
        self.main(["checkpoint", "1"])
        self.cold(2)
        (self.base / "visit1" / CLIENT_LOG).write_bytes(b"changed")
        with self.assertRaises(ValueError):
            self.main(["checkpoint", "2"])
        self.main(["uninstall", "--unexpected-grid-exit"])
        self.stager.stock()

    def test_refuse_even_when_bad_payload_was_repinned(self):
        for leaf, old, new in (
            (module_kit.MODULE_SPEC, b"allow_steam_restart=0", b"allow_steam_restart=1"),
            (f"{fixture.MODS}/client_host.spec", b"enable_held_ground=0", b"enable_held_ground=1"),
            (f"{fixture.MODS}/client_host.spec", b"enable_scars=0", b"enable_scars=1"),
            (f"{fixture.MODS}/bridge.spec", b"log_only=0", b"log_only=1"),
            ("examples/2002/tgwv2_dll.json", b'"abi": 1', b'"abi": true'),
            ("examples/2001/tgwv2_dll.json", b"17044257", b"17044257.0"),
        ):
            path = self.root / leaf
            original = path.read_bytes()
            self.assertIn(old, original)
            wrong = original.replace(old, new)
            path.write_bytes(wrong)
            pin = fixture.grid.grid_pin(RUN, self.args[-3], self.hashes | {leaf: digest(wrong)})
            receipt = self.root / "pin"
            receipt.chmod(0o600)
            receipt.write_bytes(pin)
            receipt.chmod(0o400)
            with self.subTest(leaf=leaf, value=new), self.assertRaises(ValueError):
                module_kit.module_source(self.root, fixture.SERVER, self.base, self.args[-3], digest(pin))
            path.write_bytes(original)
        self.stager.stock()

    def reject_checkpoint(self, visit):
        with self.assertRaises(ValueError):
            self.main(["checkpoint", str(visit)])
        self.assertFalse((self.base / f"visit{visit}").exists())
        self.assertTrue((self.base / "loader" / SERVER_LOG).is_file())

    def test_no_early_report_or_visit_out_of_order(self):
        self.main(self.args)
        self.cold(1)
        self.stager.registry.write_bytes(self.stager.off)
        self.reject_checkpoint(1)
        self.cold(1)
        report = self.base / "store" / module_kit.MODULE_REPORT
        report.touch()
        self.reject_checkpoint(1)
        self.cold(2)
        self.reject_checkpoint(2)
        self.main(["uninstall", "--unexpected-grid-exit"])
        self.stager.stock()

    def test_both_real_outcomes_required_once(self):
        self.main(self.args)
        self.cold(1)
        self.main(["checkpoint", "1"])
        self.cold(2)
        report = self.base / "store" / module_kit.MODULE_REPORT
        data = report.read_bytes()
        report.unlink()
        self.reject_checkpoint(2)
        for malformed in (
            b"",
            data.replace(b"init_failed", b"loaded"),
            data.replace(b"loaded", b"missing"),
            data + data,
        ):
            report.write_bytes(malformed)
            self.reject_checkpoint(2)
        report.write_bytes(data)
        choices = self.base / "store" / module_kit.MODULE_CHOICES
        raw = json.loads(choices.read_bytes())
        raw["mods"][-1]["enabled"] = True
        choices.write_text(json.dumps(raw))
        self.reject_checkpoint(2)
        self.main(["uninstall", "--unexpected-grid-exit"])
        self.stager.stock()

    def test_publish_failure_rolls_back_menu(self):
        with self.stager.interrupt(self.api["MARKER"], self.api["game"]), self.assertRaises(OSError):
            self.main(self.args)
        self.stager.stock()

    def test_interrupted_module_withdrawal_is_recoverable(self):
        self.main(self.args)
        with self.stager.interrupt("withdrawn"), self.assertRaises(OSError):
            self.main(["uninstall"])
        self.assertTrue(self.api["STATE_FILE"].is_file())
        self.assertFalse((self.api["game"] / self.api["ENTRY"]).exists())
        self.main(["uninstall"])
        self.stager.stock()


class WarningLook(MenuCase):
    def test_cancel_then_withdraw_without_checkpoint(self):
        original = menu_host()
        with patch.object(module_guard, "PREVIOUS_MENU", digest(original)):
            revised = module_guard.render_look(original)
            with self.assertRaises(ValueError):
                module_guard.render_look(revised)
        self.assertEqual(revised, original.replace(b"P239a", b"P239b"))
        self.prepare(revised, "P239b")
        old = self.base.with_name(RUN)
        old.mkdir(mode=0o700, parents=True)
        (old / "sealed").write_bytes(b"original visits")
        with self.assertRaises(ValueError):
            self.main([*self.args[:2], RUN, *self.args[3:]])
        self.stager.stock()
        self.assertEqual(self.main(self.args), 0)
        self.assertEqual(self.api["cmd_verify"](), 0)
        for leaf in (CLIENT_LOG, SERVER_LOG):
            (self.base / "loader" / leaf).write_text("menu")
        self.stager.registry.write_bytes(self.stager.off)
        self.assertEqual(self.main(["uninstall"]), 0)
        self.stager.stock()
        self.assertEqual((old / "sealed").read_bytes(), b"original visits")
        self.assertFalse((self.base / "visit1").exists())


load_tests = registered(ColdVisits, WarningLook)
