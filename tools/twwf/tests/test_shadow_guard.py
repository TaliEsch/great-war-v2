"""The timed shadow comparison is an exclusive, pinned loader-only job."""

import unittest
from pathlib import Path
from unittest.mock import patch

from tools.runner import colour_guard, picture_guard, shadow_guard
from tools.runner.guard_files import digest
from tools.twwf.tests import registered
from tools.twwf.tests import test_colour_guard as colours
from tools.twwf.tests import test_picture_guard as picture

RUN = "P254a"


def candidate(previous):
    with patch.object(shadow_guard, "PREVIOUS", digest(previous)):
        return shadow_guard.render(previous)


class ShadowGuard(unittest.TestCase):
    def setUp(self):
        self.base = picture.rendered(picture.synthetic()).replace(b"P42a|P243c", b"P42a|P243c|P254a|P254b")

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
        # The colour fixture omits loader-only payload parsing. Supply its spec
        # fragment too, so both CLI edits run on the same inert stage.
        original = colour_guard.render

        def combined(previous):
            fragment = b"\n\ndef check_specs(order, payload):\n" + picture_guard.SPECS.encode() + b"\n        pass\n"
            first = candidate(original(previous) + fragment)
            with patch.object(shadow_guard, "FIRST", digest(first)):
                return shadow_guard.render_field(first)

        kit = colours.ColourVisits()
        self.addCleanup(kit.doCleanups)
        with patch.object(colour_guard, "render", combined):
            kit.setUp()
        self.assertEqual(kit.api["PICTURE_RUN"], "P254b")
        for retired in ("P243c", "P254a"):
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

    def test_full_private_spec_admitted_and_removed(self):
        raw = Path("engine/specs/client_graphics.spec").read_bytes()
        # The two new digests may land before or after this independent guard.
        if b"ssao_ps_md5=" not in raw:
            raw += (
                b"ssao_ps_md5=be8837551a9dc6983cfd61499ce5f934\nshadow_mask_ps_md5=745ef615f9209a72f85853824232591f\n"
            )
        live = raw.replace(b"log_only=1\n", b"log_only=0\n").replace(b"trial_cycle_ms=0\n", b"trial_cycle_ms=60000\n")
        self.assertEqual(digest(live), shadow_guard.SPEC)
        for run in (RUN, "P254b"):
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
