"""Exercise room and receipt checks without private data or a running editor."""

import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import call, patch

from tools.maps import isolate, mapio
from tools.maps.mapformat import identity, prepare, reopen
from tools.twwf.tests import registered


def local(path, data=b"fixture"):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    path.write_bytes(data)
    path.chmod(0o600)
    return path


class Room(unittest.TestCase):
    def setUp(self):
        tmp = self.enterContext(tempfile.TemporaryDirectory())
        self.base = Path(tmp).resolve()
        self.work = self.base / "work"
        self.work.mkdir(mode=0o700)
        self.sample = self.base / "game"
        self.sample.mkdir(mode=0o700)
        self.enterContext(patch.object(isolate, "DATA", self.sample / "Data"))
        self.recipe_root = mapio.ROOT
        self.enterContext(patch.object(mapio, "ROOT", self.base))

    def test_provision(self):
        source = self.base / "source"
        source.mkdir(mode=0o700)
        for name in ("x", "proton", "game"):
            (source / name).mkdir(mode=0o700)
        for name in prepare.PARTS:
            local(source / "game" / name)
        local(source / "prefix/old")
        local(source / "game/Data/part")
        data = local(isolate.DATA / "part")
        self.enterContext(patch.object(isolate, "NAMES", {"part"}))
        binaries = self.enterContext(patch.object(isolate, "binaries"))
        prepare.provision(source, self.work)
        self.assertEqual(binaries.call_args_list, [call(source), call(self.work)])
        self.assertTrue(data.samefile(self.work / "game/Data/part"))
        self.assertFalse((self.work / "prefix/old").exists())
        self.assertFalse((source / "game" / isolate.EDITOR).samefile(self.work / "game" / isolate.EDITOR))
        with self.assertRaisesRegex(ValueError, "fresh scratch"):
            prepare.provision(source, self.work)

    def stage(self):
        pin = identity(b"fixture")["sha256"]
        self.enterContext(patch.object(reopen, "PINS", dict.fromkeys(reopen.PINS, pin)))
        self.enterContext(patch.object(reopen, "MOVE", identity(b"moved")["sha256"]))
        folder = self.sample / "SampleMods/SkirmishTestMap/Data/Art/Maps"
        for suffix in reopen.PINS:
            sub = "ServerObjects" if suffix.endswith(".sob") else "" if suffix == ".ted" else "Passability"
            local(folder / sub / (reopen.STEM + suffix))
        mock = self.enterContext(patch("tools.maps.mapformat.sob.Objects"))
        mock.return_value.move.return_value = b"moved"
        old = os.umask(0o077)
        self.addCleanup(os.umask, old)
        with patch("sys.argv", ["reopen", str(self.sample)]):
            reopen.main()
        mock.return_value.move.assert_called_once_with(3, "x", -8591.274414)
        return folder / (reopen.STEM + ".ted")

    def test_guard(self):
        path = self.stage()
        with self.assertRaisesRegex(ValueError, "private sample root"):
            reopen.marker(self.base)
        other = self.base / "alias"
        other.hardlink_to(path)
        with self.assertRaisesRegex(ValueError, "unsafe sample"):
            reopen.marker(self.sample)
        path.unlink()
        path.symlink_to(other)
        with self.assertRaisesRegex(ValueError, "unsafe sample"):
            reopen.marker(self.sample)
        overlay = self.work / "sample"
        local(next(overlay.iterdir()), b"tampered")
        with self.assertRaisesRegex(ValueError, "different sample bytes"):
            reopen.inspect(overlay)
        local(overlay / "extra")
        with self.assertRaisesRegex(ValueError, "different input set"):
            reopen.inspect(overlay)

    def test_combined(self):
        self.stage()
        sample = self.work / "sample"
        original = reopen.inspect(sample)
        with self.assertRaisesRegex(ValueError, "bad sample overlay"):
            reopen.directory(self.work, "../sample")
        fake = {k: k.encode() for k in reopen.PINS}
        hashes = {k: identity(data)["sha256"] for k, data in fake.items()}
        with (
            patch("tools.maps.mapformat.quartet.build", return_value=fake) as build,
            patch("tools.maps.mapformat.quartet.pins", return_value=hashes),
            patch("sys.argv", ["reopen", str(self.sample), "--variant", "combined"]),
        ):
            reopen.main()
            build.assert_called_once_with("combined", dict.fromkeys(fake, b"fixture"))
            run = self.work / "run"
            run.mkdir(mode=0o700)
            with patch.object(mapio, "ROOT", self.recipe_root):
                job = mapio.recipe("sample/marker", "combined")
            folder, extras = mapio.overlay(self.work, job, run)
            self.assertEqual((folder, extras), (self.work / "sample-combined", []))
            self.assertEqual((run / "overlay").read_text(), reopen.inspect(folder, "combined"))
            with self.assertRaisesRegex(ValueError, "different sample bytes"):
                reopen.inspect(folder)
            with self.assertRaises(FileExistsError):
                reopen.main()
            self.assertEqual(reopen.inspect(sample), original)
            local(run / "console", b"read-only Data and Custom_Maps, cpu0 nice19 lp1\nTctl 1 81000")
            with patch.object(mapio, "readback", return_value=run):
                reopen.verify(self.work, "view", "combined")
                with self.assertRaisesRegex(ValueError, "incorrect input"):
                    reopen.verify(self.work, "view")
                local(run / "overlay", original.encode())
                with self.assertRaisesRegex(ValueError, "incorrect input"):
                    reopen.verify(self.work, "view", "combined")

    def test_shared(self):
        terrain = self.stage()
        parts = dict.fromkeys([*reopen.PINS, "_SHARED.cpd", "_SHARED.gpd"], b"fixture")
        for suffix in ["_SHARED.cpd", "_SHARED.gpd", reopen.SHARED]:
            local(
                terrain.parent
                / ("ServerObjects" if suffix == reopen.SHARED else "Passability")
                / (reopen.STEM + suffix)
            )
        sha = identity(b"fixture")["sha256"]
        edited = {k: k.encode() for k in parts}
        hashes = {
            "shared-stock": dict.fromkeys(parts, sha),
            "shared": {k: identity(v)["sha256"] for k, v in edited.items()},
        }
        with self.assertRaisesRegex(ValueError, "bad sample overlay"):
            reopen.edits("stock", parts)
        with (
            patch.object(reopen, "SHARED_PIN", sha),
            patch("tools.maps.mapformat.quartet.pins", side_effect=hashes.__getitem__),
            patch("tools.maps.mapformat.quartet.build", return_value=edited) as build,
            patch("sys.argv", ["reopen", str(self.sample), "--variant", "shared"]),
        ):
            reopen.main()
            build.assert_called_once_with("shared", parts)
            folder = self.work / "sample-shared"
            receipt = reopen.inspect(folder, "shared")
            self.assertEqual(len(receipt.splitlines()), 7)
            for suffix, expected in (edited | {reopen.SHARED: b"fixture"}).items():
                self.assertEqual((folder / (mapio.MODEL["files"]["sample"] + suffix)).read_bytes(), expected)
            run = self.work / "run"
            local(run / "console", b"read-only Data and Custom_Maps, cpu0 nice19 lp1\nTctl 1 81000")
            overlay = local(run / "overlay", receipt.encode())
            with patch.object(mapio, "readback", return_value=run) as read:
                reopen.verify(self.work, "view", "shared")
                read.assert_called_once_with(self.work, "sample", "view", "shared", verify_images=True)
                overlay.write_text(reopen.inspect(self.work / "sample"))
                with self.assertRaisesRegex(ValueError, "incorrect input"):
                    reopen.verify(self.work, "view", "shared")
            with self.assertRaisesRegex(ValueError, "different input set"):
                reopen.inspect(folder)

    def test_receipt(self):
        self.stage()
        run = self.work / "run"
        mount = b"read-only Data and Custom_Maps, cpu0 nice19 lp1\n"
        console = local(run / "console", mount + b"Tctl 1 81000")
        receipt = local(run / "overlay", reopen.inspect(self.work / "sample").encode())
        with patch.object(mapio, "readback", return_value=run) as read:
            reopen.verify(self.work, "view")
            read.assert_called_once_with(self.work, "sample", "view", "marker", verify_images=True)
            console.write_bytes(b"Tctl 1 81000")
            with self.assertRaisesRegex(ValueError, "missing mount"):
                reopen.verify(self.work, "view")
            console.write_bytes(mount + b"Tctl 1 95000")
            with self.assertRaisesRegex(ValueError, "unsafe Tctl"):
                reopen.verify(self.work, "view")
            receipt.write_bytes(b"wrong")
            with self.assertRaisesRegex(ValueError, "incorrect input"):
                reopen.verify(self.work, "view")


load_tests = registered(Room)
