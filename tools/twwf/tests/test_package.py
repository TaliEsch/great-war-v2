import codecs
import re
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from xml.etree import ElementTree as ET
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile

from tools.twwf import package
from tools.twwf.package import CSV, FIELDS, META, compare, compose, rows, stage


def sample(names):
    return {
        META: b"<GreatWarMods><ModInfo><VersionLow>4</VersionLow><Description/></ModInfo></GreatWarMods>",
        "TheGreatWar_Mod.jpg": b"solo",
        CSV: ("ID,English\r\n" + "".join(f"T_{n},{n}\r\n" for n in names)).encode("utf-16"),
        FIELDS: ("<Instances>" + "".join(f'<Instance Name="{n}"/>' for n in names) + "</Instances>").encode(),
        **{k: k.encode() for k in names},
    }


class MergeTest(unittest.TestCase):
    def test_english_fallback_table(self):
        text = {"TEXT_Z": 'Crête, "north"', "TEXT_A": "Bridge"}
        encoded = package.english_table(text)
        self.assertTrue(encoded.startswith(codecs.BOM_UTF16))
        header, row_z, row_a = rows({CSV: encoded})
        self.assertEqual(len(header), 23)
        self.assertEqual(
            ",".join(header),
            "TEXT ID,AUDIO TAG,CHARACTER,ENGLISH,UNITED_KINGDOM,GERMAN,FRENCH,SPANISH,ITALIAN,JAPANESE,"
            "KOREAN,CHINESE,RUSSIAN,POLISH,THAI,CZECH,TURKISH,PORTUGUESE,HUNGARIAN,DUTCH_NL,ARABIC,"
            "ROMANIAN,CHINESE_TAIWAN",
        )
        self.assertEqual(row_z, ["TEXT_Z", "", "", *([text["TEXT_Z"]] * 20)])
        self.assertEqual(row_a, ["TEXT_A", "", "", *([text["TEXT_A"]] * 20)])

    def test_preserve_cards(self):
        first, second, all_three = sample("AB"), sample("C"), sample("ABC")
        compare(all_three, first, second)
        for row in [{CSV: sample("CAB")[CSV]}, {FIELDS: sample("CBA")[FIELDS]}, {"B": b"D"}, {"extra": b""}]:
            with self.assertRaises(ValueError):
                compare(all_three | row, first, second)

    def test_new_manager_and_unchanged_cards(self):
        a, b = sample("A"), sample("B")
        files = compose(a, b, b"combined", "Both", "6")
        self.assertEqual((a, b), (sample("A"), sample("B")))
        self.assertEqual(files["TheGreatWar_Mod.jpg"], b"combined")
        meta = ET.fromstring(files[META]).find("ModInfo")
        self.assertEqual((meta.findtext("Description"), meta.findtext("VersionLow")), ("Both", "6"))
        self.assertEqual(rows(files), rows(sample("AB")))
        self.assertEqual([entry.get("Name") for entry in ET.fromstring(files[FIELDS])], ["A", "B"])

    def test_never_overlay(self):
        a, b = sample("A"), sample("B")
        for conflict in [
            a,
            {CSV: a[CSV]},
            {FIELDS: a[FIELDS]},
            {"A": b"changed"},
            {"a": b"alias"},
            {CSV: "Other,Heading\r\nT_B,B\r\n".encode("utf-16")},
        ]:
            with self.assertRaises(ValueError):
                compose(a, b | conflict, b"combined", "Both", "6")

    def test_fresh_tree_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "V2"
            with self.assertRaises(ValueError):
                stage(root, {"../outside": b"no"})
            self.assertFalse((root.parent / "outside").exists())
            stage(root, sample("A"))
            with self.assertRaises(FileExistsError):
                stage(root, sample("B"))


class DailyPair(unittest.TestCase):
    def setUp(self):
        self.sources = [sample(key) for key in ("A", "B")]
        for kit in self.sources:
            kit[CSV] = package.english_table(dict(rows(kit)[1:]))
            kit[META] = kit[META].replace(b"<ModInfo>", b"<ModInfo><VersionHigh>0</VersionHigh>")
            kit[META] = kit[META].replace(b"<Description/>", b"<Description/><ModTypeText>field</ModTypeText>")
            kit[package.CONFIG] = (
                b"<ModConfigs><ModConfig><AdditionalInstancesXMLFiles>"
                b"<Entry>V2_Fields.xml</Entry></AdditionalInstancesXMLFiles></ModConfig></ModConfigs>"
            )


