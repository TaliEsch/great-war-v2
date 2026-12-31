"""Private camera and contact trials: exercise only the synthetic two-seat loader."""

import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from tools.runner import contact_guard, motion_guard, release_guard, shadow_guard, wayland_guard
from tools.runner.guard_files import digest
from tools.twwf.tests import registered
from tools.twwf.tests import test_picture_guard as picture
from tools.twwf.tests import test_shadow_guard as shadow

RUN = "P271a"
CONTACT = "P281a"


def predecessor():
    template = picture.rendered(picture.synthetic())
    aliases = b"P42a|P243c|P254a|P254b|P254c|P254d|P271a|P271b|P281a|P281b"
    previous = shadow.candidate(template.replace(b"P42a|P243c", aliases))
    with patch.object(shadow_guard, "FIRST", digest(previous)):
        paired = shadow.paired_stage(shadow_guard.render_field(previous))
        # Freeze the historical watcher in the synthetic P271a predecessor.
        return paired.replace(
            release_guard.WATCH.encode(), b"ca2eda8fa26c049b8bcaa04a5ef9cc1242aaa4a0e27aaeb67329ba28f1a6eabe"
        )


def candidate(previous):
    with patch.object(motion_guard, "PREVIOUS", digest(previous)):
        return motion_guard.render(previous)


def contact(previous):
    with patch.object(contact_guard, "PREVIOUS", digest(previous)):
        return contact_guard.render(previous)


class TrialKit(unittest.TestCase):
    def stage(self, code, run):
        self.kit = picture.PictureGuard()
        self.addCleanup(self.kit.doCleanups)
        with patch.object(picture, "rendered", return_value=code):
            self.kit.setUp()
        self.enterContext(patch.object(picture, "RUN", run))
        self.kit.args[-1] = run
        self.kit.configure()
        self.env = self.kit.run_cli.__globals__
        peer = Mock(return_value=(100, 45))
        self.env.update(shadow_peer=peer, copy1_idle_status=lambda: (peer.return_value is None, ""))
        self.path = self.kit.kit.folder / picture.GRAPHICS
        return Path("engine/specs/client_graphics.spec").read_bytes().replace(b"log_only=1\n", b"log_only=0\n")

    def refused(self, args):
        self.assertRaises(ValueError, self.kit.run_cli, args)
        self.assertFalse(any(self.env["game"].iterdir()))
        self.assertFalse(self.env["STATE_FILE"].exists())
        self.assertFalse(self.env["SETTINGS_BACKUP"].exists())

    def check_withdrawal(self):
        self.assertEqual(self.kit.run_cli(self.kit.reseal()), 0)
        self.env["cmd_verify"]()
        peer = self.env["shadow_peer"]
        peer.return_value = (100, 46)
        self.assertRaises(ValueError, self.env["cmd_verify"])
        peer.return_value = (100, 45)
        path = self.env["game"] / self.kit.kit.order[-1]
        path.write_bytes(self.live + b"extra=1\n")
        self.assertRaises(ValueError, self.env["cmd_verify"])
        path.write_bytes(self.live)
        self.env["cmd_verify"]()
        peer.return_value = None
        self.env["withdraw"]()
        self.assertFalse(any(self.env["game"].iterdir()))
        self.assertEqual(self.env["settings_path"].read_bytes(), b"initial")


class MotionGuard(TrialKit):
    def setUp(self):
        self.base = predecessor()
        inert = self.stage(candidate(self.base), RUN)
        self.live = inert.replace(b"mv_proof=0\n", b"mv_proof=1\n")
        self.assertEqual(digest(self.live), motion_guard.SPEC)
        self.path.write_bytes(self.live)

    def test_exact_predecessor_and_unique_anchors(self):
        self.assertRaises(ValueError, motion_guard.render, self.base)
        for marker in (
            shadow_guard.SPEC.encode(),
            b'"trial_cycle_ms": "60000"}',
            b'PICTURE_RUNS = tuple("P254" + letter for letter in "cdefghijklmnopqrstuvwxyz")',
            b'require(args.run_id not in ("P243c", "P254a", "P254b"))',
            b"ca2eda8fa26c049b8bcaa04a5ef9cc1242aaa4a0e27aaeb67329ba28f1a6eabe",
            b"1baf02cf148d47fd6c42867dcef2cb040d1542ef0174fe58ddc0fa8ea02ad6ac",
        ):
            with self.subTest(marker=marker):
                self.assertRaises(ValueError, candidate, self.base.replace(marker, b""))
                self.assertRaises(ValueError, candidate, self.base + marker)
        code = candidate(self.base)
        for pin in (motion_guard.READER, motion_guard.WATCH, motion_guard.SPEC):
            self.assertEqual(code.count(pin.encode()), 1)

    def test_no_clock_key_old_layout_or_resealed_extras(self):
        for raw in (
            shadow.ShadowGuard().live_spec(),
            self.live.replace(b"trial_cycle_ms=0", b"trial_cycle_ms=60000"),
            self.live.replace(b"trial_toggle_vk=0x0", b"trial_toggle_vk=0x1"),
            self.live.replace(b"mv_proof=1", b"mv_proof=0"),
            self.live + b"extra=1\n",
        ):
            self.path.write_bytes(raw)
            self.refused(self.kit.reseal())

    def test_no_alias_unpinned_or_mod_route(self):
        self.refused(self.kit.args)
        for run in ("P243c", "P254a", "P254d", "P271b"):
            args = [*self.kit.args[:-1], run]
            self.refused(args)
            self.refused([*args, picture.PIN, self.kit.kit.approval])
        self.refused([*self.kit.reseal(), "--mod", "extra.zip"])

    def test_readback_checks_peer_and_bytes_then_idle_withdrawal(self):
        self.check_withdrawal()


