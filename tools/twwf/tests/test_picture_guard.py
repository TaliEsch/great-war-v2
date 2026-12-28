"""Exercise the one-run, no-mod graphics pin and publication with inert files only."""

import json
import runpy
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.runner import picture_guard
from tools.runner.guard_files import digest
from tools.twwf.tests import registered
from tools.twwf.tests import test_bridge_baseline as baseline
from tools.twwf.tests import test_bridge_guard as host

RUN = "P243a"
GRAPHICS = "client_graphics.spec"
LIB = "TGWV2_ClientGraphics.dll"
PIN = "--graphics-pin-sha256"


def synthetic():
    # Use the same temporary, single-process loader harness as the bridge transaction.
    base = host.render(host.TEMPLATE).replace(
        b"    args = parser.parse_args(argv)",
        b"""    ins.add_argument('--run-id')
    for opt in ('--mod', '--mod-sha256', '--grid-pin-sha256', '--module-pin-sha256'): ins.add_argument(opt)
    args = parser.parse_args(argv)""",
    )
    base = base.replace(b"        args.mod_sha256 = None\n", b"").replace(
        b"args.bundle, RUN,", b"args.bundle, args.run_id,"
    )
    return (
        b"""checks = []
def grid_idle(): checks.append('idle')
def grid_off(): checks.append('off')
"""
        + base
    )


def rendered(base):
    with patch.object(picture_guard, "PREVIOUS", digest(base)):
        return picture_guard.render(base)


