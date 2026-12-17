"""Round-trip the TEST fragments against synthetic XML and (locally) the private stock reader."""

import os
import unittest
from copy import deepcopy
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from xml.etree import ElementTree as ET

from tools.maps import variant
from tools.maps.mapformat import edge
from tools.maps.tests.test_variant import CAMPAIGN_REGION, JUNE, MAY, fields, fixture
from tools.maps.thionville import layout
from tools.twwf import package
from tools.twwf.tests import registered

FAMILY = "V2_THIONVILLE_ALLIED"
REGIONS = "xml/Objects/Strategic/Strategic_Regions.xml"
COMPONENT = "StrategicRegionComponent"
OWNER = "InstanceForOwnerAsFaction"


def campaign():
    constants, instances, regions = fixture()
    table = constants.find(".//BattleAgeToDateVariationStructList")
    table[:] = sorted(table, key=lambda e: int(e.findtext("BattleAge")))
    for side, faction in (("A", "ALLIED"), ("B", "GERMAN")):
        family = package.FRONT_FAMILY.replace("ALLIED", faction)
        ET.SubElement(instances, "Instance", Name="FAR_MAP_I_NORMAL_SIDE_" + side, Variant=family)
        base = fields(
            ET.SubElement(instances, "Instance", Name=family, Variant=CAMPAIGN_REGION),
            MapFileName="hill.ted",
            ServerObjectFileName="old.sob",
            ArtServerObjectFileName="art.sob",
            PassabilityFilePrefix="old",
            LuaMapScriptName=r"lua\MapScripts\FAR_20x22_MAP_03.lua",
        )
        dates = ET.SubElement(base, "AlternatesByDate")
        for year in (1916, 1918):
            leaf = f"{family}_{year}"
            fields(ET.SubElement(dates, "Entry"), StartYear=year - 1, StartMonth=0, StartDay=0, AlternateInstance=leaf)
            fields(
                ET.SubElement(instances, "Instance", Name=leaf, Variant=family),
                MapFileName=f"FAR_20x25_MAP_02_{year}.ted",
                ArtServerObjectFileName="art.sob",
                PreviewLoadingTextureName="old.tga",
                IsDateVariation="true",
            )
    for region in regions:
        region.set("Name", "Strategic_Region_" + region.findtext(COMPONENT + "/RegionId"))
        for node in region.iter():
            if node.tag.startswith(OWNER):
                node.text = "FAR_MAP_I_NORMAL_SIDE_" + ("A" if node.text == "east" else "B")
    return {"xml/GameConstants.xml": constants, "xml/Instances.xml": instances, REGIONS: regions}


def canonical(node):
    return ET.canonicalize(ET.tostring(node), strip_text=True)


