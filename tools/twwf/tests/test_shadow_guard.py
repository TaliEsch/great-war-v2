"""The timed shadow comparison is an exclusive, pinned loader-only job."""

import json
import os
import re
import runpy
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from tools.runner import colour_guard, picture_guard, shadow_guard, shadow_peer
from tools.runner.guard_files import digest, require
from tools.twwf.tests import registered
from tools.twwf.tests import test_colour_guard as colours
from tools.twwf.tests import test_picture_guard as picture

RUN = "P254a"
# Exact historic engine/specs/client_graphics.spec from master commit cf1cd5bf
# (1682 bytes, sha256 2f583c1892a79e9caecdbfff1ff26555191dce581804ede9ee40fa397190d6c7).
# Pinned here as a private-test-source fixture so historic P254 shadow_guard.SPEC
# (58712da0...) remains locked independently of newer Drop 3B client_graphics.spec updates.
HISTORIC_P254_SPEC_BYTES = 1682
HISTORIC_P254_SPEC_SHA256 = "2f583c1892a79e9caecdbfff1ff26555191dce581804ede9ee40fa397190d6c7"
HISTORIC_P254_SPEC = b"""\
schema=1
build=17044257
image_size=0x4c29000
log_only=1
trial_toggle_vk=0x0
trial_cycle_ms=0
h01_init_rva=0x0105deb0
h01_init_patch_len=5
h01_init_prologue=48895c241044894c2420448944241848
h02_resize_rva=0x01078190
h02_resize_patch_len=5
h02_resize_prologue=44894c24204489442418895424105553
h03_begin_frame_rva=0x01042ca0
h03_begin_frame_patch_len=5
h03_begin_frame_prologue=48895c2410574883ec40488b014c8d44
h03b_end_frame_rva=0x010540f0
h03b_end_frame_patch_len=6
h03b_end_frame_prologue=40534883ec20488bd9e8d2fcffff488b
h05_perframe_cb_rva=0x01086270
h05_perframe_cb_patch_len=5
h05_perframe_cb_prologue=48895c2408574883ec20488b0db79fb7
h07_apply_pso_rva=0x00e5bf40
h07_apply_pso_patch_len=6
h07_apply_pso_prologue=40534883ec30488b8198020000488bd9
h15_page_flip_rva=0x0106e320
h15_page_flip_patch_len=5
h15_page_flip_prologue=48895c2408574883ec30488b014c8d44
g_dx12_context_rva=0x03c001f0
g_perframe_cb_rva=0x03c001f8
g_sampler_handles_rva=0x03c00730
g_sampler_table_rva=0x03953940
g_device_rva=0x03c01810
g_cmd_queue_rva=0x03c01968
g_frame_index_rva=0x03c01960
g_main_cmd_lists_rva=0x03c01988
g_rt_hdr_rva=0x03c01630
g_rt_normal_rva=0x03c015f8
off_rt_resource=0xa0
off_rt_format=0x144
off_rt_state=0x15c
off_ctx_pso_dirty=0x1
off_ctx_pso_ps=0x20
off_ctx_sampler_dev=0x12d8
off_ctx_sampler_cpu=0x1300
off_ctx_sampler_gpu=0x1308
off_cb_ambient=0x20
off_cb_light0_diff=0x40
off_cb_sph_all=0x60
off_cb_sph_fill=0x120
off_cb_day_night=0x200
off_cb_wet_params=0x370
off_cb_dirty=0x398
tonemap_ps_md5=a089802e1e02fe8a76687a208d434e10
tempchromaluma_ps_md5=319b4a494e2afb8cff8805ad8865e4c6
ssao_ps_md5=be8837551a9dc6983cfd61499ce5f934
shadow_mask_ps_md5=745ef615f9209a72f85853824232591f
"""


def candidate(previous):
    with patch.object(shadow_guard, "PREVIOUS", digest(previous)):
        return shadow_guard.render(previous)