class PictureGuard(unittest.TestCase):
    def setUp(self):
        kit = baseline.BridgeBaseline()
        kit.setUp()
        self.addCleanup(kit.doCleanups)
        self.kit = kit
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        script = Path(temp.name).resolve() / "host.py"
        script.write_bytes(rendered(synthetic()))
        self.api = runpy.run_path(str(script))
        self.api["settings_path"].write_bytes(b"initial")
        self.run_cli = self.api["main"]
        self.args = ["install", "--loader-only", "--bundle", str(kit.root), "--run-id", RUN]

    def configure(self):
        kit = self.kit
        (kit.folder / "client_bridge.spec").unlink()
        kit.order = (*kit.order[:-1], f"{baseline.MODS}/{LIB}", f"{baseline.MODS}/{GRAPHICS}")
        host_header = Path("engine/specs/client_host.spec").read_bytes().splitlines(keepends=True)[:5]
        for name, raw in (
            (LIB, b"MZ-inert-light"),
            (GRAPHICS, b"schema=1\nbuild=17044257\n" + host_header[-1] + b"log_only=0\ntrial_toggle_vk=0x91\n"),
            (
                "client_host.spec",
                b"".join(host_header)
                + b"log_only=0\nenable_bridge=0\nenable_held_ground=0\nenable_scars=0\nenable_graphics=1\n",
            ),
        ):
            path = kit.folder / name
            path.write_bytes(raw)
            path.chmod(0o600)
        self.reseal()

    def reseal(self):
        self.kit.seal()
        self.kit.seal(self.kit.pin.read_bytes().replace(baseline.RUN.encode(), RUN.encode(), 1))
        return [*self.args, PIN, self.kit.approval]

    def test_anchors_and_predecessor(self):
        original = synthetic()
        anchor = b"def bridge_order(server):"
        self.assertRaises(ValueError, picture_guard.render, original)
        self.assertRaises(ValueError, rendered, original + anchor)
        self.assertRaises(ValueError, rendered, original.replace(anchor, b""))

    def test_requires_explicit_trial_and_unchanged_bridge(self):
        other = [*self.args[:-1], baseline.RUN]
        legacy = ["--bridge-pin-sha256", self.kit.approval]
        for args in (
            self.args,
            [*self.args, *legacy],
            [*other, PIN, self.kit.approval],
            [*self.args, PIN, self.kit.approval],
        ):
            self.assertRaises(ValueError, self.run_cli, args)
        self.assertEqual(self.api["checks"], ["idle", "off"])
        self.api["checks"].clear()
        self.assertEqual(self.run_cli([*other, *legacy]), 0)
        self.api["withdraw"]()
        self.assertFalse(self.api["checks"])

    def test_no_combination_with_other_modes(self):
        self.configure()
        args = [*self.args, PIN, self.kit.approval]
        self.assertRaises(ValueError, self.run_cli, [args[0], *args[2:]])
        for opt in ("--bridge-pin-sha256", "--grid-pin-sha256", "--module-pin-sha256", "--mod", "--mod-sha256"):
            self.assertRaises(ValueError, self.run_cli, [*args, opt, self.kit.approval])
        self.assertRaises(ValueError, self.run_cli, [*self.args, PIN, "0" * 64])
        self.assertFalse(self.api["STATE_FILE"].exists())

    def test_resealed_modes_and_extra_file(self):
        self.configure()
        for name, before, after in (
            ("client_host.spec", b"graphics=1", b"graphics=0"),
            ("client_host.spec", b"bridge=0", b"bridge=1"),
            ("client_host.spec", b"held_ground=0", b"held_ground=1"),
            ("client_host.spec", b"scars=0", b"scars=1"),
            (GRAPHICS, b"0x91", b"0x90"),
            (GRAPHICS, b"log_only=0", b"log_only=1"),
            (GRAPHICS, b"schema=1", b"schema=1\nenable_extra=1"),
            ("bridge.spec", b"log_only=1", b"log_only=0"),
            ("step2.maps", b"\n", b"\nnot-neutral\n"),
        ):
            path = self.kit.folder / name
            raw = path.read_bytes()
            self.assertIn(before, raw)
            path.write_bytes(raw.replace(before, after))
            with self.subTest(name=name, after=after):
                self.assertRaises(ValueError, self.run_cli, self.reseal())
            path.write_bytes(raw)
        (self.kit.folder / "shaders").mkdir()
        self.assertRaises(ValueError, self.run_cli, self.reseal())
        self.assertFalse(self.api["SETTINGS_BACKUP"].exists())

    def test_staged_and_verified_withdraw_with_logs(self):
        self.configure()
        api = self.api
        self.assertEqual(self.run_cli(self.reseal()), 0)
        self.assertEqual(api["checks"], ["idle", "off"] * 3)
        record = json.loads(api["STATE_FILE"].read_bytes())
        self.assertEqual(set(record["files"]), {*self.kit.order, api["MARKER"]})
        with patch.dict(self.run_cli.__globals__, grid_off=refuse):
            self.assertRaisesRegex(ValueError, "mods", api["cmd_verify"])
        log = Path(record["log_dir"]) / "receipt"
        log.write_bytes(b"proof")
        self.assertRaises(ValueError, api["cmd_verify"])
        api["withdraw"]()
        self.assertFalse(any(api["game"].iterdir()))
        self.assertEqual(log.read_bytes(), b"proof")
        self.assertEqual(api["settings_path"].read_bytes(), b"initial")
        self.assertRaises(ValueError, self.run_cli, self.reseal())

    def test_enabled_before_admission_or_before_entry(self):
        self.configure()
        api = self.api
        args = self.reseal()
        with patch.dict(self.run_cli.__globals__, grid_off=refuse):
            self.assertRaisesRegex(ValueError, "mods", self.run_cli, args)
        self.assertFalse(api["SETTINGS_BACKUP"].exists())

        def changed():
            if api["STATE_FILE"].exists():
                refuse()

        with patch.dict(self.run_cli.__globals__, grid_off=changed):
            self.assertRaisesRegex(ValueError, "mods", self.run_cli, args)
        self.assertFalse((api["game"] / api["ENTRY"]).exists())
        api["withdraw"]()
        self.assertFalse(api["STATE_FILE"].exists())


def refuse():
    raise ValueError("mods enabled")


load_tests = registered(PictureGuard)
