"""Registration and negative controls without an export, game or archive."""

import unittest
from pathlib import Path
from unittest.mock import patch
from xml.etree import ElementTree as ET

from tools.twwf import breach, package
from tools.twwf.tests import registered


def sources(_rev, names):
    return {k: Path(k).read_bytes() for k in names}


class Breach(unittest.TestCase):
    def setUp(self):
        self.layers = {
            f"{package.LUA}TrenchTemplates/{breach.STEM}_TMP_SOUTH_000{suffix}.lua": b"return {\n\n}\n"
            for suffix in ("", "_PLAYER")
        }
        self.enterContext(patch.object(package, "snapshot", sources))
        self.baked = self.enterContext(patch.object(breach.advance, "baked", return_value=self.layers))

    def test_single_skirmish(self):
        files = breach.payload("sample")
        self.baked.assert_called_once_with(
            package.WORK / "network",
            Path(breach.PINS).read_bytes(),
            Path(breach.PLAN).read_bytes(),
            package.WORK / "game/ModTools/src",
        )
        entries = ET.fromstring(files[package.CONFIG]).findall(".//Entry")
        self.assertEqual([e.text for e in entries], ["V2_Breach.xml", "V2_Parapet.xml"])
        (field,) = ET.fromstring(files[breach.FIELD])
        self.assertEqual(field.attrib["Name"], breach.STEM)
        self.assertEqual(field.findtext("LuaMapScriptName"), rf"lua\MapScripts\{breach.STEM}.lua")
        body = files[breach.route.SCRIPTS + breach.STEM + ".lua"]
        self.assertIn(b"MapData.UsePLayerTenchData = false", body)
        self.assertIn(b"'ALLIED', 2)", body)
        self.assertTrue(body.endswith(b"require('MapScripts.V2_TESTBreach')(instance)\n"))
        order, receipt = ET.fromstring(files[breach.ORDER])
        self.assertEqual([order.get("Name"), receipt.get("Name")], ["V2_TURN_AT_X", "V2_X_RESTORED"])
        self.assertEqual(order.findtext(".//OnHardChoiceCompletionPaneChoice01Continue"), "V2_X_TURN_CONFIRM")
        self.assertEqual(receipt.findtext(".//OnHardChoicePaneChoice01"), "V2_X_CHECK")
        self.assertEqual(receipt.findtext(".//OnHardChoiceCompletionPaneChoice01Continue"), "V2_X_CHECK_CONFIRM")
        self.assertEqual(receipt.findtext(".//OnHardChoicePaneChoice02"), "V2_X_STOP")
        words = {r[0]: r[3] for r in package.rows(files)[1:]}
        self.assertIn("lost", words["TEXT_V2_BREACH_CONFIRM"])
        self.assertIn("1 Supply", words["TEXT_V2_CHECK_CONFIRM"])
        self.assertFalse(any("Campaign" in k or "V2_Front" in k for k in files))

    def test_refuse_friendly_offer(self):
        for key in self.layers:
            with patch.dict(self.layers, {key: b"return {{}}"}), self.assertRaisesRegex(ValueError, "friendly preseed"):
                breach.payload("sample")

    def test_reject_drift(self):
        with self.assertRaisesRegex(ValueError, "uncommitted"):
            breach.entry(b"changed")
        data = sources(None, ["mod/" + breach.FIELD, "mod/" + breach.ORDER, breach.WORDS])
        data[breach.WORDS] = data[breach.WORDS].split(b"TEXT_V2_CHECK_TITLE")[0]
        with self.assertRaisesRegex(ValueError, "missing order text"):
            breach.bindings(data)


load_tests = registered(Breach)
