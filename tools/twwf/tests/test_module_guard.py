"""Exercise the whole three-visit menu renderer on an inert host. No real profile or game paths."""

import io
import json
import runpy
import tempfile
import unittest
from contextlib import redirect_stdout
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
    def test_transaction_uses_fresh_evidence_and_keeps_residual_check(self):
        original = residual_host()
        with patch.object(module_guard, "PREVIOUS_PLAIN", digest(original)):
            changed = module_guard.render_transaction(original)
            for unknown in (original + b"# drift", changed):
                with self.assertRaises(ValueError):
                    module_guard.render_transaction(unknown)
        self.assertEqual(changed, original.replace(b"P239b", b"P239c", 1))
        self.prepare(changed, "P239c")
        self.assertIn("plain_check_mods_off", self.api)
        old = self.base.with_name("P239b")
        old.mkdir(mode=0o700, parents=True)
        (old / "observed").write_bytes(b"failed visit")
        with self.assertRaises(ValueError):
            self.main([*self.args[:2], "P239b", *self.args[3:]])
        self.stager.stock()
        self.assertEqual(self.main(self.args), 0)
        self.assertEqual(self.api["cmd_verify"](), 0)
        for leaf in (CLIENT_LOG, SERVER_LOG):
            (self.base / "loader" / leaf).write_text("warning cancelled")
        self.stager.registry.write_bytes(self.stager.off)
        self.assertEqual(self.main(["uninstall"]), 0)
        self.stager.stock()
        self.assertEqual((old / "observed").read_bytes(), b"failed visit")
        self.assertFalse((self.base / "visit1").exists())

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


PLAIN_UNINSTALL = rb"""def bridge_record(record, server): return None
def restore_settings(meta):
    raw = SETTINGS_BACKUP.read_bytes()
    settings.write_bytes(raw)
    SETTINGS_BACKUP.unlink()
    return digest(raw)
def cmd_uninstall() -> int:
    game, mods_dir = verify_copy2_targets()
    if not os.path.lexists(STATE_FILE):
        check_interrupted_stage()
        check_stock_inventory(game, expect_installed=False)
        print("copy2-stage: already uninstalled (Copy 2 STOCK byte-identical)")
        return 0
    ensure_copy2_idle()
    record = json.loads(regular(STATE_FILE, 1 << 20))
    require(identity(game) == record["root"] and identity(mods_dir) == record["mods_root"])
    STAGE_DIR.mkdir(mode=PRIVATE, exist_ok=True)
    baseline = bridge_record(record, STEP4_LIBS) is not None
    for slot in reversed(SLOTS):
        dst, src = STAGE_DIR / slot, game / slot
        if not os.path.lexists(dst) and os.path.lexists(src):
            require(identity(src) == record["slot_ids"][slot])
            move(src, dst)
        require(identity(dst) == record["slot_ids"][slot])
    require(check_stock_inventory(game, expect_installed=False) == record["stock"])
    if record["mod_tops"]:
        (STAGE_DIR / "mods").mkdir(mode=PRIVATE, exist_ok=True)
        for top in record["mod_tops"]:
            dst, src = STAGE_DIR / "mods" / top, mods_dir / top
            if not os.path.lexists(dst) and os.path.lexists(src):
                require(identity(src) == record["mod_slot_ids"][top])
                move(src, dst)
            require(identity(dst) == record["mod_slot_ids"][top] and not os.path.lexists(src))
    c1_idle, c1_reason = copy1_idle_status()
    if c1_idle:
        restored_sha = restore_settings(record["settings"])
        settings_note = f"Player_settings_1.bin restored & verified ({restored_sha})"
    else:
        if os.path.lexists(SETTINGS_BACKUP):
            SETTINGS_BACKUP.unlink()
        settings_note = f"Player_settings_1.bin left untouched (Copy 1 open: {c1_reason})"
    shutil.rmtree(STAGE_DIR)
    STATE_FILE.unlink()
    sync(COPY2_ROOT)
    print(
        f"copy2-stage: uninstalled cleanly; Copy 2 STOCK byte-identical, slots & staged mods removed, "
        f"{settings_note}"
    )
    return 0"""


