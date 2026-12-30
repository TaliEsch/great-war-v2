"""A single skirmish leaf, not an artillery or renderer change."""

import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch

from tools import finish
from tools.twwf import impact_test as trial
from tools.twwf import package as pkg
from tools.twwf.tests import read_tracked, registered


class ImpactTest(unittest.TestCase):
    def test_branch_and_extract(self):
        self.assertEqual(finish.parse_args(["--TEST", "impacts"]).winner, "impacts")
        with patch.object(pkg, "snapshot", read_tracked()):
            files = trial.payload("a" * 40)
        self.assertEqual(set(files), {pkg.META, pkg.ART, pkg.CONFIG, trial.SAMPLE, trial.XML, trial.SCARS})
        self.assertEqual(files[trial.SCARS], (Path("mod") / trial.SCARS).read_bytes())
        self.assertEqual(ET.fromstring(files[pkg.META]).findtext("ModInfo/Name"), "V2_TEST impacts")
        (patch_node,) = list(ET.fromstring(files[trial.XML]))
        self.assertEqual(patch_node.attrib, {"Name": "FAR_30x22_MAP_01_1918", "Modify": ""})
        (script,) = list(patch_node)
        self.assertEqual((script.tag, script.text), ("LuaMapScriptName", r"lua\MapScripts\V2_TESTImpacts.lua"))
        with tempfile.TemporaryDirectory() as td:
            target = Path(td) / "kit"
            pkg.stage(target, files)
            trial.validate(target, None)
            (target / "Data/XML/extra.xml").write_bytes(b"<Instances/>")
            with self.assertRaises(ValueError):
                trial.validate(target, None)

    def test_refuse_wrong_leaf_or_parent(self):
        with tempfile.TemporaryDirectory() as td:
            src = Path(td)
            xml = src / "xml/Instances.xml"
            xml.parent.mkdir()
            script = src / "lua/lua/MapScripts/FAR_20x22_MAP_03.lua"
            script.parent.mkdir(parents=True)
            script.write_bytes(
                b"function GamePhaseStarted_Handler(data) end\n"
                b'Register_Global_Signal("GamePhaseStarted", GamePhaseStarted_Handler)'
            )
            root = ET.Element("Instances")
            base = ET.SubElement(root, "Instance", Name=trial.SKIRMISH, Variant="Base_SimpleRTS_Skirmish_Instance")
            ET.SubElement(base, "LuaMapScriptName").text = trial.STOCK
            leaf = ET.SubElement(root, "Instance", Name=trial.LEAF, Variant=trial.SKIRMISH)
            xml.write_bytes(ET.tostring(root))
            trial.check_stock(src)
            for changed in (base, leaf):
                original = changed.attrib["Variant"]
                changed.set("Variant", "other")
                xml.write_bytes(ET.tostring(root))
                with self.assertRaises(ValueError):
                    trial.check_stock(src)
                changed.set("Variant", original)
            ET.SubElement(leaf, "LuaMapScriptName").text = trial.STOCK
            xml.write_bytes(ET.tostring(root))
            with self.assertRaises(ValueError):
                trial.check_stock(src)


load_tests = registered(ImpactTest)