class ContactGuard(TrialKit):
    def setUp(self):
        self.base = candidate(predecessor())
        self.initial = self.stage(contact(self.base), CONTACT)
        self.live = self.initial.replace(b"trial_cycle_ms=0\n", b"trial_cycle_ms=60000\n")
        self.assertEqual(digest(self.live), contact_guard.SPEC)
        self.path.write_bytes(self.live)

    def test_motion_predecessor_and_unique_anchors(self):
        self.assertRaises(ValueError, contact_guard.render, self.base)
        for marker in (
            motion_guard.SPEC.encode(),
            b'"trial_cycle_ms": "0", "mv_proof": "1"}',
            b'PICTURE_RUNS = ("P271a",)',
            b'require(not args.run_id.startswith("P271") or args.run_id in PICTURE_RUNS)',
        ):
            with self.subTest(marker=marker):
                self.assertRaises(ValueError, contact, self.base.replace(marker, b""))
                self.assertRaises(ValueError, contact, self.base + marker)

    def test_no_other_trial_or_unpinned_run(self):
        self.refused(self.kit.args)
        for run in ("P254d", RUN, "P271b", "P281b"):
            args = [*self.kit.args[:-1], run]
            self.refused(args)
            self.refused([*args, picture.PIN, self.kit.kit.approval])
        for raw in (
            self.initial,
            self.initial.replace(b"mv_proof=0", b"mv_proof=1"),
            self.live.replace(b"60000", b"30000"),
            self.live.replace(b"trial_toggle_vk=0x0", b"trial_toggle_vk=0x1"),
            self.live.replace(b"mv_proof=0", b"mv_proof=1"),
            self.live + b"extra=1\n",
        ):
            self.path.write_bytes(raw)
            self.refused(self.kit.reseal())

    def test_contact_peer_and_bytes_then_idle_withdrawal(self):
        self.check_withdrawal()


def strength(previous):
    with patch.object(contact_guard, "PAIRED", digest(previous)):
        return contact_guard.strength(previous)


class StrengthGuard(TrialKit):
    def setUp(self):
        raw = contact(candidate(predecessor()))
        with patch.object(wayland_guard, "PREVIOUS", digest(raw)):
            self.base = wayland_guard.render(raw)
        self.initial = self.stage(strength(self.base), "P281b")
        self.live = self.initial.replace(b"trial_cycle_ms=0\n", b"trial_cycle_ms=30000\n")
        self.assertEqual(digest(self.live), contact_guard.STRENGTH_SPEC)
        self.path.write_bytes(self.live)

    def test_paired_predecessor_and_unique_anchors(self):
        self.assertRaises(ValueError, contact_guard.strength, self.base)
        for marker in (
            contact_guard.SPEC.encode(),
            b'"trial_cycle_ms": "60000", "mv_proof": "0"}',
            b'PICTURE_RUNS = ("P281a",)',
        ):
            with self.subTest(marker=marker):
                self.assertRaises(ValueError, strength, self.base.replace(marker, b""))
                self.assertRaises(ValueError, strength, self.base + marker)

    def test_spent_pin_and_wrong_cadence(self):
        self.refused(self.kit.args)
        old = [*self.kit.args[:-1], CONTACT]
        self.refused(old)
        self.refused([*old, picture.PIN, self.kit.kit.approval])
        for raw in (
            self.initial,
            self.live.replace(b"30000", b"60000"),
            self.live.replace(b"mv_proof=0", b"mv_proof=1"),
        ):
            self.path.write_bytes(raw)
            self.refused(self.kit.reseal())

    def test_strength_peer_and_bytes_then_idle_withdrawal(self):
        self.check_withdrawal()


class WaylandGuard(unittest.TestCase):
    def test_pinned_watcher_only(self):
        code = candidate(predecessor())
        self.assertRaises(ValueError, wayland_guard.render, code)
        with patch.object(wayland_guard, "PREVIOUS", digest(code)):
            updated = wayland_guard.render(code)
            self.assertEqual(updated.replace(release_guard.WATCH.encode(), motion_guard.WATCH.encode()), code)
            self.assertEqual(updated.count(release_guard.WATCH.encode()), 1)
            self.assertRaises(ValueError, wayland_guard.render, updated)
        for copies in (0, 2):
            bad = code.replace(motion_guard.WATCH.encode(), motion_guard.WATCH.encode() * copies)
            with patch.object(wayland_guard, "PREVIOUS", digest(bad)):
                self.assertRaises(ValueError, wayland_guard.render, bad)

    def test_repeat_retains_the_motion_spec_but_not_the_spent_name(self):
        code = candidate(predecessor())
        self.assertRaises(ValueError, wayland_guard.repeat, code)
        with patch.object(wayland_guard, "MOTION", digest(code)):
            rebound = wayland_guard.repeat(code)
            self.assertRaises(ValueError, wayland_guard.repeat, rebound)
            self.assertEqual(rebound.count(b'PICTURE_RUNS = ("P271b",)'), 1)
            self.assertEqual(rebound.count(release_guard.WATCH.encode()), 1)
            old = rebound.replace(b'PICTURE_RUNS = ("P271b",)', b'PICTURE_RUNS = ("P271a",)')
            self.assertEqual(old.replace(release_guard.WATCH.encode(), motion_guard.WATCH.encode()), code)


load_tests = registered(MotionGuard, ContactGuard, StrengthGuard, WaylandGuard)