class DepotTest(DailyPair):
    def setUp(self):
        super().setUp()
        self.pair = compose(*self.sources, b"art", "Quote first", "6")
        self.files = package.depot_daily("HEAD", self.pair)

    def verify(self, files):
        package.verify_depot(files, self.pair, *self.sources, "HEAD")

    def test_single_request_and_localized_quote(self):
        self.verify(self.files)
        self.assertEqual(set(self.files) - set(self.pair), {"Data/XML/V2_Depot.xml"})
        self.assertEqual(
            rows(self.files), [*rows(self.pair), ["TEXT_V2_DEPOT_1", "", "", *(["V2 Depot I (2 turns)"] * 20)]]
        )
        self.assertEqual(ET.fromstring(self.pair[META]).findtext("ModInfo/VersionLow"), "6")
        entries = ET.fromstring(self.files[package.CONFIG]).findall("ModConfig/*/Entry")
        self.assertEqual([e.text for e in entries], ["V2_Fields.xml", "V2_Depot.xml"])
        (obj,) = ET.fromstring(self.files[package.DEPOT])
        self.assertEqual(obj.attrib, {"Name": "STRATEGIC_STRUCTURE_Supply_Depot_01", "Modify": ""})
        self.assertEqual(obj.findtext("EncyclopediaComponent/ObjectNameTextID"), "TEXT_V2_DEPOT_1")
        self.assertEqual(obj.findtext("StrategicStructureComponent/TurnsToBuild"), "2")

    def test_reject_changed_committed_request(self):
        key = "mod/" + package.DEPOT
        for old, new in (
            (b"_01", b"_02"),
            (b"Modify", b"Variant"),
            (b"DEPOT_1", b"DEPOT_2"),
            (b">2<", b">1<"),
            (b"</TurnsToBuild>", b"</TurnsToBuild><RegionSupplyCapModifier>800</RegionSupplyCapModifier>"),
        ):
            blob = self.files[package.DEPOT].replace(old, new)
            with (
                self.subTest(old=old),
                patch.object(package, "snapshot", return_value={key: blob}),
                self.assertRaises(ValueError),
            ):
                package.depot_daily("HEAD", self.pair)

    def test_reject_collisions_and_malformed_text(self):
        for path in (package.DEPOT, package.DEPOT.lower()):
            with self.assertRaises(ValueError):
                package.depot_daily("HEAD", self.pair | {path: b"other"})
        header, first, second = rows(self.pair)
        for line in (first[:-1], ["text_v2_depot_1", *first[1:]], [*first[:-1], "V2 Depot I (2 turns)"]):
            with self.assertRaises(ValueError):
                package.depot_daily("HEAD", self.pair | {CSV: package.encode_rows([header, line, second])})

    def test_reject_tampered_readback(self):
        for key in self.files:
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.verify({k: v for k, v in self.files.items() if k != key})
        lines = rows(self.files)
        lines[-1][-1] = "V2 Depot I (1 turn)"
        for key, data in (
            (package.CONFIG, self.files[package.CONFIG].replace(b"V2_Depot.xml", b"V2_Supply.xml")),
            (META, self.files[META].replace(b"GENERAL", b"SKIRMISH")),
            (META, self.files[META].replace(b">10<", b">9<")),
            (CSV, package.encode_rows(lines)),
            (CSV, package.encode_rows(lines[:-1])),
            (package.SUPPLY, b"extra"),
            (package.FRONT_AGE, b"extra"),
            ("A", b"replacement"),
            (FIELDS, self.sources[0][FIELDS]),
            ("TheGreatWar_Mod.jpg", b"replacement"),
            (package.DEPOT, self.files[package.DEPOT].replace(b">2<", b">3<")),
        ):
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.verify(self.files | {key: data})