def paired_stage(previous):
    # Model the real predecessor's settings journal and copy status rather than
    # the single-seat picture fixture's unconditional restore on withdrawal.
    source = previous.decode().replace(
        "    picture_idle(run_id)\n    if bridge_pin_sha is None:",
        """    ensure_copy2_idle()
    game, mods_dir = verify_copy2_targets()
    before_stock = check_stock_inventory(game, expect_installed=False)
    picture_idle(run_id)
    if bridge_pin_sha is None:""",
    )
    source = source.replace("    c1_idle = True", "    c1_idle, _ = copy1_idle_status()")
    source = source.replace(
        "    if c1_idle: restore()", '    if c1_idle:\n        restored_sha = restore_settings(record["settings"])'
    )
    source = source.replace("    STATE_FILE.unlink()\n    SETTINGS_BACKUP.unlink()", "    STATE_FILE.unlink()")
    source = source.replace(
        "    settings_meta = backup_settings()",
        """    backup_settings()
    raw = settings_path.read_bytes()
    settings_meta = dict(path=str(settings_path), backup=str(SETTINGS_BACKUP), size=len(raw), sha256=digest(raw))""",
    )
    source = source.replace(
        "record = dict(files=staged_loader", "record = dict(settings=settings_meta, files=staged_loader"
    )
    source += """
import runpy, subprocess
HOST = ROOT
def ensure_copy2_idle(): pass
def verify_copy2_targets(): return game, mods_dir
def verify_settings_path(): return settings_path
def restore_settings(meta):
    restore()
    SETTINGS_BACKUP.unlink()
    return meta["sha256"]
"""
    data = source.encode()
    with patch.object(shadow_guard, "FIELD", digest(data)):
        return shadow_guard.render_capture(data)