class Edge(unittest.TestCase):
    def setUp(self):
        self.src = Path(self.enterContext(TemporaryDirectory()))
        (self.src / REGIONS).parent.mkdir(parents=True)
        self.roots = campaign()
        for path, root in self.roots.items():
            ET.ElementTree(root).write(self.src / path)

    def check_regions(self, src, changes):
        # Expected full lists from an independent parse, changing only the two exact owner fields.
        stock = ET.parse(src / REGIONS)
        self.assertEqual(changes.tag, "ObjectTypeList")
        self.assertEqual([c.get("Name") for c in changes], ["Strategic_Region_19", "Strategic_Region_32"])
        for change, (target, faction) in zip(changes, [(32, 1), (19, 2)], strict=True):
            name = change.get("Name")
            self.assertEqual(change.tag, "ObjectTypeClass")
            self.assertEqual(change.attrib, {"Name": name, "Modify": ""})
            (component,) = change
            (fronts,) = component
            self.assertEqual((component.tag, component.attrib), (COMPONENT, {}))
            self.assertEqual(fronts.attrib, {"overwrite": ""})
            expected = stock.find(f"ObjectTypeClass[@Name='{name}']/{COMPONENT}/Fronts")
            binding = expected.find(f"Entry[RegionId='{target}']/{OWNER}{faction}")
            self.assertEqual(binding.text.strip(), "FAR_MAP_I_NORMAL_SIDE_A")
            binding.text = FAMILY
            expected.set("overwrite", "")
            self.assertEqual(canonical(fronts), canonical(expected))

    def check_instances(self, src, layers):
        stock = ET.parse(src / "xml/Instances.xml").getroot()
        self.assertEqual(layers.tag, "Instances")
        base, vale, ridge = layers
        self.assertEqual(base.get("Name"), FAMILY)
        old_base = deepcopy(stock.find(f"Instance[@Name='{package.FRONT_FAMILY}']"))
        old_base.set("Name", FAMILY)
        for alternate in old_base.iter("AlternateInstance"):
            alternate.text = alternate.text.replace(package.FRONT_FAMILY, FAMILY)
        self.assertEqual(canonical(base), canonical(old_base))
        for leaf, year, window, script in ((vale, "1916", "VALE", "A"), (ridge, "1918", "RIDGE", "B")):
            self.assertEqual(leaf.attrib, {"Name": f"{FAMILY}_{year}", "Variant": FAMILY})
            old_leaf = stock.find(f"Instance[@Name='{package.FRONT_FAMILY}_{year}']")
            values = {
                "MapFileName": "V2_THIONVILLE.ted",
                "ServerObjectFileName": f"V2_THIONVILLE_{window}_CTRL.sob",
                "ArtServerObjectFileName": f"V2_THIONVILLE_{window}_SHARED.sob",
                "PassabilityFilePrefix": f"V2_THIONVILLE_{window}_SHARED",
                "LuaMapScriptName": rf"lua\MapScripts\V2_Front{script}.lua",
                "IsDateVariation": "true",
                "PreviewLoadingTextureName": old_leaf.findtext("PreviewLoadingTextureName").strip(),
            }
            self.assertEqual(len(leaf), len(values))
            self.assertEqual({c.tag: c.text.strip() for c in leaf}, values)
        # The stock pair validator intentionally requires identical German terrain. Resolve the split
        # family on its own instead, using the original clock predictions, not years parsed from IDs.
        stock.extend(layers)
        index = variant._Instances(stock)
        family = index.resolve(FAMILY)
        self.assertEqual(index.select(family, (1914, 0, 0)), FAMILY)
        for visit, expected in ((MAY, vale), (JUNE, ridge)):
            rows = variant.forecast(src / "xml", visit, 40).rows
            self.assertEqual(
                [index.select(family, row.effective) for row in rows],
                [vale.get("Name"), vale.get("Name"), expected.get("Name")],
            )

    def readback(self, src):
        files = edge.layers(src)
        self.assertEqual(set(files), {"Data/XML/V2_TESTEdgeInstances.xml", "Data/XML/V2_TESTEdgeRegions.xml"})
        self.check_regions(src, ET.fromstring(files[edge.REGIONS]))
        self.check_instances(src, ET.fromstring(files[edge.INSTANCES]))

    def test_recipe(self):
        pins = edge.PINS
        for key, value in [
            ("extra", 1),
            ("dig", None),
            ("dig", {**edge.GROUND["dig"], "title": ""}),
            ("dig", {**edge.GROUND["dig"], "strip": [True, 82]}),
            ("dig", {**edge.GROUND["dig"], "strip": [-1, -2]}),
            ("dig", {**edge.GROUND["dig"], "strip": [-1]}),
            ("source", True),
            ("target", edge.SOURCE),
            ("target", 1.5),
            ("windows", [42, "B"]),
            ("windows", ["A", "A"]),
            ("windows", ["A", "../B"]),
            ("title", " "),
            ("description", None),
            ("subtitle", []),
            ("pins", {}),
            ("pins", dict.fromkeys(pins, "g" * 64)),
        ]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                edge.recipe({**edge.GROUND, key: value})

    def test_probe(self):
        files = edge.controls("HEAD", self.src)
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.manifest(files, "HEAD", "docs/DAILY.md")
        exact = {**edge.layers(self.src), **{package.LUA + k: v for k, v in layout.layout(advance=True).items()}}
        self.assertEqual(len(exact), 6)
        for name, body in exact.items():
            self.assertEqual(files[name], body)
        helpers = {
            edge.SCRIPTS + "V2_TEST" + suffix + ".lua"
            for suffix in ("Offer", "Finish", "Ground", "Survey", "Work", "Bounds")
        }
        base = set(package.FRONT_INPUTS) - {package.FRONT_LEAVES}
        self.assertEqual(
            set(files), base | helpers | set(exact) | {package.CONFIG, package.META, "TheGreatWar_Mod.jpg"}
        )
        self.assertNotIn(package.FRONT_LEAVES, files)
        settings = ET.fromstring(files[package.CONFIG]).find("ModConfig")
        self.assertEqual(
            {group.tag: [e.text for e in group] for group in settings},
            {
                "AdditionalInstancesXMLFiles": ["V2_TESTEdgeInstances.xml"],
                "AdditionalGameConstantsXMLFiles": ["V2_FrontAge.xml"],
                "AdditionalGameObjectXMLFiles": ["V2_TESTEdgeRegions.xml"],
            },
        )
        self.assertEqual(ET.fromstring(files[package.FRONT_AGE]).findtext(".//BattleAgeBattleCountMultiplier"), "40")
        self.assertEqual(ET.fromstring(files[package.META]).findtext("ModInfo/Name"), "V2_TEST Ground")
        self.readback_probe(files)

    def readback_probe(self, files):
        folder = package.LUA + "MapScripts/"
        self.assertNotIn(folder + "V2_TESTState.lua", files)
        for leaf, window in [("A", "VALE"), ("B", "RIDGE")]:
            script = files[folder + "V2_Front" + leaf + ".lua"].decode()
            self.assertNotIn("V2_TESTState", script)
            self.assertIn(
                f"require('MapScripts.V2_TESTGround')('{window}')\nrequire('MapScripts.V2_TESTSurvey')"
                "(require('MapScripts.V2_TESTBounds'))",
                script,
            )
            self.assertEqual("V2_TESTFinish" in script, leaf == "A")
            self.assertEqual("('offer',11,require('MapScripts.V2_TESTOffer'))" in script, leaf == "A")
        gate = files[folder + "V2_TESTFinish.lua"]
        self.assertIn(b"~= 'V2_THIONVILLE_ALLIED_1916'", gate)
        self.assertNotIn(b"FAR_20X25", gate)
        for helper in ("Offer", "Ground", "Survey", "Work", "Bounds"):
            name = f"V2_TEST{helper}.lua"
            self.assertEqual(files[folder + name], (Path("tools/lua") / name).read_bytes())

    def test_dig(self):
        with self.assertRaisesRegex(ValueError, "invalid player control"):
            edge.controls("HEAD", self.src, dig="yes")
        with self.assertRaisesRegex(ValueError, "invalid player control"):
            edge.replay("test-lua", self.src, self.src, dig=1)
        files = edge.controls("HEAD", self.src, dig=True)
        self.assertEqual(ET.fromstring(files[package.FRONT_AGE]).findtext(".//BattleAgeBattleCountMultiplier"), "11")
        self.assertEqual(ET.fromstring(files[package.META]).findtext("ModInfo/Name"), "V2_TEST Dig")
        for name, data in layout.layout(advance=False).items():
            self.assertEqual(files[package.LUA + name], data)
        for leaf in "AB":
            script = files[edge.SCRIPTS + "V2_Front" + leaf + ".lua"]
            self.assertIn(b"(require('MapScripts.V2_TESTBounds'),-14400,-8000)", script)
            self.assertEqual(b"V2_TESTFinish')('clock',11)" in script, leaf == "A")
        self.assertNotIn(edge.SCRIPTS + "V2_TESTOffer.lua", files)
        self.assertNotIn(edge.SCRIPTS + "V2_TESTCommand.lua", files)
        self.assertIn(b"~= 'V2_THIONVILLE_ALLIED_1916'", files[edge.SCRIPTS + "V2_TESTFinish.lua"])

    def test_ground_archive(self):
        layers = {"V2_THIONVILLE.ted": b"height"}
        for window in ("VALE", "RIDGE"):
            for layer in ("CTRL", "SHARED"):
                for ext in ("sob", "cpd", "gpd"):
                    name = f"V2_THIONVILLE_{window}_{layer}.{ext}"
                    layers[name] = name.encode("ascii")
        self.assertEqual(layers.keys(), edge.PINS.keys())
        source = self.enterContext(patch.object(edge.readback, "assets", return_value=layers))
        with self.assertRaisesRegex(ValueError, "unreviewed ground"):
            edge.art()
        self.enterContext(patch.object(edge, "PINS", {k: package.digest(v) for k, v in layers.items()}))
        folder = Path(self.enterContext(TemporaryDirectory(dir=package.ROOT)))
        self.enterContext(patch.object(package, "WORK", folder))
        controls = edge.controls("HEAD", self.src)
        with (
            patch.object(edge, "controls", return_value=controls),
            patch.dict(controls, {"Data/ART/hidden.ted": b"other"}),
            self.assertRaisesRegex(ValueError, "unexpected bundled art"),
        ):
            edge.files("HEAD", self.src)
        for dig in (False, True):
            with self.subTest(dig=dig):
                self.check_archive(folder, layers, dig=dig)
        for other in (dict(list(layers.items())[1:]), {**layers, "other.ted": b"other"}):
            source.return_value = other
            with self.assertRaisesRegex(ValueError, "unreviewed ground"):
                edge.art()

    def check_archive(self, folder, layers, *, dig):
        mode = "dig" if dig else "ground"
        out = folder / mode
        out.mkdir()
        src = folder / "game/ModTools/src"
        with (
            patch.object(edge, "replay") as replay,
            patch.object(edge, "files", wraps=edge.files) as files,
            patch.object(edge, "layers", return_value=edge.layers(self.src)),
        ):
            pin = package.ground_archive("HEAD", out, "test-lua", dig=dig)
        root = out / "V2_TEST"
        self.assertEqual(pin[0], Path(mode, f"V2-TEST-{mode}-HEAD.zip"))
        files.assert_called_once_with("HEAD", src, dig=dig)
        replay.assert_called_once_with("test-lua", root, src, dig=dig)
        self.assertEqual((out / "INSTALL.md").read_bytes(), Path("docs/tests/ground.md").read_bytes())
        art = package.readback(root / "Data/Art/Maps")
        self.assertEqual(len(art), 13)
        for name, data in layers.items():
            directory = "" if name.endswith(".ted") else "ServerObjects/" if name.endswith(".sob") else "Passability/"
            self.assertEqual(art[directory + name], data)
        with self.assertRaises(ValueError):
            package.original(pin)

    def test_synthetic(self):
        before = {p: p.read_bytes() for p in self.src.rglob("*") if p.is_file()}
        self.readback(self.src)
        self.assertEqual(before, {p: p.read_bytes() for p in self.src.rglob("*") if p.is_file()})

    @unittest.skipUnless("TWWF_SKIRMISH_SAMPLE" in os.environ, "private ModTools not provisioned")
    def test_private(self):
        src = Path(os.environ["TWWF_SKIRMISH_SAMPLE"]) / "ModTools/src"
        self.readback(src)
        lua = Path(os.environ.get("TWWF_CHECK_ENV", package.WORK / "checks")) / "usr/bin/lua5.1"
        self.assertTrue(lua.is_file(), lua)
        for dig in (False, True):
            folder = self.src / ("dig" if dig else "ground")
            package.stage(folder, edge.controls("HEAD", src, dig=dig))
            edge.replay(lua, folder, src, dig=dig)

    def reject(self, root, message, path=REGIONS):
        ET.ElementTree(root).write(self.src / path)
        with self.assertRaisesRegex(ValueError, message):
            edge.layers(self.src)

    def test_leaf_overrides(self):
        path = "xml/Instances.xml"
        for tag in ("ServerObjectFileName", "PassabilityFilePrefix"):
            with self.subTest(tag=tag):
                root = deepcopy(self.roots[path])
                leaf = root.find(f"Instance[@Name='{package.FRONT_FAMILY}_1916']")
                ET.SubElement(leaf, tag).text = "other"
                self.reject(root, f"unexpected leaf override: {tag}", path)

    def test_region_identity(self):
        for name in ("other", "strategic_region_32", "Strategic_Region_20"):
            with self.subTest(name=name):
                root = deepcopy(self.roots[REGIONS])
                region = root.find("ObjectTypeClass[@Name='Strategic_Region_32']")
                if name == "Strategic_Region_20":
                    # Swap only the names, preserving a valid graph of region IDs.
                    root.find(f"ObjectTypeClass[@Name='{name}']").set("Name", region.get("Name"))
                    message = "wrong region for Strategic_Region_32"
                else:
                    message = "missing exact Strategic_Region_32"
                region.set("Name", name)
                self.reject(root, message)

    def test_region_attributes(self):
        for tag in (COMPONENT, "Fronts"):
            with self.subTest(tag=tag):
                root = deepcopy(self.roots[REGIONS])
                root.find(f"ObjectTypeClass[@Name='Strategic_Region_19']//{tag}").set("append", "")
                self.reject(root, f"unexpected {tag} attributes")

    def test_reciprocal_bindings(self):
        # Keep the graph valid for forecast, but bypass the stock alias or flip both endpoints.
        for flip, message in ((False, "unexpected layout for 19 -> 32"), (True, "wrong Thionville orientation")):
            with self.subTest(flip=flip):
                root = deepcopy(self.roots[REGIONS])
                for source, target, owner in ((19, 32, 1), (32, 19, 2)):
                    region = root.find(f"ObjectTypeClass[@Name='Strategic_Region_{source}']")
                    entry = region.find(f"{COMPONENT}/Fronts/Entry[RegionId='{target}']")
                    allied = entry.find(f"{OWNER}{owner}")
                    if flip:
                        other = entry.find(f"{OWNER}{3 - owner}")
                        allied.text, other.text = other.text, allied.text
                        for faction in (1, 2):
                            marker = entry.find(f"StartMarkerIndexAsFaction{faction}")
                            marker.text = str(1 - int(marker.text))
                    else:
                        allied.text = package.FRONT_FAMILY
                self.reject(root, message)

    def test_refusals(self):
        instances = self.roots["xml/Instances.xml"]
        for name in (FAMILY, FAMILY + "_1916", FAMILY + "_1918"):
            clash = ET.SubElement(instances, "Instance", Name=name.lower())
            ET.ElementTree(instances).write(self.src / "xml/Instances.xml")
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "already exists"):
                edge.layers(self.src)
            instances.remove(clash)
        ET.ElementTree(instances).write(self.src / "xml/Instances.xml")
        front = f"ObjectTypeClass[@Name='Strategic_Region_32']/{COMPONENT}/Fronts"
        for path, field, value in (
            (REGIONS, front + "/Entry[RegionId='19']/StartMarkerIndexAsFaction2", "0"),
            (REGIONS, front + "/Entry[RegionId='19']/InstanceForOwnerAsFaction2", "FAR_MAP_I_NORMAL_SIDE_B"),
            ("xml/GameConstants.xml", ".//BattleAgeBattleCountMultiplier", "40"),
            ("xml/Instances.xml", f"Instance[@Name='{package.FRONT_FAMILY}']//StartDay", "1"),
        ):
            root = self.roots[path]
            node = root.find(field)
            old, node.text = node.text, value
            ET.ElementTree(root).write(self.src / path)
            with self.subTest(field=field), self.assertRaises(ValueError):
                edge.layers(self.src)
            node.text = old
            ET.ElementTree(root).write(self.src / path)


load_tests = registered(Edge)