class FrontTest(DailyPair):
    def setUp(self):
        super().setUp()
        self.files = package.front_daily("HEAD", *self.sources, b"daily", "Test")

    def test_no_collision_or_ragged_text(self):
        first, second = self.sources
        for path in (*package.FRONT_INPUTS, *map(str.lower, package.FRONT_INPUTS)):
            with self.subTest(path=path), self.assertRaises(ValueError):
                package.front_daily("HEAD", first | {path: b"other"}, second, b"daily", "Test")
        for kit in self.sources:
            kit[CSV] = package.encode_rows([row[:2] for row in rows(kit)])
        with self.assertRaises(ValueError):
            package.front_daily("HEAD", first, second, b"daily", "Test")

    def test_missing_registration_or_constant(self):
        for missing in (package.CONFIG, *package.FRONT_INPUTS):
            files = self.files.copy()
            del files[missing]
            with self.subTest(missing=missing), self.assertRaises(ValueError):
                package.verify_front(files, *self.sources, "HEAD")

    def test_one_scalar_and_two_script_bindings(self):
        package.verify_front(self.files, *self.sources, "HEAD")
        self.assertEqual(set(self.files) - set(self.sources[0]) - set(self.sources[1]), set(package.FRONT_INPUTS))
        self.assertEqual(rows(self.files), rows(self.sources[0]) + rows(self.sources[1])[1:])
        self.assertNotIn(package.SUPPLY, self.files)
        for key, before, after in (
            (package.FRONT_AGE, b"40", b"11"),
            (package.FRONT_AGE, b"BattleAgeBattleCountMultiplier", b"StrategicPurchaseSupplyCostResources"),
            (package.FRONT_LEAVES, b"_1918", b"_1916"),
            (package.FRONT_LEAVES, b"FrontB", b"FrontA"),
            (package.FRONT_LEAVES, b"Modify", b"Variant"),
            (package.CONFIG, b"V2_FrontAge.xml", b"V2_Supply.xml"),
            (package.CONFIG, b"V2_FrontLeaves.xml", b"V2_Fields.xml"),
            (META, b"GENERAL", b"SKIRMISH"),
            (META, b">9<", b">7<"),
        ):
            tampered = self.files[key].replace(before, after)
            with self.subTest(key=key, before=before), self.assertRaises(ValueError):
                package.verify_front(self.files | {key: tampered}, *self.sources, "HEAD")

    def test_no_swapped_or_missing_witness(self):
        for key in package.FRONT_INPUTS:
            with self.subTest(key=key), self.assertRaises(ValueError):
                package.verify_front(self.files | {key: b"<empty/>"}, *self.sources, "HEAD")

    def test_preserves_pinned_field_files_and_rejects_additions(self):
        for diff in (
            {"A": b"new"},
            {CSV: self.sources[0][CSV]},
            {"Data/XML/extra.xml": b""},
            {FIELDS: self.sources[1][FIELDS]},
        ):
            with self.assertRaises(ValueError):
                package.verify_front(self.files | diff, *self.sources, "HEAD")


