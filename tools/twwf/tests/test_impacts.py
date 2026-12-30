"""A single skirmish leaf, not an artillery or renderer change."""

import os
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch

from tools import finish
from tools.twwf import impact_test as trial
from tools.twwf import package as pkg
from tools.twwf.tests import isolated_finish, read_tracked, registered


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

    def test_seal_impacts(self):
        rev = "c" * 40
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            (root / "work").mkdir()
            with isolated_finish(
                pkg,
                root,
                rev,
                extra_patches=(
                    patch.object(trial, "check_stock"),
                    patch.object(trial.game_data, "check_xml"),
                    patch.object(trial, "subprocess"),
                ),
            ) as (work, source, (stock, xml, replay)):
                relative, sha = finish.build(winner="impacts", scale=None)
            source.assert_called_once_with(trial.GUIDE)
            archive = work / relative
            self.assertEqual(archive.name, f"V2-TEST-impacts-{rev[:12]}.zip")
            self.assertEqual(pkg.digest(archive.read_bytes()), sha)
            staged = archive.parent / pkg.TEST_ROOT
            stock.assert_called_once_with(work / "game/ModTools/src")
            xml.assert_called_once_with(staged, work / "game/ModTools/src")
            lua = Path(os.environ.get("TWWF_CHECK_ENV", work / "checks")) / "usr/bin/lua5.1"
            replay.run.assert_called_once_with(
                [str(lua), "tools/lua/test_impacts.lua", str(staged / trial.SAMPLE), str(staged / trial.SCARS)],
                cwd=root,
                check=True,
            )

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
            original_lua = script.read_bytes()
            for fragment in original_lua.splitlines():
                script.write_bytes(fragment)
                with self.assertRaises(ValueError):
                    trial.check_stock(src)
            script.write_bytes(original_lua)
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

        sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
        if sample:
            trial.check_stock(Path(sample) / "ModTools/src")


load_tests = registered(ImpactTest)
