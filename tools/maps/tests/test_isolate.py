"""Inert editor controls: no service, desktop, Wine, process launch or game files."""

import fcntl
import json
import os
import tempfile
import unittest
from copy import deepcopy
from dataclasses import replace
from io import BytesIO
from pathlib import Path
from unittest.mock import ANY, Mock, call, patch

from PIL import Image

from tools.maps import drive, isolate, mapio
from tools.twwf.tests import registered


class PrivateSpace(unittest.TestCase):
    def setUp(self):
        self.rows = []
        self.volumes = {}
        for i, (path, (size, files)) in enumerate(drive.SCRATCH.items(), start=1):
            target = "/dev" if path == "/dev/shm" else path
            self.rows.append(f"{i} 0 0:{i} / {target} rw,nosuid - tmpfs tmpfs rw")
            fs = Mock(f_bavail=size // 4096, f_frsize=4096, f_favail=files, f_flag=0)
            self.volumes[path] = (str(i), f"0:{i}", fs)
        self.enterContext(patch.object(drive, "_volume", side_effect=self.volumes.__getitem__))
        self.enterContext(patch("builtins.print"))

    def test_private(self):
        self.assertEqual(sum(size for size, _ in drive.SCRATCH.values()), 512 << 20)
        drive.private_space(self.rows)
        drive.private_space([*self.rows[:-1], self.rows[-1].replace(" /dev ", " /dev/shm ")])
        for _, _, fs in self.volumes.values():
            for field in ("f_favail", "f_bavail"):
                with (
                    patch.object(fs, field, getattr(fs, field) - 1),
                    self.assertRaisesRegex(ValueError, "insufficient"),
                ):
                    drive.private_space(self.rows)
            with patch.object(fs, "f_flag", os.ST_RDONLY), self.assertRaises(ValueError):
                drive.private_space(self.rows)

    def test_refusals(self):
        for old, new in [("/tmp", "/"), ("0:1", "0:9"), ("rw,", "ro,"), ("tmpfs", "ext4"), (" / ", " /bind ")]:
            with self.assertRaises(ValueError):
                drive.private_space([self.rows[0].replace(old, new), *self.rows[1:]])
        for rows in (self.rows[1:], self.rows * 2):
            with self.assertRaises(ValueError):
                drive.private_space(rows)
        self.volumes["/run"] = ("2", "0:1", self.volumes["/run"][2])
        with self.assertRaises(ValueError):
            drive.private_space([line.replace("0:2", "0:1") for line in self.rows])


class Recipes(unittest.TestCase):
    def test_directory_components(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp).resolve()
            folder = base / "physical"
            folder.mkdir()
            (folder / "child").mkdir()
            alias = base / "link"
            alias.symlink_to(folder)
            with mapio.directory(folder) as fd:
                self.assertTrue(os.path.samestat(os.fstat(fd), folder.stat()))
            with self.assertRaises(OSError), mapio.directory(alias / "child"):
                self.fail("accepted linked ancestor")
            with self.assertRaisesRegex(ValueError, "canonical"), mapio.directory(folder / ".."):
                self.fail("accepted parent alias")

    def test_all(self):
        for name, row in mapio.MODEL["recipes"].items():
            with self.subTest(name=name):
                if row["mode"] != "inspection":
                    job = mapio.recipe(name, "shared" if name == "sample/shared" else None)
                    drive.validate(job.steps, job.mode)
                if row.get("visual") or row["mode"] == "inspection":
                    view = mapio.recipe(name, "visual")
                    self.assertTrue(view.readonly)
                    drive.validate(view.steps, view.mode)
        self.assertEqual(mapio.recipe("bourlon/init").policy, "sparse")
        self.assertEqual(mapio.recipe("tools/editor/grid.steps"), mapio.recipe("quentin/grid"))
        self.assertIn("dialog 307 999 Save As", mapio.recipe("bourlon/height").steps)

    def test_unreviewed(self):
        for name in ("../height", "tools/waist_finish/scout.steps", "belleau/far", "bourlon/objects", "quentin/forest"):
            with self.assertRaises(ValueError):
                mapio.recipe(name)
        for name, v in [("belleau/extend", "sealed"), ("quentin/dress", "visual"), ("bourlon/init", "sealed")]:
            with self.assertRaises(ValueError):
                mapio.recipe(name, v)
        with patch.object(Path, "read_bytes", return_value=b"end\n"), self.assertRaisesRegex(ValueError, "drift"):
            mapio.recipe("bourlon/height")
        for line in [
            "snap ../leak",
            "python system",
            "move -1 2",
            "prop 589 200",
            "hover 812 1540",
            "await_rgb 1 2 3 4 5 56",
            "key --window",
            "click 4 5 click 3",
            "end",
            "box 1 2 3",
            "seam 1305 776 1450 875",
            "rectangle 560 1421 1573 1458",
            "sealed",
        ]:
            with self.subTest(line=line), self.assertRaises(ValueError):
                drive.validate("tall\n" + line + "\nend\n", "field")

    def test_config(self):
        for k, v in [
            ("ground", "portal"),
            ("ground", "unknown"),
            ("display", [1600, 1050, 1599]),
            ("palette", [[1, 2, 3]] * 8),
            ("camera", [True, 1, 0.03]),
            ("world", [33520, 27320]),
            ("movement", [101, 369, 413, 755]),
            ("rectangle", [0, 0, 1, 1]),
        ]:
            with self.assertRaises(ValueError):
                mapio.configuration(dict(mapio.MODEL, **{k: v}))
        bad = deepcopy(mapio.MODEL)
        bad["recipes"]["bourlon/height"]["mode"] = "write"
        with self.assertRaises(ValueError):
            mapio.configuration(bad)

    def test_handoff_policy(self):
        for mode, key, value in [
            ("sparse", "height", "../height"),
            ("sealed", "edit", "../extend"),
            ("sealed", "field", "quentin"),
            ("sealed", "sha256", "0" * 63),
            ("sealed", "drop", "v2-w19../private"),
            ("sparse", "drop", "/tmp/elsewhere"),
            ("sparse", "views", ["a", "b", "c", "../view"]),
            ("sparse", "rows", "ABCXZZSN"),
            ("sealed", "bytes", True),
            ("sealed", "companions", {"ted": [1, "0" * 64]}),
        ]:
            bad = deepcopy(mapio.MODEL)
            bad["handoffs"][mode][key] = value
            with self.subTest(key=key, value=value), self.assertRaises(ValueError):
                mapio.configuration(bad)
        for name, mode in [
            ("belleau/scout", "field"),
            ("bourlon/height", "duplicate"),
            ("quentin/dress", "pocket"),
            ("quentin/init", "visual"),
            ("elevation/save", "field"),
            ("quentin/dress", "relief"),
        ]:
            bad = deepcopy(mapio.MODEL)
            bad["recipes"][name]["mode"] = mode
            with self.subTest(name=name), self.assertRaises(ValueError):
                mapio.configuration(bad)

    def test_shared_steps(self):
        with self.assertRaises(ValueError):
            mapio.recipe("bourlon/north")  # historical, not executable
        self.assertEqual(
            mapio.digest(mapio.recipe_path("bourlon", "north")),
            "35604b9d26fee1eee3c51f6c03fc5c624bd4febad7a4ac60025bde80f5a9a6da",
        )
        self.assertEqual(mapio.recipe_path("bourlon", "traffic"), mapio.recipe_path("bourlon", "control"))
        self.assertEqual(mapio.recipe("bourlon/traffic").steps, mapio.recipe("bourlon/control").steps)
        for target in ("../control", "traffic", "height", "patch", "classes", "absent", None):
            bad = deepcopy(mapio.MODEL)
            bad["recipes"]["bourlon/traffic"]["steps"] = target
            if target == "height":
                bad["recipes"]["bourlon/traffic"]["sha256"] = bad["recipes"]["bourlon/height"]["sha256"]
            with self.subTest(target=target), self.assertRaises(ValueError):
                mapio.configuration(bad)

    def test_layer_configuration(self):
        pin = [1, "f" * 64]
        valid = dict(run="north", cpd=pin, gpd=pin)
        for recipe, layer in [
            ("bourlon/height", valid),
            ("quentin/dress", valid),
            ("bourlon/control", dict(valid, run="../north")),
            ("bourlon/control", dict(valid, sob=pin)),
            ("bourlon/noop", dict(valid, gpd=[True, pin[1]])),
            ("bourlon/noop", dict(valid, cpd=pin[:1])),
        ]:
            bad = deepcopy(mapio.MODEL)
            bad["recipes"][recipe]["layer"] = layer
            with self.subTest(recipe=recipe, layer=layer), self.assertRaises(ValueError):
                mapio.configuration(bad)

    def test_sample_is_readonly(self):
        job = mapio.recipe("sample/marker")
        self.assertTrue(job.readonly)
        self.assertTrue(mapio.recipe("sample/marker", "combined").readonly)
        with self.assertRaisesRegex(ValueError, "incorrect overlay"):
            mapio.recipe("quentin/init", "combined")
        drive.validate(job.steps, job.mode)
        for key, mode in [("sample/marker", "field"), ("sample/write", "sample"), ("quentin/grid", "sample")]:
            bad = deepcopy(mapio.MODEL)
            bad["recipes"][key] = {"mode": mode, "sha256": "0" * 64}
            with self.assertRaises(ValueError):
                mapio.configuration(bad)

    def test_companions_and_overwrites(self):
        job = mapio.recipe("bourlon/height")
        names = [mapio.STEM + ".ted"] + [mapio.STEM + "_SHARED." + e for e in ("sob", "gpd", "cpd")]
        mapio.selections(job, names)
        for bad in (names[1:], names[:-1], [*names, names[0].lower()]):
            with self.assertRaises(ValueError):
                mapio.selections(job, bad)
        with self.assertRaises(ValueError):
            mapio.selections(mapio.recipe("quentin/create"), ["v2_qc_portal.TED"])


class Launch(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.work = Path(tmp.name).resolve()
        for name in ("proton", "x", "home", "prefix", "prefix/pfx", "inputs", "game", "game/Data", "field", "run"):
            (self.work / name).mkdir(mode=0o700)
        self.run_dir = self.work / "run"

    def test_second_slot_only(self):
        first, second = self.work / "unused", self.work / "second"
        with patch.object(isolate, "SLOTS", (first, second)), second.open("x") as slot:
            self.assertIsNone(isolate.held(os.getpid()))
            fcntl.flock(slot, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.assertEqual(isolate.held(os.getpid()), second.stat().st_ino)
            fcntl.flock(slot, fcntl.LOCK_UN)
            self.assertIsNone(isolate.held(os.getpid()))

    def test_lock(self):
        with patch.object(isolate, "held", return_value=None), self.assertRaises(SystemExit):
            isolate.main("inert", "bourlon/init")

    def args(self, name, version=None):
        with (
            patch.object(isolate, "binaries"),
            patch.object(isolate, "data"),
            patch.object(mapio, "waist_field"),
            patch.object(mapio, "selections"),
        ):
            return isolate.sandbox(self.work, self.run_dir, mapio.recipe(name, version), self.work)

    def test_versioned_sample(self):
        for key, variant in [("sample/marker", "shared"), ("sample/shared", None), ("sample/shared", "combined")]:
            with self.assertRaisesRegex(ValueError, "incorrect overlay"):
                mapio.recipe(key, variant)
        for key, variant in [("sample/marker", "combined"), ("sample/shared", "shared")]:
            sample = self.work / ("sample-" + variant)
            sample.mkdir(mode=0o700)
            job = mapio.recipe(key, variant)
            self.assertTrue(job.readonly)
            drive.validate(job.steps, job.mode)
            with patch("tools.maps.mapformat.reopen.inspect", return_value="receipt") as inspect:
                args = self.args(key, variant)
                inspect.assert_called_once_with(sample, variant)
                i = args.index("/" + mapio.DOCS)
                self.assertEqual(args[i - 2 : i], ["--ro-bind", str(sample)])
                (self.run_dir / "overlay").unlink()

    def test_stock_sample_overlay(self):
        sample = self.work / "sample"
        sample.mkdir(mode=0o700)
        with self.assertRaises(ValueError):
            self.args("sample/marker")
        with patch("tools.maps.mapformat.reopen.inspect", return_value="sample-receipt") as inspect:
            args = self.args("sample/marker")
            inspect.assert_called_once_with(sample, None)
            self.assertEqual(
                args[args.index("/" + mapio.DOCS) - 2 : args.index("/" + mapio.DOCS)], ["--ro-bind", str(sample)]
            )
            self.assertEqual((self.run_dir / "overlay").read_text(), "sample-receipt")
            (self.run_dir / "overlay").unlink()
            maps = self.work / mapio.DOCS
            maps.mkdir(parents=True, mode=0o700)
            (maps / "other").touch()
            with self.assertRaises(SystemExit):
                self.args("sample/marker")

    def test_bind(self):
        args = self.args("belleau/scout")
        self.assertIn("--unshare-all", args)
        self.assertIn("--clearenv", args)
        self.assertIn("--die-with-parent", args)
        self.assertEqual(args[-1], "tools.twwf.thermal")
        mounts = []
        for dst in ["/game/Data", "/" + mapio.DOCS]:
            self.assertEqual(args[args.index(dst) - 2], "--ro-bind")
            mounts.append("1 0 1 / " + dst + " ro,relatime")
        self.assertTrue(drive.readonly(mounts, True))
        self.assertFalse(drive.readonly(mounts, True, True))
        self.assertFalse(drive.readonly([*mounts, "1 0 1 / /evidence/copy rw"], True, True))
        self.assertTrue(drive.readonly([*mounts, "1 0 1 / /evidence/copy ro"], True, True))
        self.assertFalse(drive.readonly([mounts[0], mounts[1].replace(" ro,", " rw,")], True))
        self.assertLess(args.index("/game"), args.index("/game/Data"))
        (self.work / "prefix/pfx").rmdir()
        (self.work / "prefix/pfx").symlink_to(self.work)
        with self.assertRaises(SystemExit):
            self.args("belleau/scout")
        with self.assertRaises(ValueError):
            mapio.private(self.work / "prefix/pfx")

    def test_edit_is_disjoint(self):
        f = self.work / "field/example.sob"
        f.write_text("baseline")
        f.chmod(0o600)
        args = self.args("belleau/extend")
        self.assertNotIn(str(self.work / "field"), args)
        dest = self.run_dir / "copy"
        i = args.index("/" + mapio.DOCS)
        self.assertEqual(args[i - 2 : i], ["--bind", str(dest)])
        (dest / f.name).write_text("edit")
        self.assertEqual(f.read_text(), "baseline")
        with self.assertRaises(FileExistsError):
            self.args("belleau/extend")

    def test_links(self):
        root = self.work / "game/Data"
        ref = self.work / "authorized"
        with patch.object(isolate, "DATA", ref):
            for name in isolate.NAMES:
                (root / name).write_bytes(b"x")
            isolate.data(root)  # no reference at all for an independent copy
            ref.mkdir(mode=0o700)
            for name in isolate.NAMES:
                (ref / name).write_bytes(b"x")
            p = root / "MAPS.MEG"
            os.link(p, self.work / "prefix/pfx/alias")
            with self.assertRaisesRegex(SystemExit, "unexpected Data link"):
                isolate.data(root)
            with self.assertRaises(SystemExit):
                isolate.independent(self.work / "prefix", runtime=True)
            p.unlink()
            p.symlink_to(ref / p.name)
            with self.assertRaises(SystemExit):
                isolate.data(root)
            p.unlink()
            p.hardlink_to(ref / p.name)
            isolate.data(root)  # mixed independent and reviewed links
            other = ref / "MUSIC.MEG"
            other.unlink()
            other.symlink_to(root / other.name)
            with self.assertRaises(SystemExit):
                isolate.data(root)
            os.link(p, self.work / "game/other")
            with self.assertRaises(SystemExit):
                isolate.independent(self.work / "game", skip=root)

    def test_console(self):
        run = self.work / "runs/first"
        run.parent.mkdir(mode=0o700)
        self.run_dir.rename(run)
        (run / "steps").write_text(mapio.recipe("quentin/init").steps)
        (run / "ready.txt").write_text("Build: 0.204.822194")
        (run / "console").write_bytes(b"\xff\nclosing private session None\n")
        for path in run.iterdir():
            path.chmod(0o600)
        self.assertEqual(mapio.readback(self.work, "quentin", "first", "init"), run)
        (run / "console").write_bytes(b"closing private session None\xff\n")
        with self.assertRaisesRegex(ValueError, "unfinished"):
            mapio.readback(self.work, "quentin", "first", "init")

    def test_manifest(self):
        base = self.work / "field"
        p = base / "view.png"
        p.write_bytes(b"raw")
        p.chmod(0o600)
        m = base / "manifest.json"
        m.write_text(json.dumps([dict(target=p.name, bytes=3, sha256=mapio.digest(p))]))
        m.chmod(0o600)

        def verify():
            return mapio.manifest(base, m.stat().st_size, mapio.digest(m), {p.name}, exact=True)

        self.assertEqual(len(verify()), 1)
        extra = base / "extra"
        extra.touch()
        with self.assertRaises(ValueError):
            verify()
        extra.unlink()
        p.write_bytes(b"bad")
        with self.assertRaises(ValueError):
            verify()
        p.write_bytes(b"raw")
        os.link(p, self.work / "alias")
        with self.assertRaises(ValueError):
            verify()

    def test_sparse(self):
        drop = self.work / "drop"
        drop.mkdir(mode=0o700)
        rows = []
        for name in mapio.targets(mapio.STEM) | {"grid.png", "regions.png", "movement.png", "vehicle.png"}:
            p = drop / name
            for parent in reversed(p.parents):
                if parent.is_relative_to(drop):
                    parent.mkdir(mode=0o700, exist_ok=True)
            p.write_bytes(name.encode())
            p.chmod(0o600)
            rows.append(dict(target=name, bytes=len(name), sha256=mapio.digest(p)))
        m = drop / "manifest.json"
        m.write_text(json.dumps(rows, separators=(",", ":")).ljust(1988))
        m.chmod(0o600)
        with patch.multiple(mapio, DROP=drop, PIN=mapio.digest(m)):
            before = mapio.sparse(self.work, create=True)
            self.assertEqual(len(before.splitlines()), 7)
            self.assertEqual(before, mapio.sparse(self.work))
            dest = self.work / "sparse" / (mapio.STEM + ".ted")
            self.assertFalse(dest.samefile(drop / "Data/Art/Maps" / dest.name))
            dest.write_bytes(b"bad")
            with self.assertRaises(ValueError):
                mapio.sparse(self.work)
        (self.work / "link").symlink_to(drop)
        with self.assertRaises(ValueError):
            mapio.copy(m, self.work / "link/copy", root=self.work)
        self.assertFalse((drop / "copy").exists())

    def test_strip_timeout_headroom(self):
        with patch.object(drive, "do") as send:
            drive.strip(["950", "670", "1000", "750"])
        self.assertEqual(send.call_count, 3)
        for event in send.call_args_list:
            self.assertLessEqual(sum(float(event.args[i + 1]) for i, key in enumerate(event.args) if key == "sleep"), 4)
        self.assertEqual(send.call_args.args, ("mouseup", "1", "sleep", "1.5", "keyup", "Control_L"))

    @staticmethod
    def write_private(path, raw):
        path.write_bytes(raw)
        path.chmod(0o600)

    def trace_writer(self, base, png):
        write = self.write_private

        def trace(step, listing):
            run = base / step
            run.mkdir(mode=0o700)
            (run / "copy").mkdir(mode=0o700)
            job = mapio.recipe("bourlon/" + step)
            log = ["Tctl 1.0 71000"]
            if job.readonly:
                log.append("read-only Data and Custom_Maps, cpu0 nice19 lp1")
            for line in job.steps.splitlines():
                log.append("1.0 " + line)
                op, *args = line.split()
                if op in ("snap", "expect"):
                    title = " ".join(args[1:]) if op == "expect" else "V2_BOURLON_01.ted - V2_BOURLON_01_SHARED.sob"
                    if title != "Open":
                        title += " Build: 0.204.822194 - DX11 - TerrainEditor"
                    write(run / (args[0] + ".txt"), f'"{title}"'.encode())
                    write(run / (args[0] + ".png"), png.getvalue())
            log.append("closing private session None")
            write(run / "console", "\n".join(log).encode())
            write(run / "steps", job.steps.encode())
            write(run / "complete", listing.encode())
            write(run / "overlay", ("sparse\n" + listing).encode())
            return run

        return trace

    def test_layer_evidence(self):
        base = self.work / "runs"
        base.mkdir(mode=0o700)
        sparse = self.work / "sparse"
        sparse.mkdir(mode=0o700)
        png = BytesIO()
        Image.new("RGB", (1600, 1600)).save(png, format="PNG")

        trace = self.trace_writer(base, png)
        write = self.write_private
        with patch.object(mapio, "sparse", return_value="baseline"):
            material = trace("bare", "baseline")
            with self.assertRaisesRegex(ValueError, "window palette"):
                mapio.evidence(self.work, "bare", "bare")
            for view in ("palette", "selected", "painted", "menu"):
                write(material / (view + ".txt"), (material / "terrain.txt").read_bytes())
            self.assertEqual(mapio.evidence(self.work, "bare", "bare")[0], material)
            edit = trace("tint", "baseline")
            title = (edit / "terrain.txt").read_bytes()
            for view in ("palette", "selected", "painted", "menu"):
                write(edit / (view + ".txt"), title)
            with self.assertRaisesRegex(ValueError, "window painted"):
                mapio.evidence(self.work, "tint", "tint")
            for view in ("painted", "menu"):
                write(edit / (view + ".txt"), title.replace(b".ted -", b".ted* -"))
            self.assertEqual(mapio.evidence(self.work, "tint", "tint")[0], edit)
            run = trace("noop", "baseline")
            self.assertEqual(mapio.evidence(self.work, "noop", "noop")[0], run)
            with self.assertRaisesRegex(ValueError, "recipe mismatch"):
                mapio.evidence(self.work, "noop", "patch")
            (run / "copy").rmdir()
            with self.assertRaisesRegex(ValueError, "missing run copy"):
                mapio.evidence(self.work, "noop", "noop")
            layer = mapio.MODEL["recipes"]["bourlon/traffic"]["layer"]
            listing = []
            with patch.dict(layer):
                for ext in ("cpd", "gpd"):
                    p = sparse / (mapio.STEM + "_SHARED." + ext)
                    write(p, b"edit")
                    pin = mapio.digest(p)
                    layer[ext] = [4, pin]
                    listing.append(f"{pin}  {p.name}\n")
                    write(p, b"base")
                run = trace("traffic", "".join(listing))
                for p in sparse.iterdir():
                    write(run / "copy" / p.name, b"edit")
                self.assertEqual(mapio.evidence(self.work, "traffic", "traffic")[0], run)
                write(run / "copy" / p.name, b"base")
                with self.assertRaises(ValueError):
                    mapio.evidence(self.work, "traffic", "traffic")

    def populate_sparse(self, folder):
        for name in mapio.targets(mapio.STEM):
            if name.endswith(".tga"):
                continue
            path = folder / Path(name).name
            path.write_bytes(name.encode())
            path.chmod(0o600)

    def test_layer_pins(self):
        folder = self.work / "sparse"
        folder.mkdir(mode=0o700)
        self.populate_sparse(folder)
        base = self.work / "runs"
        base.mkdir(mode=0o700)

        def fresh(tag):
            dest = base / tag
            dest.mkdir(mode=0o700)
            return dest

        with patch.object(mapio, "sparse", return_value="baseline"):
            job = mapio.recipe("bourlon/noop")
            self.assertFalse(job.readonly)
            dest, _ = mapio.overlay(self.work, job, fresh("edit"))
            layer = {"run": "edit"}
            for ext in ("cpd", "gpd"):
                path = dest / (mapio.STEM + "_SHARED." + ext)
                path.write_bytes(b"edit")
                self.assertNotEqual(path.read_bytes(), (folder / path.name).read_bytes())
                layer[ext] = [4, mapio.digest(path)]
            second = replace(job, options={"layer": layer})
            continuation = fresh("editagain")
            duplicate, _ = mapio.overlay(self.work, second, continuation)
            (continuation / "overlay").chmod(0o600)
            (duplicate / path.name).write_bytes(b"new")
            mapio.confirm(self.work, continuation, 0, second)
            self.assertIn(layer["gpd"][1], (continuation / "complete").read_text())
            job = replace(mapio.recipe("bourlon/control"), options={"layer": layer})
            self.assertTrue(job.readonly)
            with (
                patch.object(isolate, "binaries"),
                patch.object(isolate, "data"),
                patch.object(mapio, "waist_field"),
                patch.object(mapio, "selections"),
            ):
                mounted = fresh("mounted")
                args = isolate.sandbox(self.work, mounted, job, self.work)
                for dst in ("/" + mapio.DOCS, "/evidence/copy"):
                    i = args.index(dst)
                    self.assertEqual(args[i - 2 : i], ["--ro-bind", str(mounted / "copy")])
                self.assertNotIn(str(dest), args)
                self.assertNotIn(str(folder), args)
            run = fresh("read")
            copy, _ = mapio.overlay(self.work, job, run)
            self.assertNotEqual(copy, dest)
            self.assertEqual((copy / path.name).read_bytes(), b"edit")
            (copy / path.name).write_bytes(b"bad!")
            with self.assertRaises(ValueError):
                mapio.confirm(self.work, run, 0, job)
            self.assertFalse((run / "complete").exists())
            path.write_bytes(b"bad!")
            with self.assertRaises(ValueError):
                mapio.overlay(self.work, job, fresh("drift"))
            path.write_bytes(b"edit")
            (dest / (mapio.STEM + ".ted")).write_bytes(b"bad")
            with self.assertRaises(ValueError):
                mapio.overlay(self.work, job, fresh("terrain"))

    def test_init(self):
        with self.assertRaises(SystemExit):
            self.args("belleau/init")
        (self.work / "prefix/pfx").rmdir()
        with patch.object(mapio, "sparse", return_value="verified") as verify:
            args = self.args("bourlon/init")
            verify.assert_called_once_with(self.work)
            self.assertNotIn("/" + mapio.DOCS, args)
            self.assertEqual(args[args.index("/game/Data") - 2], "--ro-bind")

    def test_runtime_links(self):
        runtime = self.work / "prefix"
        (runtime / "z:").symlink_to("/")
        (runtime / "c:").symlink_to("pfx")
        isolate.independent(runtime, runtime=True)
        for target in ("/home/user", "/home/Documents/../../etc", "../../owner"):
            path = runtime / "alias"
            path.symlink_to(target)
            with self.assertRaises(SystemExit):
                isolate.independent(runtime, runtime=True)
            path.unlink()


class Coordinator(unittest.TestCase):
    """Exercise the full host sequence with inert, disposable filesystem inputs."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.addCleanup(os.umask, os.umask(0o077))
        self.root = Path(tmp.name).resolve() / "checkout"
        self.root.mkdir()
        self.root.chmod(0o775)
        thermal = self.root / "tools/twwf/thermal.py"
        thermal.parent.mkdir(parents=True)
        thermal.touch()
        modules = self.root / "tools/maps"
        modules.mkdir(parents=True)
        for name in ("drive", "mapio", "screen"):
            (modules / (name + ".py")).touch()
        self.work = self.root / "work"
        self.lead = self.work / "lead-editor"
        self.ref = self.root / "authorized"
        for work in (self.work, self.lead):
            work.mkdir()
            for name in ("proton", "x", "game/Data", "home", "prefix/pfx", "inputs"):
                (work / name).mkdir(parents=True)
            for name in isolate.NAMES:
                (work / "game/Data" / name).write_bytes(b"x")
        for folder, field in [
            (self.work / "field", "belleau"),
            (self.work / "sparse", "bourlon"),
            (self.lead / "pocket", "quentin"),
        ]:
            folder.mkdir()
            stem = mapio.MODEL["files"][field]
            for suffix in (".ted", "_SHARED.sob", "_SHARED.gpd", "_SHARED.cpd"):
                (folder / (stem + suffix)).write_bytes(b"x")

    def coordinator(self, name, tag, code=0):
        work = self.lead if name == "quentin/pocket" else self.work
        run = work / "runs" / tag
        log = Mock()
        log.locked.return_value = 17
        log.sensor.return_value = self.root
        log.run.return_value.returncode = code
        log.sparse.return_value = "rechecked"
        log.confirm.side_effect = mapio.confirm
        with (
            patch.object(Path, "cwd", return_value=self.root),
            patch.multiple(
                isolate,
                ROOT=self.root,
                DATA=self.ref,
                locked=log.locked,
                binaries=log.binaries,
                idle=log.idle,
                inkling=log.inkling,
            ),
            patch.multiple(os, sched_getaffinity=Mock(return_value={0}), nice=Mock(return_value=19)),
            patch.multiple(mapio, waist_field=log.field, sparse=log.sparse, confirm=log.confirm),
            patch.multiple(isolate.thermal, sensor=log.sensor, read=log.read),
            patch.object(isolate.fcntl, "flock", log.flock),
            patch.object(isolate.sp, "run", log.run),
            self.assertRaises(SystemExit) as result,
        ):
            isolate.main(tag, name)
        self.assertEqual(result.exception.code, code)
        self.assertEqual((run / "steps").read_text(), mapio.recipe(name).steps)
        self.assertEqual(run.parent.stat().st_mode & 0o777, 0o700)
        log.flock.assert_called_once()
        self.assertEqual(log.flock.call_args.args[1], isolate.fcntl.LOCK_EX | isolate.fcntl.LOCK_NB)
        git, launch = log.run.call_args_list
        self.assertEqual(git, call(["git", "check-ignore", "-q", str(work / "probe")], check=True, timeout=10))
        args = launch.args[0]
        self.assertEqual(args[0], "bwrap")
        i = args.index("/game/Data")
        self.assertEqual(args[i - 2 : i], ["--ro-bind", str(work / "game/Data")])
        self.assertIn(str(work / "prefix"), args)
        peer = None if work == self.lead else 17
        order = [c for c in log.mock_calls if c[0] in ("locked", "run", "flock", "read", "idle", "inkling", "confirm")]
        self.assertEqual([c[0] for c in order[:3]], ["locked", "run", "flock"])
        self.assertEqual(
            order[3:10],
            [
                call.read(self.root, ANY),
                call.idle(peer),
                call.inkling(user=True),
                call.inkling(),
                call.idle(peer),
                call.locked(),
                call.read(self.root, ANY),
            ],
        )
        self.assertIs(order[3].args[1], order[9].args[1])
        self.assertEqual(args[-1], "clear")
        self.assertEqual([c[0] for c in order[10:12]], ["run", "locked"])
        sparse = name == "bourlon/height"
        self.assertEqual(order[12:], [call.confirm(work, run, code, mapio.recipe(name))] if sparse else [])
        self.assertEqual((run / "complete").exists(), sparse and code == 0)
        if sparse:
            self.assertEqual(log.sparse.call_count, 2)

    def test_refuse_at_either_preflight(self):
        for tag, samples in [("initial", ["95000"]), ("final", ["91999", "95000"])]:
            sensor, sandbox = Mock(), Mock()
            sensor.read_text.side_effect = samples
            with (
                patch.object(Path, "cwd", return_value=self.root),
                patch.multiple(
                    isolate, ROOT=self.root, locked=Mock(return_value=17), idle=Mock(), inkling=Mock(), sandbox=sandbox
                ),
                patch.multiple(os, sched_getaffinity=Mock(return_value={0}), nice=Mock(return_value=19)),
                patch.object(isolate.thermal, "sensor", return_value=sensor),
                patch.object(isolate.sp, "run") as run,
                self.assertRaisesRegex(RuntimeError, "temperature"),
            ):
                isolate.main(tag, "quentin/create")
            self.assertEqual(sensor.read_text.call_count, len(samples))
            self.assertEqual(sandbox.call_count, 0 if tag == "initial" else 1)
            run.assert_called_once_with(["git", "check-ignore", "-q", str(self.work / "probe")], check=True, timeout=10)

    def test_standalone_and_linked(self):
        for kind in ("standalone", "linked"):
            if kind == "linked":
                self.ref.mkdir()
                for name in isolate.NAMES:
                    (self.ref / name).write_bytes(b"x")
                    for work in (self.work, self.lead):
                        p = work / "game/Data" / name
                        p.unlink()
                        p.hardlink_to(self.ref / name)
            for name in ("quentin/create", "belleau/scout", "bourlon/height", "quentin/pocket"):
                with self.subTest(kind=kind, name=name):
                    self.coordinator(name, kind + name.split("/")[1])
        self.coordinator("bourlon/height", "failed", 75)

    def test_refusals(self):
        with (
            patch.object(isolate, "locked", return_value=17),
            patch.object(Path, "cwd", return_value=self.root),
            patch.object(isolate, "ROOT", self.root),
            patch.object(isolate.sp, "run") as run,
            patch.object(os, "sched_getaffinity") as cpu,
            patch.object(os, "nice") as nice,
        ):
            for cpu.return_value, nice.return_value in [({1}, 19), ({0}, 15)]:
                with self.assertRaisesRegex(SystemExit, "require slot wrapper"):
                    isolate.main("bad", "belleau/scout")
            nice.return_value = 19
            for folder, name in [(self.work, "belleau/scout"), (self.lead, "quentin/pocket")]:
                folder.chmod(0o755)
                with self.assertRaises(ValueError):
                    isolate.main("bad", name)
                folder.chmod(0o700)
            run.assert_not_called()
            (self.work / "runs").symlink_to(self.lead)
            with self.assertRaises(ValueError):
                isolate.main("bad", "bourlon/height")
            self.assertFalse((self.lead / "bad").exists())


load_tests = registered(PrivateSpace, Recipes, Launch, Coordinator)