class FinishTest(unittest.TestCase):
    def test_test_only_exact_members_and_modes(self):
        for winner in ("attacker", "defender"):
            for scale in (1, 2):
                files = package.finish_files("HEAD", winner=winner, scale=scale)
                helper = package.LUA + "MapScripts/V2_TESTFinish.lua"
                state = package.LUA + "MapScripts/V2_TESTState.lua"
                self.assertEqual(
                    set(files), {*package.FRONT_INPUTS, META, package.CONFIG, helper, state, "TheGreatWar_Mod.jpg"}
                )
                self.assertEqual(files[state], Path(package.TEST_STATE).read_bytes())
                self.assertEqual(files[helper], Path(package.TEST_SCRIPT).read_bytes())
                self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), f"V2_TEST {winner} {scale}")
                links = ET.fromstring(files[package.CONFIG]).find("ModConfig")
                self.assertEqual([e.text for e in links.findall("*/Entry")], ["V2_FrontAge.xml", "V2_FrontLeaves.xml"])
                for name in package.FRONT_INPUTS:
                    expected = (Path("mod") / name).read_bytes()
                    if name.endswith(("FrontA.lua", "FrontB.lua")):
                        expected += b"\nrequire('MapScripts.V2_TESTState')\n"
                    if name.endswith("FrontA.lua"):
                        expected += f"\nrequire('MapScripts.V2_TESTFinish')('{winner}',{scale})\n".encode()
                    self.assertEqual(files[name], expected)
                with self.assertRaisesRegex(ValueError, "TEST content"):
                    package.manifest(files, "HEAD", "docs/DAILY.md")
        for winner, scale in [("wrong", 1), ("attacker", True), ("defender", 0), ("attacker", 3)]:
            with self.assertRaises(ValueError):
                package.finish_files("HEAD", winner=winner, scale=scale)

    def test_clock_is_a_matched_pair_without_winner_selection(self):
        kits = [package.finish_files("HEAD", winner="clock", scale=n) for n in (11, 40)]
        for files, n in zip(kits, (11, 40), strict=True):
            age = ET.fromstring(files[package.FRONT_AGE])
            self.assertEqual(age.findtext("GameConstantsClass/BattleAgeBattleCountMultiplier"), str(n))
            self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), f"V2_TEST clock {n}")
            self.assertIn(f"('clock',{n})".encode(), files[package.LUA + "MapScripts/V2_FrontA.lua"])
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.manifest(files, "HEAD", "docs/DAILY.md")
        self.assertEqual(
            {k for k in kits[0] if kits[0][k] != kits[1][k]},
            {package.FRONT_AGE, META, "TheGreatWar_Mod.jpg", package.LUA + "MapScripts/V2_FrontA.lua"},
        )
        for mode, value in (("clock", 1), ("attacker", 40), ("clock", 11.0), ("clock", 39)):
            with self.assertRaises(ValueError):
                package.finish_files("HEAD", winner=mode, scale=value)

    def test_only_hq_loads_the_command_callback(self):
        for n in (11, 40):
            clock = package.finish_files("HEAD", winner="clock", scale=n)
            files = package.finish_files("HEAD", winner="hq", scale=n)
            helper = package.LUA + "MapScripts/V2_TESTCommand.lua"
            a = package.LUA + "MapScripts/V2_FrontA.lua"
            self.assertNotIn(helper, clock)
            self.assertEqual(files.keys(), clock.keys() | {helper})
            self.assertEqual(files[helper], Path(package.TEST_COMMAND).read_bytes())
            self.assertEqual({k for k in clock if clock[k] != files[k]}, {a, META, "TheGreatWar_Mod.jpg"})
            expected = f"('hq',{n},require('MapScripts.V2_TESTCommand'))\n"
            self.assertTrue(files[a].endswith(expected.encode()))
            self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), f"V2_TEST hq {n}")
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.manifest(files, "HEAD", "docs/DAILY.md")
        for bad in (1, 2, 11.0, 39):
            with self.assertRaises(ValueError):
                package.finish_files("HEAD", winner="hq", scale=bad)

    def test_offer_requires_unscaled_stock_opening(self):
        clock = package.finish_files("HEAD", winner="clock", scale=11)
        files = package.finish_files("HEAD", winner="offer", scale=11)
        helper = package.LUA + "MapScripts/V2_TESTOffer.lua"
        entry = package.LUA + "MapScripts/V2_FrontA.lua"
        self.assertEqual(files.keys() - clock.keys(), {helper})
        self.assertEqual(files[helper], Path(package.TEST_OFFER).read_bytes())
        self.assertEqual({k for k in clock if clock[k] != files[k]}, {META, "TheGreatWar_Mod.jpg", entry})
        self.assertTrue(files[entry].endswith(b"('offer',11,require('MapScripts.V2_TESTOffer'))\n"))
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.manifest(files, "HEAD", "docs/DAILY.md")
        for bad in (1, 11.0, 40):
            with self.assertRaises(ValueError):
                package.finish_files("HEAD", winner="offer", scale=bad)

    def test_wallet_isolated_from_campaign(self):
        stem, *pin = package.KITS["belleau"]
        entry = package.LUA + f"MapScripts/{stem}.lua"
        art = "Data/Art/example.ted"
        files = sample([entry, art])
        files[META] = b"<GreatWarMods><ModInfo><Name/><Description/></ModInfo></GreatWarMods>"
        with tempfile.TemporaryDirectory(dir=package.ROOT) as tmp, patch.object(package, "WORK", Path(tmp).resolve()):
            out = package.WORK / "build"
            out.mkdir()
            with patch.object(package, "original", return_value=files.copy()) as load:
                sealed = package.wallet_archive(
                    "HEAD", out, lambda folder: self.assertEqual(folder, out / package.TEST_ROOT)
                )
                load.assert_called_once_with(tuple(pin), stem=stem)
            self.assertTrue(sealed[0].name.startswith("V2-TEST-wallet-"))
            with ZipFile(package.WORK / sealed[0]) as archive:
                self.assertEqual(archive.read("INSTALL.md"), Path(package.WALLET_GUIDE).read_bytes())
                self.assertEqual(archive.getinfo(package.TEST_ROOT + "/" + art).compress_type, ZIP_DEFLATED)
            with self.assertRaises(ValueError):
                package.original(sealed)
            result = package.readback(out / package.TEST_ROOT)
            helper = package.LUA + "MapScripts/V2_TESTWallet.lua"
            self.assertEqual(set(result), {*files, helper})
            self.assertEqual(result[helper], Path(package.TEST_WALLET).read_bytes())
            self.assertEqual(result[entry], files[entry] + b"\nrequire('MapScripts.V2_TESTWallet')\n")
            self.assertEqual(result[FIELDS], files[FIELDS])
            self.assertEqual(ET.fromstring(result[META]).findtext("ModInfo/Name"), "V2_TEST wallet")
            with self.assertRaises(ValueError):
                package.player_only(result)

    def test_no_leak_into_normal_builds(self):
        for key, value in [
            ("V2_TEST/file", b""),
            ("MapScripts/v2_testFINISH.Lua", b""),
            ("ordinary.lua", Path(package.TEST_STATE).read_bytes()),
            ("ordinary.lua", Path(package.TEST_WALLET).read_bytes()),
            ("ordinary.lua", Path(package.TEST_COMMAND).read_bytes()),
            ("ordinary.lua", Path(package.TEST_OFFER).read_bytes()),
            ("ordinary.lua", b"HARDCHOICE_AI_SURRENDER_AS_GERMANS_00"),
            ("normal.xml", "V2_TestFinish".encode("utf-16")),
            ("ordinary.lua", b"PGServer.Kill_Object"),
            ("valid.lua", b"Force_Team_Win"),
            ("valid.lua", b"Force_Team_Loss"),
            ("valid.lua", b"require('KillHQ')"),
            ("valid.lua", b"Client_Set_Victory_Scale"),
            ("valid.lua", b"objective.main_timer_count = 45"),
        ]:
            with self.subTest(key=key, value=value), self.assertRaisesRegex(ValueError, "TEST content"):
                package.archive_check({key: value}, None, "V2-daily.zip", self.fail)

    def test_test_archive_not_installable_as_daily(self):
        with tempfile.TemporaryDirectory(dir=package.ROOT) as tmp, patch.object(package, "WORK", Path(tmp).resolve()):
            out = package.WORK / "build"
            out.mkdir(parents=True)
            seen = []
            pin = package.finish_archive("HEAD", out, winner="attacker", scale=2, validate=seen.append)
            self.assertEqual(seen, [out / "V2_TEST"])
            self.assertTrue(pin[0].name.startswith("V2-TEST-attacker-2-"))
            with self.assertRaises(ValueError):
                package.original(pin)


