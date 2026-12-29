"""The timed shadow comparison is an exclusive, pinned loader-only job."""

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


def candidate(previous):
    with patch.object(shadow_guard, "PREVIOUS", digest(previous)):
        return shadow_guard.render(previous)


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

    def comparison(self, run=RUN):
        kit = picture.PictureGuard()
        self.addCleanup(kit.doCleanups)
        code = candidate(self.base)
        if run != RUN:
            with patch.object(shadow_guard, "FIRST", digest(code)):
                code = shadow_guard.render_field(code)
        if run == "P254c":
            with patch.object(shadow_guard, "FIELD", digest(code)):
                code = shadow_guard.family(code.decode()).encode()
        with patch.object(picture, "rendered", return_value=code):
            kit.setUp()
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
            with patch.object(shadow_guard, "FIELD", digest(field)):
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
            final = shadow_guard.family(successor.decode()).encode()
            self.assertRaises(ValueError, shadow_guard.render_capture, first)
            self.assertRaises(ValueError, shadow_guard.render_capture, final)
        self.assertIn(shadow_guard.SPEC.encode(), final)

    def test_peer_attribution(self):
        with tempfile.TemporaryDirectory() as folder:
            host = Path(folder)
            sensor = Mock()
            sensor.run.return_value = Mock(returncode=0, stdout=b"51\n", stderr=b"")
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

    def test_full_private_spec_admitted_and_removed(self):
        raw = Path("engine/specs/client_graphics.spec").read_bytes()
        # The two new digests may land before or after this independent guard.
        if b"ssao_ps_md5=" not in raw:
            raw += (
                b"ssao_ps_md5=be8837551a9dc6983cfd61499ce5f934\nshadow_mask_ps_md5=745ef615f9209a72f85853824232591f\n"
            )
        live = raw.replace(b"log_only=1\n", b"log_only=0\n").replace(b"trial_cycle_ms=0\n", b"trial_cycle_ms=60000\n")
        self.assertEqual(digest(live), shadow_guard.SPEC)
        for run in (RUN, "P254b", "P254c"):
            with self.subTest(run=run):
                kit = self.comparison(run)
                (kit.kit.folder / picture.GRAPHICS).write_bytes(live)
                with patch.object(picture, "RUN", run):
                    self.assertEqual(kit.run_cli(kit.reseal()), 0)
                self.assertEqual(kit.api["checks"], ["idle", "off"] * 3)
                kit.api["withdraw"]()
                self.assertFalse(any(kit.api["game"].iterdir()))
                self.assertEqual(kit.api["settings_path"].read_bytes(), b"initial")


load_tests = registered(ShadowGuard)
