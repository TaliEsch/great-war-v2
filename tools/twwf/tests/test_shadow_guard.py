"""The timed shadow comparison is an exclusive, pinned loader-only job."""

import unittest
from pathlib import Path
from unittest.mock import patch

from tools.runner import shadow_guard
from tools.runner.guard_files import digest
from tools.twwf.tests import test_picture_guard as picture

RUN = "P254a"


def candidate(previous):
    with patch.object(shadow_guard, "PREVIOUS", digest(previous)):
        return shadow_guard.render(previous)


class ShadowGuard(unittest.TestCase):
    def setUp(self):
        self.base = picture.rendered(picture.synthetic()).replace(b"P42a|P243c", b"P42a|P243c|P254a")

    def test_exact_predecessor_and_anchors(self):
        self.assertRaises(ValueError, shadow_guard.render, self.base)
        for marker in (b'PICTURE_RUN = "P243c"', b'"trial_cycle_ms": "15000"', b"args.run_id == PICTURE_RUN"):
            self.assertRaises(ValueError, candidate, self.base.replace(marker, b""))
        code = candidate(self.base)
        self.assertIn(shadow_guard.SPEC.encode(), code)
        self.assertIn(b'"trial_cycle_ms": "60000"', code)

    def test_old_clock_retired_job_and_resealed_spec(self):
        kit = picture.PictureGuard()
        self.addCleanup(kit.doCleanups)
        with patch.object(picture, "rendered", return_value=candidate(self.base)):
            kit.setUp()
        kit.configure()
        kit.args[-1] = RUN
        with patch.object(picture, "RUN", RUN):
            self.assertRaises(ValueError, kit.run_cli, kit.reseal())
            spec = kit.kit.folder / picture.GRAPHICS
            spec.write_bytes(spec.read_bytes().replace(b"15000", b"60000"))
            self.assertRaises(ValueError, kit.run_cli, kit.reseal())
        self.assertRaises(ValueError, kit.run_cli, [*kit.args[:-1], "P243c"])
        self.assertFalse(kit.api["STATE_FILE"].exists())

    def test_full_private_spec_admitted_and_removed(self):
        raw = Path("engine/specs/client_graphics.spec").read_bytes()
        # The two new digests may land before or after this independent guard.
        if b"ssao_ps_md5=" not in raw:
            raw += (
                b"ssao_ps_md5=be8837551a9dc6983cfd61499ce5f934\nshadow_mask_ps_md5=745ef615f9209a72f85853824232591f\n"
            )
        live = raw.replace(b"log_only=1\n", b"log_only=0\n").replace(b"trial_cycle_ms=0\n", b"trial_cycle_ms=60000\n")
        self.assertEqual(digest(live), shadow_guard.SPEC)
        kit = picture.PictureGuard()
        self.addCleanup(kit.doCleanups)
        with patch.object(picture, "rendered", return_value=candidate(self.base)):
            kit.setUp()
        kit.configure()
        kit.args[-1] = RUN
        (kit.kit.folder / picture.GRAPHICS).write_bytes(live)
        with patch.object(picture, "RUN", RUN):
            self.assertEqual(kit.run_cli(kit.reseal()), 0)
        self.assertEqual(kit.api["checks"], ["idle", "off"] * 3)
        kit.api["withdraw"]()
        self.assertFalse(any(kit.api["game"].iterdir()))
        self.assertEqual(kit.api["settings_path"].read_bytes(), b"initial")
