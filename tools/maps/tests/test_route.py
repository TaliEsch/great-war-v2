"""Synthetic staging, registration and CPD/SOB evidence for the skirmish join."""

import hashlib
import json
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
from xml.etree import ElementTree as ET
from zipfile import ZipFile

import numpy as np

from tools.maps import mapio
from tools.maps.mapformat import advance, route
from tools.twwf import package
from tools.twwf.tests import registered


class Crossing(unittest.TestCase):
    def setUp(self):
        field = mapio.MODEL["route"]
        self.stem = mapio.MODEL["files"][field]
        self.raw = (mapio.ROOT / "maps" / field / "route.json").read_bytes()
        self.spec = route.recipe(self.stem, self.raw)

    def test_card(self):
        source = (mapio.ROOT / "mod" / route.CARD).read_bytes()
        binding = route.registration(self.stem, source)
        (one,) = ET.fromstring(binding[route.CARD])
        self.assertEqual(one.findtext("LuaMapScriptName"), rf"lua\MapScripts\{self.stem}.lua")
        self.assertEqual(
            ET.fromstring(binding[package.CONFIG]).findtext("ModConfig/AdditionalInstancesXMLFiles/Entry"),
            Path(route.CARD).name,
        )
        source_text = (mapio.ROOT / "mod" / route.WORDS).read_bytes()
        labels = package.fallback_labels(source_text)
        rows = package.rows({package.CSV: package.english_table(labels)})
        for invalid in (source_text * 2, b"ID\t\n", b"ID\tTwo\tThree", b" ID\tText"):
            with self.assertRaises(ValueError):
                package.fallback_labels(invalid)
        self.assertEqual(
            [row[0] for row in rows],
            ["TEXT ID", one.findtext("LocationNameTextID"), one.findtext("LocationDescriptionTextID")],
        )
        self.assertTrue(all(len(row) == package.TEXT_COLUMNS for row in rows))
        for bad in (
            source.replace(b"_SHARED", b"_CTRL"),
            source.replace(b"_CTRL", b"_SHARED"),
            source.replace(b"</Instance>", b"<LuaMapScriptName>override</LuaMapScriptName></Instance>"),
        ):
            with self.assertRaises(ValueError):
                route.registration(self.stem, bad)

    def test_corrupt_recipe(self):
        for key, value in [
            ("flag", None),
            ("radius", False),
            ("radius", 0),
            ("flag", [50001, 0]),
            ("pins", {}),
            ("starts", {key: [1, 1, 1] for key in "ABXY"}),
        ]:
            with self.assertRaises(ValueError):
                route.recipe(self.stem, json.dumps(self.spec | {key: value}))
        with self.assertRaisesRegex(ValueError, "duplicate"):
            route.recipe(self.stem, b'{"flag": [],' + self.raw[1:])
        with self.assertRaisesRegex(ValueError, "bad field"):
            route.recipe("V2_TEST');--", self.raw)

    def test_art_seal(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve(strict=True)
            pins = {}
            for name in self.spec["pins"]:
                path = root / name
                path.write_bytes(name.encode())
                path.chmod(0o600)
                pins[name] = hashlib.sha256(name.encode()).hexdigest()
            result = route.art(root, pins)
            self.assertEqual({Path(name).name.encode() for name in result}, set(result.values()))
            path = root / (self.stem + ".ted")
            path.write_bytes(b"redrawn")
            with self.assertRaisesRegex(ValueError, "drift"):
                route.art(root, pins)
            (root / "extra").touch()
            with self.assertRaisesRegex(ValueError, "inventory"):
                route.art(root, pins)

    def test_paid_starts(self):
        for wing, run in self.spec["starts"].items():
            expected = 1 if wing == "B" else 2
            side = "S" if wing in "AB" else "N"
            pieces = list(route.pieces(960, side, run))
            self.assertEqual(len(pieces), expected)
            self.assertEqual(pieces[0][2], tuple(run[:2]))
            if wing != "B":
                self.assertEqual(pieces[0][3][0], pieces[1][3][0])

    def test_anchors(self):
        flags = [{"type": key, "xyz": [i, i, 0]} for i, key in enumerate(route.skirmish.CLAIMS)]
        starts = [{"type": route.skirmish.MARKER, "name": key, "xyz": [5, 5, 0]} for key in route.skirmish.STARTS]
        exits = [{"type": route.skirmish.MAGNET, "xyz": [6, 6, 0]} for _ in range(10)]
        control = SimpleNamespace(doc={"objects": flags + starts, "bounds": ()})
        shared = SimpleNamespace(doc={"objects": exits, "bounds": ()}, cells=np.zeros((5, 3)))
        plane = SimpleNamespace(movement=np.zeros((3, 5)))
        layers = {mapio.asset(self.stem + s): b"mock" for s in ("_CTRL.sob", "_SHARED.sob", "_SHARED.cpd")}
        with (
            patch.object(route, "Objects", side_effect=[control, shared] * 2),
            patch.object(route, "Passability", return_value=plane),
        ):
            points, _, _, obstacles = route._anchor(layers, self.stem)
            self.assertEqual(points["B"], [1, 1])
            self.assertEqual(len(obstacles), 16)
            exits.pop()
            with self.assertRaisesRegex(ValueError, "missing rear"):
                route._anchor(layers, self.stem)

    def test_layouts(self):
        obstacles = []
        anchor = ({"B": self.spec["flag"]}, None, None, obstacles)
        with patch.object(route, "_anchor", return_value=anchor), patch.object(route, "clear"):

            def offers(**fields):
                return route.layouts(self.spec | fields, self.stem, {}, 960)

            for direction, count in (("NORTH", 4), ("SOUTH", 3)):
                files = offers()
                prefix = package.LUA + f"TrenchTemplates/{self.stem}_TMP_{direction}_000"
                self.assertEqual(files[prefix + ".lua"], files[prefix + "_PLAYER.lua"])
                self.assertEqual(files[prefix + ".lua"].count(b"ObjectType"), count)
            with self.assertRaisesRegex(ValueError, "flag mismatch"):
                offers(flag=[0, 0])
            a = self.spec["starts"]["A"]
            for offset, reason in [(0, "centres"), (1920, "offers")]:
                with self.assertRaisesRegex(ValueError, "overlapping " + reason):
                    offers(starts=self.spec["starts"] | {"B": [a[0] + offset, a[1], 0]})
            obstacles.append((a[:2], route.deploy.COMMAND_MARGIN))
            with self.assertRaisesRegex(ValueError, "protected start"):
                offers()

    def test_route_seal(self):
        with (
            tempfile.TemporaryDirectory(dir=package.ROOT) as tmp,
            patch.object(package, "WORK", Path(tmp).resolve()),
            patch.object(package, "stock_scripts", return_value=[Path("Stock.lua")]),
            patch.object(route.deploy, "reference", return_value=960),
            patch.object(route, "art", return_value={}),
            patch.object(route, "_anchor", return_value=({"B": self.spec["flag"]}, None, None, [])),
            patch.object(route, "clear"),
            patch.object(route, "replay") as replay,
        ):
            out = package.WORK / "out"
            out.mkdir()
            with (
                patch.object(route.deploy, "map_script", return_value=b"unrelated"),
                self.assertRaisesRegex(ValueError, "references"),
            ):
                route.assemble("HEAD", package.WORK, package.WORK)
            sealed = package.route_archive("HEAD", out, "lua")
            root = out / package.TEST_ROOT
            replay.assert_called_once_with(
                "lua",
                root,
                package.WORK / "game/ModTools/src",
                [self.stem, *map(str, self.spec["starts"]["B"][:2]), str(self.spec["radius"])],
            )
            with ZipFile(package.WORK / sealed[0]) as archive:
                self.assertEqual(archive.read("INSTALL.md"), Path(package.ROUTE_GUIDE).read_bytes())
                name = package.TEST_ROOT + "/" + route.SCRIPTS + self.stem + ".lua"
                self.assertIn(b"require('MapScripts.V2_TESTRoute')", archive.read(name))
                self.assertNotIn(package.TEST_ROOT + "/" + route.SCRIPTS + "V2_TESTCompanies.lua", archive.namelist())
                self.assertNotIn(b"V2_TESTCompanies", archive.read(name))
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(package.readback(root))
            with self.assertRaises(ValueError):
                package.original(sealed)

    def test_reserve_kit(self):
        layout = mapio.ROOT / "maps/ornes"
        map_spec = json.loads((layout / "advance.json").read_bytes())
        stem = map_spec["leaf"]
        with (
            tempfile.TemporaryDirectory(dir=package.ROOT) as tmp,
            patch.object(package, "WORK", Path(tmp).resolve()),
            patch.object(package, "stock_scripts", return_value=[Path("Stock.lua")]),
            patch.object(advance, "baked", return_value={}) as baked,
            patch.object(route, "replay") as replay,
        ):
            out = package.WORK / "out"
            out.mkdir()
            with self.assertRaisesRegex(ValueError, "unexpected field archive"):
                package.route_archive("HEAD", out, "lua", march=True, flank=True)
            sealed = package.route_archive("HEAD", out, "lua", flank=True)
            baked.assert_called_once_with(
                package.WORK / "flank",
                (layout / "battle.json").read_bytes(),
                (layout / "advance.json").read_bytes(),
                package.WORK / "game/ModTools/src",
                south=json.loads((layout / "south.json").read_bytes()),
            )
            self.assertEqual(replay.call_args.args[-1], [stem, "0", "0", "0"])
            with ZipFile(package.WORK / sealed[0]) as archive:
                self.assertEqual(archive.read("INSTALL.md"), Path(package.FLANK_GUIDE).read_bytes())
                prefix = package.TEST_ROOT + "/"
                self.assertIn(b"V2_Flank.xml", archive.read(prefix + package.CONFIG))
                reader = archive.read(prefix + route.SCRIPTS + stem + ".lua")
                self.assertIn(prefix + route.SCRIPTS + "V2_TESTCompanies.lua", archive.namelist())
                self.assertIn(b"require('MapScripts.V2_TESTCompanies')", reader)
                self.assertIn(b"{13100, -3840, -1, 0, 560, 560}", reader)
                self.assertIn(b"{9600, 15000, 0, -1, 520, 520}", reader)
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(package.readback(out / package.TEST_ROOT))

    def test_reserve_layouts(self):
        layout = mapio.ROOT / "maps/ornes"
        spec = json.loads((layout / "advance.json").read_bytes())
        south = json.loads((layout / "south.json").read_bytes())
        layers = {"CTRL.sob": b"ctrl", "SHARED.sob": b"ground", "SHARED.cpd": b"plane"}
        with (
            patch.object(advance, "Objects") as obj,
            patch.object(advance, "Passability"),
            patch.object(advance, "_sites"),
            patch.object(route, "anchors", return_value=(spec["sites"], None, None, [])),
            patch.object(route, "clear"),
        ):
            obj.return_value.doc = {"bounds": spec["bounds"]}
            offers = advance.layouts(spec, layers, 960, south=south)
            only_south = [data.count(b"ObjectType") for name, data in offers.items() if "SOUTH" in name]
            self.assertEqual(only_south, [2, 2])
            for starts, message in [
                ({"X": [20, 1220, 0]}, "wrong paid offers"),
                (south | {"A": [0, 0, 0]}, "lattice"),
                (south | {"A": [-11500, -8380, 0]}, "previous ground"),
            ]:
                with self.assertRaisesRegex(ValueError, message):
                    advance.layouts(spec, layers, 960, south=starts)

    def test_column_major(self):
        # At (+20,-40) the CPD index is (3,1), not (1,3).
        shared = SimpleNamespace(
            cells=np.zeros((4, 5), int), slots={"Capturable_Region_A": 2, "Capturable_Region_B": 4}
        )
        plane = SimpleNamespace(primary=np.zeros((5, 4, 9), int))
        plane.movement = plane.primary[:, :, 1]
        shared.cells[1, 3] = 4
        point, sector = (20, -40), "Capturable_Region_A"
        route.clear(shared, plane, point, sector)
        for lane in (1, 2):
            plane.primary[3, 1, lane] = 8
            with self.assertRaisesRegex(ValueError, "blocked"):
                route.clear(shared, plane, point, sector)
            plane.primary[3, 1, lane] = 0
        shared.cells[1, 3] = 20
        with self.assertRaisesRegex(ValueError, "unowned"):
            route.clear(shared, plane, point, sector)


load_tests = registered(Crossing)