class ScratchArchive(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.work = Path(tmp.name).resolve()
        setting = patch.multiple(package, WORK=self.work, ROOT=self.work)
        setting.start()
        self.addCleanup(setting.stop)
        self.files = sample("A")
        self.files["Data/Art/fixture.tga"] = b"image"
        self.files[FIELDS] = (
            b'<Instances><Instance Name="A"><IsMultiplayerMap>false</IsMultiplayerMap>'
            b"<MapFileName>A.ted</MapFileName></Instance></Instances>"
        )
        self.files.update({f"Data/file{n}": b"fixture" for n in range(18 - len(self.files))})
        self.members = package.payload(self.files) | {"INSTALL.md": b"test", "REVISION.txt": b"fixture"}
        self.members["SHA256SUMS"] = package.checksums(self.members)

    def fixture(self, members, *, duplicate=False):
        """Pin even malformed archives so the decoder must reject their contents."""
        path = self.work / "fixture.zip"
        with ZipFile(path, "w") as z:
            for name, data in members.items():
                z.writestr(name, data)
            if duplicate:
                with self.assertWarns(UserWarning):
                    z.writestr("INSTALL.md", b"duplicate")
        return path.name, package.digest(path.read_bytes())


class ArchiveTest(ScratchArchive):
    def test_stem_and_round_trip(self):
        out = self.work / "new"
        out.mkdir()
        pin = package.archive_check(
            self.members, out, "a.zip", lambda root: self.assertEqual(package.readback(root), self.files)
        )
        with ZipFile(out / "a.zip") as archive:
            self.assertEqual(archive.getinfo("V2/Data/Art/fixture.tga").compress_type, ZIP_DEFLATED)
            self.assertEqual(archive.getinfo("INSTALL.md").compress_type, ZIP_STORED)
            for item in archive.infolist():
                self.assertEqual(item.external_attr, 0o100600 << 16, item.filename)
        self.assertEqual(package.original(pin, stem="A"), self.files)
        with self.assertRaises(ValueError):
            package.original(pin, stem="B")

    def test_malformed_members(self):
        for update, duplicate in [({"SHA256SUMS": b"bad"}, False), ({"extra": b""}, False), ({}, True)]:
            pin = self.fixture(self.members | update, duplicate=duplicate)
            with self.assertRaises(ValueError):
                package.original(pin)

    def test_linked_archives(self):
        name, digest = self.fixture(self.members)
        archive = self.work / name
        (self.work / "link").symlink_to(archive)
        with self.assertRaises(ValueError):
            package.original(("link", digest))
        (self.work / "copy").hardlink_to(archive)
        with self.assertRaises(ValueError):
            package.original((name, digest))

    def test_validate_cannot_change_extraction(self):
        out = self.work / "new"
        out.mkdir()
        with self.assertRaisesRegex(ValueError, "snapshot changed"):
            package.archive_check(self.members, out, "a.zip", lambda root: (root / META).write_bytes(b"changed"))
        self.assertFalse((out / "a.zip").exists())

    def test_output_boundary_before_writing(self):
        out = self.work / "new"
        out.mkdir()
        for name in ("../bad.zip", "sub/file.zip", "/absolute.zip", "not-an-archive"):
            with self.assertRaises(ValueError):
                package.archive_check(self.members, out, name, self.fail)
        with patch.object(package, "WORK", self.work / "elsewhere"), self.assertRaises(ValueError):
            package.archive_check(self.members, out, "safe.zip", self.fail)
        self.assertFalse(list(out.iterdir()))


class ObserverTest(unittest.TestCase):
    def test_observer_config_formatting(self):
        flags = b"return { enabled = true,\n effects = false,\n receipt = false, }"
        package._observer_flags(flags, enabled=True, receipt=False)
        for bad in (
            flags.replace(b"effects = false", b"effects = true"),
            flags + flags,
            flags + b"\ncfg.effects = true\n",
            flags.replace(b"}", b"effects = not false, }"),
            flags.replace(b"receipt = false", b"receipt = false or true"),
        ):
            with self.assertRaises(ValueError):
                package._observer_flags(bad, enabled=True, receipt=False)

    def test_receipt_is_opt_in(self):
        receipt = package.memory_observer("HEAD", b"fixture", receipt=True)
        silent = package.memory_observer("HEAD", b"fixture")
        package.verify_memory(receipt, receipt=True)
        self.assertEqual(set(receipt), set(silent))
        keys = {row[0] for row in rows(receipt) if row[0].startswith("TEXT_V2_REPORT_")}
        self.assertEqual(keys, {"TEXT_V2_REPORT_" + edge for edge in ("19_20", "20_19", "19_32", "32_19")})
        with self.assertRaises(ValueError):
            package.verify_memory(receipt)
        for key in (META, CSV, package.LUA + "V2/Config.lua"):
            with self.assertRaises(ValueError):
                package.verify_memory(receipt | {key: silent[key]}, receipt=True)

    def test_observer_only(self):
        files = package.memory_observer("HEAD", b"fixture")
        package.verify_memory(files)
        self.assertNotIn(FIELDS, files)
        self.assertEqual(len(files), 15)
        self.assertRegex(files[package.LUA + "V2/Config.lua"], rb"enabled\s*=\s*true,\s*effects\s*=\s*false")
        with self.assertRaises(ValueError):
            package.verify_memory(files | {package.LUA + "V2/Writer.lua": b"return nil"})
        key = package.LUA + "V2/Core.lua"
        for token in (b"PGServer", b"Strategic_Region_Effect"):
            with self.subTest(token=token), self.assertRaises(ValueError):
                package.verify_memory(files | {key: b"local forbidden = " + token + b"\n" + files[key]})
        for name, token in [
            (package.LUA + "V2/Config.lua", b"effects"),
            ("Data/XML/V2_Campaigns.xml", b'append=""'),
            ("Data/XML/V2_Memory.xml", b"V2_Campaign.lua"),
            ("Data/XML/ModConfig.xml", b"V2_Memory.xml"),
        ]:
            with self.assertRaises(ValueError):
                package.verify_memory(files | {name: files[name].replace(token, b"")})

    def test_no_observer_overrides(self):
        files = package.memory_observer("HEAD", b"fixture")
        for name, path, extra in (
            ("V2_Memory", "Instance", None),
            ("V2_Campaigns", "GameConstantsClass/ModCampaigns", None),
            ("V2_Campaigns", "GameConstantsClass", '<StrategicRegionEffectStatesToTextIDs append=""/>'),
            ("V2_Campaigns", ".", "<GameConstantsClass/>"),
        ):
            key = "Data/XML/" + name + ".xml"
            root = ET.fromstring(files[key])
            if extra:
                root.find(path).append(ET.fromstring(extra))
            else:
                root.find(path).set("Modify", "")
            with self.subTest(name=name, path=path), self.assertRaises(ValueError):
                package.verify_memory(files | {key: ET.tostring(root)})

    def test_only_observer_members(self):
        for mode in (False, True):
            files = package.memory_observer("HEAD", b"fixture", receipt=mode)
            for name in (package.LUA + "V2/Mechanics/orders.lua", package.LUA + "V2/Log.LUA", "Data/Text/other.csv"):
                with self.subTest(name=name, receipt=mode), self.assertRaises(ValueError):
                    package.verify_memory(files | {name: b""}, receipt=mode)
            del files[package.LUA + "V2/Util.lua"]
            with self.assertRaises(ValueError):
                package.verify_memory(files, receipt=mode)

    def test_no_extra_campaign_settings(self):
        files = package.memory_observer("HEAD", b"fixture", receipt=True)
        for name, path, child in (
            ("V2_Memory", "Instance", "LuaVictoryConditionsScriptName"),
            ("V2_Memory", "Instance", "LuaMapScriptName"),
            ("V2_Campaigns", "GameConstantsClass/ModCampaigns/Entry", "StrategicMapList"),
            ("V2_Campaigns", "GameConstantsClass/ModCampaigns/Entry", "Faction"),
            ("ModConfig", "ModConfig/AdditionalInstancesXMLFiles", None),
        ):
            key = "Data/XML/" + name + ".xml"
            root = ET.fromstring(files[key])
            node = root.find(path)
            if child:
                ET.SubElement(node, child).text = "unexpected"
            else:
                node.set("append", "")
            with self.subTest(name=name, child=child), self.assertRaises(ValueError):
                package.verify_memory(files | {key: ET.tostring(root)}, receipt=True)

    def test_no_cost_inputs_in_either_observer(self):
        for mode in (False, True):
            files = package.memory_observer("HEAD", b"fixture", receipt=mode)
            self.assertNotIn(package.SUPPLY, files)
            self.assertTrue(package.REBUILD_TEXT.keys().isdisjoint(row[0] for row in rows(files)))
            extras = ["Data/XML/" + name for name in package.REBUILD_XML.values()]
            for key in [package.SUPPLY, *extras]:
                with self.subTest(key=key, receipt=mode), self.assertRaises(ValueError):
                    package.verify_memory(files | {key: b"<extra/>"}, receipt=mode)
            key = "Data/XML/ModConfig.xml"
            extra = files[key].replace(b"</ModConfigs>", b"<ModConfig/></ModConfigs>")
            with self.assertRaises(ValueError):
                package.verify_memory(files | {key: extra}, receipt=mode)


class RebuildTest(unittest.TestCase):
    def test_one_state_and_one_basic_price(self):
        xml = package.rebuild_fragment("HEAD")
        state, objects, constants = (xml[k] for k in ("ObjectState", "GameObject", "GameConstants"))
        self.assertEqual((state.tag, len(state), state[0].tag), ("ObjectStates", 1, "ObjectStateTypeClass"))
        token = state[0].get("Name")
        self.assertEqual(token, "V2_front_memory_Rebuilding")
        self.assertEqual(state[0].findtext("IsRefCounted"), "false")
        self.assertEqual(objects.tag, "ObjectTypeList")
        region, human, ai, generator, effect = objects
        self.assertEqual(region.get("Classification"), "StrategicRegionEffect")
        data = package.LUA + "V2/Mechanics/front_memoryData.lua"
        self.assertRegex(
            package.snapshot("HEAD", ["mod/" + data])["mod/" + data].decode(),
            r"\beffect\s*=\s*'" + re.escape(region.get("Name")) + "'",
        )
        scope = region.find("StrategicRegionEffectComponent")
        self.assertEqual(scope.findtext("IsPermanentEffect"), "false")
        self.assertEqual(scope.findtext("IsEventEffect"), "false")
        for key in ("AffectsFactions", "AffectsFactionTypes"):
            self.assertCountEqual(
                [e.text for e in scope.find(key)], ["Faction1", "Faction1_Strategic", "Faction2", "Faction2_Strategic"]
            )
        self.assertEqual([e.text for e in scope.find("PlayerTacticalModifierStates")], [token])
        for avatar, name in ((human, "Discipline_Default"), (ai, "AI_Avatar")):
            self.assertEqual(avatar.attrib, {"Name": name, "Modify": ""})
            self.assertEqual(
                [e.tag for e in avatar.iter()],
                ["ObjectTypeClass", "EffectSystemComponent", "StartingGeneratorSet", "Entry"],
            )
            self.assertEqual(avatar[0][0].attrib, {"append": ""})
            self.assertEqual(avatar[0][0][0].text, generator.get("Name"))
        self.assertEqual(generator.tag, "EffectGeneratorTypeClass")
        self.assertEqual(generator.findtext("ActivationTrackingUndoDirective"), "OnDeactivateAdditive")
        self.assertEqual(generator.findtext("StartsActive"), "True")
        (entry,) = generator.find("GeneratorEntryTypes")
        self.assertEqual(entry.findtext("EffectName"), effect.get("Name"))
        self.assertEqual(entry.findtext("TargetGatheringMask"), "Source")
        self.assertEqual(entry.findtext("DurationFormula"), "-1")
        (check,) = entry.find("ObjectStateChecks")
        self.assertEqual(check.findtext("CheckStateType"), "SourcePlayer")
        self.assertEqual([e.text for e in check.find("IncludedStates")], [token])
        self.assertEqual(effect.tag, "EffectTypeClass")
        (price,) = effect.find("ComponentTypes")
        self.assertEqual(price.attrib, {"network": "server", "type": "ModifyPlayerObjectPriceEffectComponentTypeClass"})
        self.assertEqual([e.text for e in price.find("ObjectTypes")], ["Firing_Trench_Basic"])
        self.assertEqual((price.findtext("IsAdditive"), price.findtext("ModifierValue")), ("True", "1"))
        mapping = constants.find("GameConstantsClass/StrategicRegionEffectStatesToTextIDs")
        self.assertEqual(mapping.attrib, {"network": "client", "append": ""})
        (tooltip,) = mapping
        self.assertEqual(tooltip.findtext("state"), token)
        keys = {e.text for e in region.iter() if e.tag.endswith("TextID")}
        self.assertEqual(keys | {tooltip.findtext("text_id")}, set(package.REBUILD_TEXT))