class ShadowGuard(unittest.TestCase):
    def setUp(self):
        self.base = picture.rendered(picture.synthetic()).replace(b"P42a|P243c", b"P42a|P243c|P254a|P254b|P254c")

    def test_exact_predecessor_and_anchors(self):
        self.assertRaises(ValueError, shadow_guard.render, self.base)
        for marker in (b'PICTURE_RUN = "P243c"', b'"trial_cycle_ms": "15000"', b"args.run_id == PICTURE_RUN"):
            self.assertRaises(ValueError, candidate, self.base.replace(marker, b""))
        code = candidate(self.base)
        self.assertIn(shadow_guard.SPEC.encode(), code)
        self.assertIn(b'"trial_cycle_ms": "60000"', code)

    def comparison(self, run=RUN, *, bridge=False):
        kit = picture.PictureGuard()
        self.addCleanup(kit.doCleanups)
        code = candidate(self.base)
        if run != RUN:
            with patch.object(shadow_guard, "FIRST", digest(code)):
                code = shadow_guard.render_field(code)
        if run == "P254c":
            code = paired_stage(code)
        with patch.object(picture, "rendered", return_value=code):
            kit.setUp()
        if run == "P254c":
            env = kit.run_cli.__globals__
            env["shadow_peer"] = Mock(side_effect=env["grid_idle"])
        if not bridge:
            kit.configure()
        kit.args[-1] = run
        return kit

    def test_old_clock_retired_job_and_resealed_spec(self):
        kit = self.comparison()
        with patch.object(picture, "RUN", RUN):
            self.assertRaises(ValueError, kit.run_cli, kit.reseal())
            spec = kit.kit.folder / picture.GRAPHICS
            spec.write_bytes(spec.read_bytes().replace(b"15000", b"60000"))
            self.assertRaises(ValueError, kit.run_cli, kit.reseal())
        self.assertRaises(ValueError, kit.run_cli, [*kit.args[:-1], "P243c"])
        self.assertFalse(kit.api["STATE_FILE"].exists())

    def test_followup_keeps_colour_visits_separate(self):
        for run, retired in (("P254b", ("P243c", "P254a")), ("P254c", ("P243c", "P254a", "P254b"))):
            with self.subTest(run=run):
                self.check_colour_visits(run, retired)

    def check_colour_visits(self, run, spent):
        # The colour fixture omits loader-only payload parsing. Supply its spec
        # fragment too, so both CLI edits run on the same inert stage.
        original = colour_guard.render

        def combined(previous):
            fragment = b"\n\ndef check_specs(order, payload):\n" + picture_guard.SPECS.encode() + b"\n        pass\n"
            fragment += b"\ndef check_pin(run, approved):\n    require(run != PICTURE_RUN or approved is not None)\n"
            first = candidate(original(previous) + fragment)
            with patch.object(shadow_guard, "FIRST", digest(first)):
                field = shadow_guard.render_field(first)
            if run == "P254b":
                return field
            return shadow_guard.family(field.decode()).encode()

        kit = colours.ColourVisits()
        self.addCleanup(kit.doCleanups)
        with patch.object(colour_guard, "render", combined):
            kit.setUp()
        if run == "P254b":
            self.assertEqual(kit.api["PICTURE_RUN"], run)
        else:
            self.assertIn(run, kit.api["PICTURE_RUNS"])
            self.assertNotIn("P254b", kit.api["PICTURE_RUNS"])
        for retired in spent:
            args = ["install", "--run-id", retired, "--bundle", str(kit.root), "--loader-only"]
            self.assertRaises(ValueError, kit.main, args)
            self.assertRaises(ValueError, kit.main, [*args, picture.PIN, "a" * 64])
            kit.stager.stock()
        self.assertEqual(kit.main(kit.args), 0)
        self.assertEqual(kit.option.read_bytes(), b"DX12\n")
        for number in (1, 2, 3):
            self.assertEqual(kit.main(kit.record(number)), 0)
        self.assertEqual(kit.main(["uninstall"]), 0)
        kit.stager.stock()

    def test_field_requires_exact_used_stage(self):
        first = candidate(self.base)
        self.assertRaises(ValueError, shadow_guard.render_field, first)
        with patch.object(shadow_guard, "FIRST", digest(first)):
            successor = shadow_guard.render_field(first)
        self.assertIn(shadow_guard.SPEC.encode(), successor)
        self.assertIn(b'"trial_cycle_ms": "60000"', successor)
        self.assertRaises(ValueError, shadow_guard.render_field, successor)
        self.assertRaises(ValueError, shadow_guard.render_capture, successor)
        with patch.object(shadow_guard, "FIELD", digest(successor)):
            self.assertRaises(ValueError, shadow_guard.render_capture, successor)
            final = paired_stage(successor)
            self.assertRaises(ValueError, shadow_guard.render_capture, first)
            self.assertRaises(ValueError, shadow_guard.render_capture, final)
        self.assertIn(shadow_guard.SPEC.encode(), final)

    def test_peer_attribution(self):
        with tempfile.TemporaryDirectory() as folder:
            host = Path(folder)
            sensor = Mock()
            service = Mock(returncode=3, stdout="inactive", stderr="")
            server = Mock(returncode=0, stdout=b"51\n", stderr=b"")
            sensor.run.side_effect = lambda args, **_: service if args[-1] == "copy2-watch.service" else server
            namespace = host / "51/ns/net"
            namespace.parent.mkdir(parents=True)
            namespace.touch()
            peer = (123, 5, 6, 220, 230, namespace.stat().st_ino)
            sample = Mock(return_value=(peer, (), (123,)))
            witness = Mock(return_value="P1a")
            watch = {"game_state": Mock(return_value="closed"), "sample": sample, "P": {"permit": witness}}
            script = host / "shadow.py"
            script.write_text(shadow_peer.PEER)
            idle = Mock()
            api = runpy.run_path(
                str(script),
                init_globals={
                    "HOST": host,
                    "os": os,
                    "re": re,
                    "Path": lambda _: host,
                    "require": require,
                    "subprocess": sensor,
                    "grid_idle": idle,
                },
            )
            read = api["shadow_sample"]
            self.assertEqual(read(watch), (peer, "P1a", b"51\n"))
            witness.assert_called_once_with(host, "1")
            for state in ("activating", "deactivating", "active"):
                service.stdout = state
                self.assertRaises(ValueError, read, watch)
            service.stdout = "inactive"
            for bad in (
                (peer, (4,), (123,)),
                (peer, (), (124,)),
                (peer, (), (123, 124)),
                (None, (), (123,)),
                ((*peer[:-1], 0), (), (123,)),
            ):
                sample.return_value = bad
                self.assertRaises(ValueError, read, watch)
            sample.return_value = None, (), ()
            self.assertIsNone(read(watch))
            idle.assert_called_once_with()
            watch["game_state"].return_value = "draining"
            self.assertRaises(ValueError, read, watch)

    def test_peer_pins(self):
        kit = self.comparison("P254c")
        read = kit.api["shadow_peer"]
        env = read.__globals__
        host = env["HOST"]
        loader, sample = Mock(), Mock(return_value=None)
        env.update(runpy=loader, shadow_sample=sample)
        for name in ("second_watch.py", "progress.py"):
            (host / name).write_bytes((Path("tools/runner") / name).read_bytes())
        for name in ("second_watch.py", "progress.py"):
            source = host / name
            raw = source.read_bytes()
            source.write_bytes(raw + b" ")
            self.assertRaises(ValueError, read)
            loader.run_path.assert_not_called()
            source.write_bytes(raw)
        self.assertIsNone(read())
        loader.run_path.assert_called_once_with(str(host / "second_watch.py"))
        sample.side_effect = [None, ((123,), "P1a", b"11")]
        self.assertRaises(ValueError, read)

    def test_bridge_still_restores_in_idle(self):
        kit = self.comparison("P254c", bridge=True)
        env = kit.run_cli.__globals__
        args = [*kit.args[:-1], picture.baseline.RUN, "--bridge-pin-sha256", kit.kit.approval]
        idle = Mock(return_value=(False, "busy"))
        env.update(copy1_idle_status=idle, restore_settings=Mock(wraps=env["restore_settings"]))
        self.assertRaises(ValueError, kit.run_cli, args)
        idle.return_value = True, ""
        self.assertEqual(kit.run_cli(args), 0)
        idle.return_value = False, "busy"
        self.assertRaises(ValueError, env["cmd_verify"])
        idle.return_value = True, ""
        env["settings_path"].write_bytes(b"changed")
        env["withdraw"]()
        env["restore_settings"].assert_called_once()
        env["shadow_peer"].assert_not_called()
        self.assertEqual(env["settings_path"].read_bytes(), b"initial")

    def install_paired(self):
        kit = self.comparison("P254c")
        env = kit.run_cli.__globals__
        peer = Mock(return_value=(100, 45))
        env.update(shadow_peer=peer, copy1_idle_status=lambda: (peer.return_value is None, ""))
        (kit.kit.folder / picture.GRAPHICS).write_bytes(self.live_spec())
        with patch.object(picture, "RUN", "P254c"):
            self.assertEqual(kit.run_cli(kit.reseal()), 0)
        env["cmd_verify"]()
        return env

    def test_paired_drift_and_idle_withdrawal(self):
        env = self.install_paired()
        peer = env["shadow_peer"]
        peer.return_value = (100, 46)
        self.assertRaises(ValueError, env["cmd_verify"])
        peer.return_value = (100, 45)
        env["settings_path"].write_bytes(b"player")
        self.assertRaises(ValueError, env["cmd_verify"])
        self.assertRaises(ValueError, env["withdraw"])
        self.assertTrue((env["game"] / env["ENTRY"]).exists())
        self.assertTrue(env["SETTINGS_BACKUP"].exists())
        peer.return_value = None
        env["withdraw"]()
        self.assertEqual(env["settings_path"].read_bytes(), b"player")
        self.assertEqual(env["SETTINGS_BACKUP"].with_suffix(".P254c").read_bytes(), b"initial")

    def test_recover_interruption_at_backup_retirement(self):
        for live in (b"initial", b"other"):
            with self.subTest(live=live):
                env = self.install_paired()
                env["shadow_peer"].return_value = None
                env["settings_path"].write_bytes(live)
                record = json.loads(env["STATE_FILE"].read_bytes())
                finish = env["shadow_finish"]

                def interrupted(record, finish=finish):
                    finish(record)
                    raise InterruptedError

                with patch.dict(env, shadow_finish=interrupted):
                    self.assertRaises(InterruptedError, env["withdraw"])
                self.assertFalse(env["SETTINGS_BACKUP"].exists())
                target = env["SETTINGS_BACKUP"].with_suffix(".P254c")
                evidence = target if live != b"initial" else env["settings_path"]
                self.assertEqual(evidence.read_bytes(), b"initial")
                evidence.write_bytes(b"bad")
                self.assertRaises(ValueError, finish, record)
                evidence.write_bytes(b"initial")
                env["withdraw"]()
                self.assertEqual(env["settings_path"].read_bytes(), live)
                self.assertEqual(target.exists(), live != b"initial")
                self.assertFalse(env["STATE_FILE"].exists())

    @staticmethod
    def _to_live_spec(raw):
        return raw.replace(b"log_only=1\n", b"log_only=0\n").replace(b"trial_cycle_ms=0\n", b"trial_cycle_ms=60000\n")

    def live_spec(self):
        self.assertEqual(len(HISTORIC_P254_SPEC), HISTORIC_P254_SPEC_BYTES)
        self.assertEqual(digest(HISTORIC_P254_SPEC), HISTORIC_P254_SPEC_SHA256)
        live = self._to_live_spec(HISTORIC_P254_SPEC)
        self.assertEqual(digest(live), shadow_guard.SPEC)
        return live

    def test_full_private_spec_admitted_and_removed(self):
        live = self.live_spec()
        for run in (RUN, "P254b", "P254c"):
            with self.subTest(run=run):
                kit = self.comparison(run)
                (kit.kit.folder / picture.GRAPHICS).write_bytes(live)
                with patch.object(picture, "RUN", run):
                    self.assertEqual(kit.run_cli(kit.reseal()), 0)
                checks = ["idle", "off"] * 3
                if run == "P254c":
                    checks = ["idle", *checks[:4], "idle", "idle", *checks[4:]]
                self.assertEqual(kit.api["checks"], checks)
                kit.api["withdraw"]()
                self.assertFalse(any(kit.api["game"].iterdir()))
                self.assertEqual(kit.api["settings_path"].read_bytes(), b"initial")

    def test_current_drop3b_spec_refused_before_writes(self):
        transformed = self._to_live_spec(Path("engine/specs/client_graphics.spec").read_bytes())
        self.assertNotEqual(digest(transformed), shadow_guard.SPEC)
        for run in (RUN, "P254b", "P254c"):
            with self.subTest(run=run):
                kit = self.comparison(run)
                (kit.kit.folder / picture.GRAPHICS).write_bytes(transformed)
                with patch.object(picture, "RUN", run):
                    self.assertRaises(ValueError, kit.run_cli, kit.reseal())
                self.assertFalse(any(kit.api["game"].iterdir()))
                self.assertFalse(kit.api["STATE_FILE"].exists())
                backup = kit.api.get("SETTINGS_BACKUP")
                if backup is not None:
                    self.assertFalse(backup.exists())
                self.assertEqual(kit.api["settings_path"].read_bytes(), b"initial")


load_tests = registered(ShadowGuard)