def residual_host():
    # Pure-synthetic chain from prior.HOST -> grid -> menu -> look -> residual_check. Zero live paths.
    old_uninstall = (
        b"def cmd_uninstall() -> int:\n"
        b"    record = json.loads(STATE_FILE.read_bytes())\n"
        b"    STAGE_DIR.mkdir(mode=PRIVATE, exist_ok=True)\n"
        b"    baseline = bridge_record(record, STEP4_LIBS) is not None\n"
        b"    raise AssertionError('legacy')"
    )
    plain = prior.HOST.replace(
        b"import argparse, json, os, re, stat, zipfile", b"import argparse, json, os, re, shutil, stat, zipfile", 1
    )
    plain = plain.replace(old_uninstall, PLAIN_UNINSTALL, 1)
    grid_rendered = prior.render(plain)
    with patch.object(module_guard, "PREVIOUS_GRID", digest(grid_rendered)):
        menu_rendered = module_guard.render(grid_rendered)
    with patch.object(module_guard, "PREVIOUS_MENU", digest(menu_rendered)):
        look_rendered = module_guard.render_look(menu_rendered)
    with patch.object(module_guard, "PREVIOUS_LOOK", digest(look_rendered)):
        return module_guard.render_residual_check(look_rendered)


class ResidualCountCheck(unittest.TestCase):
    def setUp(self):
        self.rendered = residual_host()
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name).resolve()
        self.root.chmod(0o700)
        script = self.root / "synthetic_plain.py"
        script.write_bytes(self.rendered)
        self.api = runpy.run_path(str(script))
        self.pfx = self.root / "pfx"
        self.pfx.mkdir(mode=0o775)
        self.registry = self.pfx / "user.reg"
        self.off = fixture.FRONT + fixture.OFF + fixture.BACK
        self.on = fixture.FRONT + fixture.ON + fixture.BACK
        self.registry.write_bytes(self.off)
        self.registry.chmod(0o664)
        self.api["write_exclusive"](self.api["settings"], b"original-settings")

    def stage_plain(self):
        game, mods = self.api["game"], self.api["mods_dir"]
        (game / "tgwv2_modules").mkdir(mode=0o700)
        (game / "tgwv2_run.marker").write_bytes(b"enable=1\n")
        (game / "version.dll").write_bytes(b"MZ-entry")
        (mods / "V2_TEST").mkdir(mode=0o700)
        (mods / "V2_TEST" / "marker.txt").write_bytes(b"mod")
        self.api["SETTINGS_BACKUP"].write_bytes(b"original-settings")
        self.api["settings"].write_bytes(b"mutated-during-run")
        record = {
            "root": self.api["identity"](game),
            "mods_root": self.api["identity"](mods),
            "stock": self.api["STOCK"],
            "slot_ids": {s: self.api["identity"](game / s) for s in self.api["SLOTS"]},
            "mod_tops": ["V2_TEST"],
            "mod_slot_ids": {"V2_TEST": self.api["identity"](mods / "V2_TEST")},
            "settings": {"sha256": digest(b"original-settings")},
        }
        self.api["STATE_FILE"].write_text(json.dumps(record), encoding="ascii")

    def assert_withdrawn(self, expected_settings: bytes):
        for key in ("STATE_FILE", "STAGE_DIR", "SETTINGS_BACKUP"):
            self.assertFalse(self.api[key].exists())
        for key in ("game", "mods_dir"):
            self.assertEqual(list(self.api[key].iterdir()), [])
        self.assertEqual(self.api["settings"].read_bytes(), expected_settings)

    def test_renderer_pin_refuses_wrong_or_double_render(self):
        with self.assertRaises(ValueError):
            module_guard.render_residual_check(b"not the pinned stager")
        with self.assertRaises(ValueError):
            module_guard.render_residual_check(self.rendered)

    def test_clean_plain_uninstall_and_idempotent_clean_retry(self):
        self.stage_plain()
        out = io.StringIO()
        with redirect_stdout(out):
            self.assertEqual(self.api["main"](["uninstall"]), 0)
        self.assert_withdrawn(b"original-settings")
        self.assertIn("uninstalled cleanly", out.getvalue())
        self.assertIn("EnabledModCount=0", out.getvalue())
        self.assertIn("Player_settings_1.bin restored & verified", out.getvalue())
        self.assertEqual(self.registry.read_bytes(), self.off)

        out2 = io.StringIO()
        with redirect_stdout(out2):
            self.assertEqual(self.api["main"](["uninstall"]), 0)
        self.assertIn("already uninstalled", out2.getvalue())
        self.assertIn("EnabledModCount=0", out2.getvalue())

    def test_dirty_residual_count_fails_closed_and_dirty_retry_fails_closed(self):
        self.stage_plain()
        self.registry.write_bytes(self.on)
        out = io.StringIO()
        with redirect_stdout(out), self.assertRaises(RuntimeError) as ctx:
            self.api["main"](["uninstall"])
        self.assertNotIn("uninstalled cleanly", out.getvalue())
        self.assertIn("FAIL-CLOSED: residual EnabledModCount=1", str(ctx.exception))
        self.assertIn("Player_settings_1.bin restored & verified", str(ctx.exception))
        self.assert_withdrawn(b"original-settings")
        self.assertEqual(self.registry.read_bytes(), self.on)

        out2 = io.StringIO()
        with redirect_stdout(out2), self.assertRaises(RuntimeError) as ctx2:
            self.api["main"](["uninstall"])
        self.assertEqual(out2.getvalue(), "")
        self.assertIn("FAIL-CLOSED: residual EnabledModCount=1", str(ctx2.exception))
        self.assertNotIn("restored", str(ctx2.exception))
        self.assertEqual(self.registry.read_bytes(), self.on)

    def test_copy1_open_dirty_uninstall_never_claims_settings_restored(self):
        self.stage_plain()
        self.registry.write_bytes(self.on)
        with (
            patch.dict(self.api["main"].__globals__, copy1_idle_status=lambda: (False, "Copy 1 busy")),
            self.assertRaises(RuntimeError) as ctx,
        ):
            self.api["main"](["uninstall"])
        self.assertIn("Player_settings_1.bin left untouched (Copy 1 open: Copy 1 busy)", str(ctx.exception))
        self.assertNotIn("restored", str(ctx.exception))
        self.assertIn("FAIL-CLOSED: residual EnabledModCount=1", str(ctx.exception))
        self.assert_withdrawn(b"mutated-during-run")

    def test_missing_malformed_duplicate_and_symlink_registry_fail_closed(self):
        cases = (
            ("missing", lambda: self.registry.unlink()),
            ("malformed", lambda: self.registry.write_bytes(b"not a valid registry\n")),
            ("duplicate_stanza", lambda: self.registry.write_bytes(self.off + b"\n" + fixture.OFF)),
        )
        for label, mutate in cases:
            with self.subTest(case=label):
                if self.registry.is_symlink() or self.registry.exists():
                    self.registry.unlink()
                self.registry.write_bytes(self.off)
                self.registry.chmod(0o664)
                self.stage_plain()
                mutate()
                with self.assertRaises(RuntimeError) as ctx:
                    self.api["main"](["uninstall"])
                self.assertIn("FAIL-CLOSED: Copy 2 Mods registry missing/unreadable/malformed", str(ctx.exception))
                self.assert_withdrawn(b"original-settings")
                with self.assertRaises(RuntimeError) as ctx2:
                    self.api["main"](["uninstall"])
                self.assertIn("FAIL-CLOSED: Copy 2 Mods registry missing/unreadable/malformed", str(ctx2.exception))

        real = self.pfx / "target.reg"
        real.write_bytes(self.off)
        self.registry.unlink()
        self.registry.symlink_to(real)
        with self.assertRaises(RuntimeError) as ctx:
            self.api["main"](["uninstall"])
        self.assertIn("FAIL-CLOSED: Copy 2 Mods registry missing/unreadable/malformed", str(ctx.exception))

    def test_already_uninstalled_refuses_when_copy2_active(self):
        with (
            patch.dict(
                self.api["main"].__globals__,
                ensure_copy2_idle=lambda: (_ for _ in ()).throw(RuntimeError("refused: copy2-game.service is active")),
            ),
            self.assertRaises(RuntimeError) as ctx,
        ):
            self.api["main"](["uninstall"])
        self.assertIn("copy2-game.service is active", str(ctx.exception))


load_tests = registered(ColdVisits, WarningLook, ResidualCountCheck)
