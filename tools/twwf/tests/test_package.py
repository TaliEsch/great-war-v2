import codecs
import os
import re
import subprocess
import tempfile
import unittest
from contextlib import contextmanager
from io import BytesIO
from pathlib import Path
from unittest.mock import patch
from xml.etree import ElementTree as ET
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile

from PIL import Image

from tools import daily, finish
from tools.twwf import (
    bellicourt_grid_test,
    game_data,
    heavy_return_test,
    held_ground_test,
    march,
    package,
    pilot,
    player_front,
    scars_look_test,
    stock_fixes,
)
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


@contextmanager
def daily_workspace():
    rev = package.git("rev-parse", "HEAD").decode().strip()
    with (
        tempfile.TemporaryDirectory(dir=package.ROOT) as tmp,
        patch.object(package, "WORK", Path(tmp).resolve()),
        patch.object(package, "revision", return_value=rev) as version,
    ):
        yield rev, version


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


class SkirmishDailyTest(DailyPair):
    def test_trial_replays_each_solo_after_combined_selection(self):
        pair = compose(*self.sources, b"art", daily.DESCRIPTION, "6")
        with tempfile.TemporaryDirectory() as tmp, patch.object(daily, "selector") as select:
            folder = Path(tmp) / "V2"
            stage(folder, pair)
            replays = []

            def replay(args, *, cwd, check):
                self.assertEqual(cwd, package.ROOT)
                self.assertTrue(check)
                tree = Path(args[args.index("--mod-root") + 1])
                replays.append((package.readback(tree), args[-1]))

            with patch.object(package, "WORK", Path(tmp)), patch.object(daily.subprocess, "run", replay):
                daily.validate(folder, self.sources)
            select.assert_called_once_with(folder, Path(tmp) / "game", pair=True)
            self.assertEqual(replays, [(self.sources[0], "--sparse"), (self.sources[1], "--solo")])

    def test_no_depot_registration_in_trial_pair(self):
        pair = compose(*self.sources, b"art", daily.DESCRIPTION, "6")
        site = package.depot_daily("HEAD", pair)
        delay = package.depot_daily("HEAD", pair, historical=True)
        for extra in (site, delay, pair | {package.CONFIG: site[package.CONFIG]}):
            with tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp) / "V2"
                stage(root, extra)
                with self.assertRaises(ValueError):
                    daily.validate(root, self.sources)


def approach_parents():
    parents = {
        "V2_BRUSSELS_D0_APPROACH_1916": "FAR_20x25_MAP_04_000_ALLIED_1916",
        "V2_CALAIS_D0_APPROACH_1916": "FAR_20x22_MAP_06_000_ALLIED_1916",
        "V2_KREUZNACH_D0_APPROACH_1916": "FAR_25x22_MAP_01_000_ALLIED_1916",
        "V2_LUXEMBOURG_D0_APPROACH_1916": "FAR_20x25_MAP_05_000_ALLIED_1916",
        "V2_MONTMORENCY_D0_APPROACH_1916": "FAR_20x22_MAP_04_000_ALLIED_1915",
        "V2_PARIS_D0_APPROACH_1916": "FAR_30x22_MAP_01_000_ALLIED_1916",
        "V2_PROVINS_D0_APPROACH_1916": "FAR_20x22_MAP_05_000_ALLIED_1916",
        "V2_CHATEAU_THIERRY_D0_APPROACH_1916": "FAR_20x22_MAP_03_000_GERMAN_1916",
        "V2_METZ_D0_APPROACH_1916": "FAR_20x25_MAP_06_000_ALLIED_1916",
        "V2_SOISSONS_D0_APPROACH_1916": "FAR_20x25_MAP_03_V1_000_GERMAN_1916",
        "V2_STENAY_D0_APPROACH_1916": "FAR_22x25_MAP_01_000_ALLIED_1916",
        "V2_PERONNE_D0_APPROACH_1916": "FAR_20x25_MAP_01_000_ALLIED_1916",
    }
    for middle, source in list(parents.items()):
        family, year = source.rsplit("_", 1)
        parents[middle.replace("_1916", "_1914")] = family
        parents[middle.replace("_1916", "_1918")] = family + ("_1917" if year == "1915" else "_1918")
    return parents


class CombinedTrialTest(DailyPair):
    def setUp(self):
        super().setUp()
        self.pair = compose(*self.sources, b"skirmish", daily.DESCRIPTION, "6")
        self.order = package.relief_files("HEAD", b"relief")

    def test_token_adds_only_one_strategic_reader_to_day_six(self):
        base = package.combine(self.pair, self.order, b"control")
        site = "CAMPAIGN_STRATEGIC_ALLIES_01"
        with daily_workspace():
            stock = package.WORK / "game/ModTools/src/xml/Instances.xml"
            stock.parent.mkdir(parents=True)
            stock.write_text(
                f'<Instances><Instance Name="{site}">'
                r"<StrategicRegionsFileName>Strategic\Regions_1916.xml</StrategicRegionsFileName>"
                r"<LuaMapScriptName>lua\MapScripts\FAR_STRATEGIC_EVENTS_FACTION_01.lua</LuaMapScriptName>"
                "</Instance></Instances>"
            )
            out = package.WORK / "TEST"
            out.mkdir()
            seen = []
            with patch.object(package, "original", return_value=base.copy()) as source:
                package.token_archive("HEAD", out, seen.append)
                source.assert_called_once_with(package.TOKEN_PIN)
                stock.write_text(stock.read_text().replace("1916", "1917"))
                with self.assertRaises(ValueError):
                    package.token_archive("HEAD", out, seen.append)
                source.assert_called_once_with(package.TOKEN_PIN)
            self.assertEqual(seen, [out / "V2_TEST"])
            files = package.readback(seen[0])
            with self.assertRaises(ValueError):
                package.player_only(files)
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only({"hidden.lua": b"return V2Engine.KV_Get('field')"})
            self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST rows")
            group = ET.fromstring(files[package.CONFIG]).find("ModConfig/AdditionalInstancesXMLFiles")
            self.assertEqual([e.text for e in group], ["V2_Fields.xml", "V2_Handover.xml", "V2_TESTToken.xml"])
            (leaf,) = ET.fromstring(files.pop("Data/XML/V2_TESTToken.xml"))
            self.assertEqual(leaf.attrib, {"Name": site, "Modify": ""})
            (binding,) = leaf
            self.assertEqual((binding.tag, binding.text), ("LuaMapScriptName", r"lua\MapScripts\V2_TESTToken.lua"))
            script = files.pop(package.LUA + "MapScripts/V2_TESTToken.lua")
            self.assertEqual(script, Path("tools/lua/V2_TESTToken.lua").read_bytes())
            self.assertEqual(files, base | {k: files[k] for k in package.TRIAL_SHARED})

    def test_seal_both_modes_and_replay_extracted_entries(self):
        pins = {package.PAIR_PIN: self.pair, package.ORDER_PIN: self.order}
        with (
            daily_workspace() as (rev, version),
            patch.object(package, "ORDER_REVISION", "HEAD"),
            patch.object(daily, "controls", return_value=self.sources),
            patch.object(daily, "validate") as validate,
            patch.object(daily, "replay_relief") as replay,
        ):
            with self.assertRaises(ValueError):
                daily.build(relief=True, trial=True)
            projections = []
            validate.side_effect = lambda path, sources: projections.append((package.readback(path), sources))
            with patch.object(package, "original", side_effect=pins.__getitem__):
                daily.build(trial=True)
            version.assert_called_once_with("docs/TRIAL.md")
            (archive,) = package.WORK.glob(f"trial-*/V2-trial-{rev[:12]}.zip")
            with ZipFile(archive) as bundle:
                self.assertEqual(bundle.read("INSTALL.md"), Path("docs/TRIAL.md").read_bytes())
            files = package.original((archive.relative_to(package.WORK), package.digest(archive.read_bytes())))
            self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/VersionLow"), "13")
            tile = files[package.ART]
            with Image.open(BytesIO(tile)) as frame:
                self.assertEqual((frame.format, frame.size, frame.mode), ("JPEG", (600, 429), "RGB"))
            self.assertEqual(projections, [(self.pair | {package.ART: tile}, self.sources)])
            replay.assert_called_once_with(archive.parent / "V2")

    def test_player_front_cannot_install(self):
        with patch.object(daily.game, "install") as install, patch.object(player_front, "build") as build:
            with self.assertRaises(SystemExit) as caught:
                daily.main(["--integrated", "--install"])
            self.assertEqual(caught.exception.code, 2)
            install.assert_not_called()
            build.assert_not_called()

    _FRONT_PERS = (
        b"<AI_Personalities>"
        b"<AIPersonalityTypeClass name='Balanced'>"
        b"<LuaFilename>lua\\AI\\V2_TESTTactical.lua</LuaFilename></AIPersonalityTypeClass>"
        b"<AIPersonalityTypeClass name='BalancedStrategic'>"
        b"<LuaFilename>lua\\AI\\V2_TESTStrategic.lua</LuaFilename></AIPersonalityTypeClass>"
        b"</AI_Personalities>"
    )

    @contextmanager
    def _seal_patches(self, replay_mod):
        pins = {package.PAIR_PIN: self.pair, package.ORDER_PIN: self.order}
        check, replay_fn = game_data.check_lua, replay_mod.replay
        with (
            daily_workspace() as (rev, version),
            patch.object(package, "ORDER_REVISION", "HEAD"),
            patch.object(package, "original", side_effect=pins.__getitem__),
            patch("tools.maps.mapformat.advance.baked", return_value={}),
            patch("tools.maps.mapformat.defence.baked", return_value={}),
            patch.object(package, "front_stock"),
            patch.object(package, "intel_stock") as intel,
            patch.object(package, "rain_stock") as rain,
            patch.object(package, "bombers_stock") as bombers,
            patch.object(package, "railheads_stock") as rails,
            patch.object(package, "_personalities", return_value=self._FRONT_PERS) as pers,
            patch.object(package, "_campaign_entry") as seat,
            patch.object(game_data, "check_xml") as xml,
            patch.object(game_data, "check_lua", side_effect=lambda root, *_: check(root, None, None)),
            patch.object(replay_mod, "replay", side_effect=lambda root, _: replay_fn(root)),
        ):
            yield rev, version, (bombers, intel, rails, rain), pers, seat, xml

    @contextmanager
    def _verified_instances(self, build, version, seat):
        instances = package.WORK / "game/ModTools/src/xml/Instances.xml"
        instances.parent.mkdir(parents=True, exist_ok=True)
        instances.write_bytes(b"<Instances/>")
        with self.assertRaisesRegex(ValueError, "unexpected field archive"):
            build()
        seat.assert_not_called()
        version.reset_mock()
        with patch.object(package, "UPKEEP_INSTANCES", package.digest(instances.read_bytes())):
            yield

    def test_seal_front_and_validate_unpacked_payload(self):
        projected = []
        with self._seal_patches(player_front) as (rev, version, guards, pers, seat, xml):
            art = daily.trial_tile(front=True)
            with self._verified_instances(lambda: player_front.build(art, projected.append), version, seat):
                path, digest = player_front.build(art, lambda root: projected.append(package.readback(root)))
            version.assert_called_once_with(
                "docs/FRONT.md",
                extra=tuple(sorted(player_front.LEGAL_FILES.values())),
            )
            pers.assert_called_once_with(silent=False)
            for guard in guards:
                guard.assert_called_once_with(package.WORK / "game/ModTools/src")
            self.assertEqual(path.name, f"V2-integrated-{rev[:12]}.zip")
            archive = package.WORK / path
            self.assertEqual(package.digest(archive.read_bytes()), digest)
            self.assertEqual(
                [call.args[0] for call in seat.call_args_list],
                [pilot.GERMAN, march.ALLIES, player_front.ALLIES_1914, player_front.GERMAN_1914],
            )
            self.assertEqual(
                [call.kwargs for call in seat.call_args_list],
                [{}, {}, {"regions": r"Strategic\Regions.xml"}, {"regions": r"Strategic\Regions.xml"}],
            )
            xml.assert_called_once_with(archive.parent / "V2", package.WORK / "game/ModTools/src")
            with ZipFile(archive) as bundle:
                self.assertEqual(bundle.read("INSTALL.md"), Path("docs/FRONT.md").read_bytes())
                self.assertEqual(ET.fromstring(bundle.read("V2/" + META)).findtext("ModInfo/VersionLow"), "32")
                tile = bundle.read("V2/" + package.ART)
            self.assertEqual(tile, art)
            with Image.open(BytesIO(tile)) as frame:
                self.assertEqual((frame.format, frame.size, frame.mode), ("JPEG", (600, 429), "RGB"))
            self.assertEqual(projected, [self.pair | {package.ART: tile}])

    @contextmanager
    def _front_patches(self):
        with (
            daily_workspace() as (rev, _),
            patch.object(package, "ORDER_REVISION", "HEAD"),
            patch.object(package, "_personalities", return_value=self._FRONT_PERS),
            patch("tools.maps.mapformat.advance.baked", return_value={}) as bake,
            patch("tools.maps.mapformat.defence.baked", return_value={}) as deploy,
        ):
            yield rev, bake, deploy

    def _assert_heavy_binding(self, payload_fn, seams):
        kit = heavy_return_test
        with self._front_patches() as (rev, _, _):
            base = player_front.assemble(rev, self.pair, self.order, b"front")
            files = payload_fn(rev, self.pair, self.order, b"front")
            self.assertEqual(files.keys() - base.keys(), set(kit.SOURCES))
            changed = {k for k in base if files[k] != base[k]}
            self.assertEqual(changed, {package.META, package.ART, kit.RULES, kit.ORDERS})
            self.assertEqual(files[player_front.SECTORS], base[player_front.SECTORS])
            for name in (*kit.SOURCES, *seams):
                with self.subTest(name=name), self.assertRaises(ValueError):
                    kit._player_subset(rev, files | {name: files[name] * 2}, seams)
            for name in seams:
                with self.subTest(removed=name), self.assertRaises(ValueError):
                    kit._player_subset(rev, files | {name: base[name]}, seams)
            return files

    def test_heavy_return_preserves_player_and_rejects_drift(self):
        hardecourt = self._assert_heavy_binding(heavy_return_test.payload, heavy_return_test.SEAMS)
        pimprez = self._assert_heavy_binding(heavy_return_test.pimprez_payload, heavy_return_test.PIMPREZ_SEAMS)
        self.assertNotEqual(hardecourt[heavy_return_test.ORDERS], pimprez[heavy_return_test.ORDERS])
        self.assertIn(b".attach_pimprez)", pimprez[heavy_return_test.ORDERS])
        self.assertNotIn(b".attach_pimprez)", hardecourt[heavy_return_test.ORDERS])
        self.assertEqual(hardecourt[heavy_return_test.RULES], pimprez[heavy_return_test.RULES])

    def _check_test_archive(self, path, digest, xml, guide, name):
        archive = package.WORK / path
        self.assertEqual(package.digest(archive.read_bytes()), digest)
        xml.assert_called_once_with(archive.parent / "V2_TEST", package.WORK / "game/ModTools/src")
        with ZipFile(archive) as bundle:
            self.assertEqual(bundle.read("INSTALL.md"), Path(guide).read_bytes())
            meta = ET.fromstring(bundle.read("V2_TEST/" + META))
            self.assertEqual(meta.findtext("ModInfo/Name"), "V2_TEST " + name)

    def _check_heavy_seal(self, name, guide):
        self.assertEqual(finish.parse_args(["--TEST", name]).winner, name)

        def seal():
            return finish.build(winner=name, scale=None)

        with self._seal_patches(player_front) as (rev, version, _, _, seat, xml):
            with self._verified_instances(seal, version, seat):
                path, digest = seal()
            version.assert_called_once_with(guide)
            self.assertEqual(path.name, f"V2-TEST-{name}-{rev[:12]}.zip")
            self._check_test_archive(path, digest, xml, guide, name)

    def test_heavy_return_replays_extracted_kit_and_original_player(self):
        self._check_heavy_seal("heavy-return", heavy_return_test.GUIDE)

    def test_pimprez_return_replays_extracted_kit_and_original_player(self):
        self._check_heavy_seal(heavy_return_test.PIMPREZ.name, heavy_return_test.PIMPREZ_GUIDE)

    def test_held_ground_archive_seals_verdun_d1_only(self):
        with self._front_patches() as (rev, _, _):
            files = held_ground_test.payload(rev, self.pair, self.order, b"front")
            self.assertIn(march.SCRIPTS + held_ground_test.HELPER, files)
            sectors = ET.fromstring(files[player_front.SECTORS])
            scripts = []
            for entry in sectors:
                script = "V2_ModSettingsMarchRelay.lua"
                if entry.attrib["Name"] == held_ground_test.LEAF:
                    script = held_ground_test.HELPER
                elif entry.find("MapFileName") is None:
                    script = "V2_ModSettingsApproachRelay.lua"
                self.assertEqual(entry.findtext("LuaMapScriptName"), rf"lua\MapScripts\{script}")
                scripts.append(script)
            self.assertEqual(scripts.count(held_ground_test.HELPER), 1)
            self.assertEqual(scripts.count("V2_ModSettingsApproachRelay.lua"), 36)
            root = package.WORK / "hg-test"
            stage(root, files)
            game_data.check_xml(root, None)
            held_ground_test._player_subset(files)
            held_ground_test.replay(root)
            for bad in (
                {march.SCRIPTS + "V2_TESTExtra.lua": b"return 1"},
                {
                    player_front.SECTORS: files[player_front.SECTORS].replace(
                        b"V2_ModSettingsMarchRelay.lua", b"V2_TESTHeldGround.lua", 1
                    )
                },
                {march.SCRIPTS + "V2_MarchOrders.lua": files[march.SCRIPTS + "V2_MarchOrders.lua"] + b" -- altered"},
            ):
                with self.subTest(bad=list(bad)), self.assertRaises(ValueError):
                    held_ground_test._player_subset(files | bad)

    def test_seal_held_ground_via_finish_and_validate_extracted(self):
        def seal():
            return finish.build(winner="held-ground", scale=None)

        with self._seal_patches(held_ground_test) as (rev, version, _, _, seat, xml):
            with self._verified_instances(seal, version, seat):
                path, digest = seal()
            version.assert_called_once_with(held_ground_test.GUIDE)
            self.assertEqual(path.name, f"V2-TEST-held-ground-{rev[:12]}.zip")
            self._check_test_archive(path, digest, xml, held_ground_test.GUIDE, "held-ground")

    def test_verdun_return_checks_capture_before_seal_and_keeps_every_gameplay_byte(self):
        def seal():
            return finish.build(winner="hg-return", scale=None)

        with (
            self._seal_patches(player_front) as (rev, version, _, _, seat, _),
            patch.object(held_ground_test.save_identity, "verify") as verify,
        ):
            with self._verified_instances(seal, version, seat):
                verify.side_effect = ValueError("save mismatch")
                with patch.object(package, "_seal") as publish, self.assertRaisesRegex(ValueError, "save mismatch"):
                    seal()
                publish.assert_not_called()
                verify.reset_mock(side_effect=True)
                path, _ = seal()
                player = player_front.assemble(rev, self.pair, self.order, b"control")
            with ZipFile(package.WORK / path) as bundle:
                files = {
                    k.removeprefix("V2_TEST/"): bundle.read(k) for k in bundle.namelist() if k.startswith("V2_TEST/")
                }
            verify.assert_called_once_with("P233-D-HG-VERDUN", files[META], "V2-TEST-held-ground-b4f386f442fd.zip")
            self.assertEqual(files.keys(), player.keys())
            self.assertEqual({k for k in files if files[k] != player[k]}, {META, package.ART})
            info = ET.fromstring(files[META]).find("ModInfo")
            self.assertEqual(
                [info.findtext(k) for k in ("Name", "VersionHigh", "VersionLow")], ["V2_TEST held-ground", "0", "1"]
            )

    def _assert_front_ai_files(self, rev, files):
        self.assertEqual(
            files[player_front.TACTICAL_AI_XML],
            self._FRONT_PERS.replace(b"V2_TESTTactical.lua", b"V2_BestAI_Tactical.lua").replace(
                b"V2_TESTStrategic.lua", b"V2_BestAI_Strategic.lua"
            ),
        )
        self.assertNotIn("Data/" + package.AI_FAIR, files)
        self.assertEqual(ET.fromstring(files[package.CONFIG]).findall("ModConfig/AdditionalGameConstantsXMLFiles"), [])
        for ai_path in (
            *player_front.TACTICAL_AI_FILES,
            *player_front.OPTIONAL_OTT_AI_FILES,
            *player_front.STRATEGIC_AI_FILES,
        ):
            self.assertEqual(files[ai_path], (Path("mod") / ai_path).read_bytes())
        self.assertNotIn(b"V2_BestAI_AttachWitness(require", files[package.AI_ENTRY])
        self.assertNotIn(b"V2_BestAI_Strat_AttachWitness(require", files[package.AI_STRATEGIC_ENTRY])
        self.assertFalse(any("V2_TEST" in k for k in files))
        with (
            patch.object(package, "_personalities", return_value=b"<AI_Personalities/>"),
            self.assertRaises(ValueError),
        ):
            player_front._tactical_ai(rev, {})

    def _assert_headings(self, files):
        # Match both roles, all depths and every language slot, including aliases.
        sites = {
            15: ["Châtillon-sur-Marne: Signal", "Châtillon-sur-Marne: Hollow"],
            16: ["Château-Thierry", "Château-Thierry: Monthiers", "Château-Thierry: Givry", "Château-Thierry: Belleau"],
            24: ["Compiègne: Dives", "Compiègne: Thiescourt", "Compiègne: Ridge 171"],
            29: ["Saint-Avold: Créhange"],
            32: [None, None, None, "Thionville: Grémilly"],
            40: ["Péronne", "Péronne: Hardécourt", "Péronne: Maurepas", "Péronne: Combles"],
            41: [None, "Arras: Béthune road"],
            91: [None, "Meaux: Étrépilly"],
            104: ["Châlons-sur-Marne: Hurlus", "Châlons-sur-Marne: Roman Rd"],
            105: ["Labuissière: Loos", "Labuissière: Crassier"],
            134: [None, "Montmirail: Rouge Fossé"],
            1: [None, None, None, "Paris: Villiers-le-Bâcle", None],
            4: ["Châtillon-sur-Seine: Bois", "Châtillon-sur-Seine: Hill"],
            9: ["Épinal: Domfaing", "Épinal: Monplaisir", "Épinal: Forêt de Faîte"],
            11: ["Neufchâteau: Martigny", "Neufchâteau"],
            25: ["Beauvais: Rémérangles", None],
            26: [None, "Montmorency: Épinay", None, None],
            45: [None, "Vervins: Thiérache spurs"],
            50: [None, None, "Luxembourg: Härebësch", None, None],
            60: [None, "Merzig: Büdingen"],
            87: ["Sézanne: Crossroads", "Sézanne: Villevenard"],
            90: ["Brienne-le-Château: Labraux", "Brienne-le-Château: Rances"],
            96: ["Rochefort: Éprave", None],
            101: ["Lunéville: Emberménil", "Lunéville: Parroy", "Lunéville: Pantonviller"],
            114: ["Saarbrücken: Völklingen", "Saarbrücken: Püttlingen"],
            117: ["Pontoise: Épiais-Rhus", None],
            118: ["Simmern: Rödern", "Simmern: Schönborn"],
            119: ["Gembloux: Corroy-le-Château"],
            121: ["Homburg: Einöder Höhe", "Homburg: Mörsbach"],
            143: ["Liège: Beaufays", "Liège: Trooz"],
            144: [None, "Malmedy: Hédomont"],
            145: ["Prüm: Schloßheck", "Prüm: Giesdorf"],
        }
        expected = {
            f"TEXT_V2_FIELD_{role}_{region}_{level}": [f"{prefix} {site}"] * len(package.LANGUAGES)
            for region, titles in sites.items()
            for level, site in enumerate(titles, 1)
            if site
            for role, prefix in (("ATTACK", "Attacking"), ("DEFEND", "Defending"))
        }
        places = {
            f"TEXT_V2_SITE_{region}_{level}": [site.split(": ")[1]] * len(package.LANGUAGES)
            for region, titles in sites.items()
            for level, site in enumerate(titles, 1)
            if site and not site.partition(": ")[2].isascii()
        }
        self.assertEqual({r[0]: r[3:] for r in package.rows(files) if r[0].startswith("TEXT_V2_SITE_")}, places)
        # Only damaged fields can share a line with a recovery date. The narrow
        # client argument list carries the month and year, never the accented name.
        captions = {r[0]: r[3:] for r in package.rows(files) if r[0].startswith("TEXT_V2_STAR_")}
        self.assertEqual(
            {key: values for key, values in captions.items() if key.startswith("TEXT_V2_STAR_FIELD_")},
            {
                key.replace("_SITE_", "_STAR_FIELD_"): [
                    line.replace("##2", name) for line, name in zip(captions["TEXT_V2_STAR_FIELD"], names, strict=True)
                ]
                for key, names in places.items()
                if not key.endswith("_1")
            },
        )
        # Use the shipped rule, not a second copy of the assembler's prefix.
        lua, _ = pilot.replay_inputs(package.ROOT, None)
        rule = files[package.LUA + "V2/Mechanics/held_ground.lua"]
        script = b"local function rule()\n" + rule + b"\nend\n"
        combined = {}
        for suffix, full in (("_HELD", b"false"), ("_FULL", b"true")):
            test = script + b"io.write(rule().notice_text({flag=true}, {cp_order={'flag'}}, " + full + b"))"
            limit = subprocess.run([lua, "-"], input=test, capture_output=True, check=True).stdout.decode()
            combined.update(
                {key + suffix: [limit + " | " + value for value in values] for key, values in expected.items()}
            )
        self.assertEqual(
            {r[0]: r[3:] for r in package.rows(files) if r[0].startswith("TEXT_V2_FIELD_")}, expected | combined
        )

    def _assert_held_ground(self, files, localized):
        self.assertNotIn("Data/XML/V2_HeldGround.xml", files)
        self.assertFalse(any(k.startswith("TEXT_V2_HELD_GROUND_") for k in localized))
        (states_node,) = ET.fromstring(files[package.CONFIG]).findall("ModConfig/AdditionalObjectStateXMLFiles")
        self.assertEqual([n.text for n in states_node], ["V2_HeldGroundState.xml"])
        self.assertEqual(
            files[player_front.HELD_GROUND_STATE],
            (Path("mod") / player_front.HELD_GROUND_STATE).read_bytes(),
        )
        root = ET.fromstring(files[player_front.HELD_GROUND_STATE])
        self.assertEqual(
            [
                (
                    n.attrib.get("Name"),
                    n.findtext("IsRefCounted"),
                    n.find("ShouldClientBeAware"),
                )
                for n in root
            ],
            [("V2_HeldGroundNoBuild", "false", None)],
        )

    def _assert_invalid_surveys(self, files):
        for survey in (b"relief =", b"F1 =", b"F2 ="):
            replacement = b"lost =" if survey == b"relief =" else survey + b" {}, lost ="
            bad = files[player_front.SURVEY].replace(survey, replacement, 1)
            with self.subTest(survey=survey), self.assertRaises(subprocess.CalledProcessError):
                list(player_front._surveys(files | {player_front.SURVEY: bad}))
        bad = files[player_front.SURVEY].replace(b"attacker = 'Faction2_Strategic'", b"attacker = 'Unknown'")
        with self.assertRaises(subprocess.CalledProcessError) as unknown:
            list(player_front._surveys(files | {player_front.SURVEY: bad}))
        self.assertIn(b"unknown approach army", unknown.exception.stderr)

    def _assert_pilot_bakes(self, bake):
        pair = [("bezonvaux", "salient"), ("ornes", "revised-lines")]
        for call, (site, layout) in zip(bake.call_args_list, pair, strict=True):
            folder = Path("maps") / site
            self.assertEqual(call.args[0], package.WORK / ("revised-" + site))
            self.assertEqual(call.args[1], (folder / "revised.json").read_bytes())
            self.assertNotEqual(call.args[1], (folder / "land.json").read_bytes())
            self.assertEqual(call.args[2], (folder / (layout + ".json")).read_bytes())

    def _assert_tactical_objects(self, files):
        bombers = ET.fromstring(files[player_front.BOMBERS])
        self.assertEqual(
            [
                (
                    n.attrib.get("Name"),
                    n.attrib.get("Modify"),
                    n.findtext("WeaponAbilityComponent/VolleySpreadRandomOffset"),
                    n.findtext("WeaponAbilityComponent/VolleySpreadRandomDice"),
                )
                for n in bombers
            ],
            [
                ("Bomber_Anti_Structure_Attack_Ability", "", "900", "3"),
                ("German_Bomber_Anti_Structure_Attack_Ability", "", "900", "3"),
            ],
        )
        self.assertEqual(
            files[player_front.SPECIALIST_AUDIO],
            Path("mod", player_front.SPECIALIST_AUDIO).read_bytes(),
        )
        self.assertEqual(
            files[player_front.LEGION_SAPPERS],
            Path("mod", player_front.LEGION_SAPPERS).read_bytes(),
        )
        self.assertNotIn("Data/XML/V2_TESTSappersTech.xml", files)
        self.assertEqual(
            files[player_front.TANK_ARMOR_SUPPORT],
            stock_fixes.tank_armor_support_xml(),
        )
        self.assertEqual(
            files[player_front.UNIT_OMISSIONS],
            stock_fixes.unit_omissions_xml(),
        )

    def test_player_front_both_seats_and_original_skirmishes(self):
        with self._front_patches() as (rev, bake, deploy):
            files = player_front.assemble(rev, self.pair, self.order, b"front")
            self._assert_pilot_bakes(bake)
            self.assertNotIn(package.RELIEF_XML, files)
            self._assert_front_ai_files(rev, files)
            self._assert_ground(files)
            self._assert_sectors(files, deploy)
            self._assert_invalid_surveys(files)
            self.assertEqual(files[FIELDS], self.pair[FIELDS])
            self.assertEqual(rows(files)[: len(rows(self.pair))], rows(self.pair))
            self.assertTrue(any(row[0] == "TEXT_V2_REVERSE_PAY" for row in rows(files)))
            (objects,) = ET.fromstring(files[package.CONFIG]).findall("ModConfig/AdditionalGameObjectXMLFiles")
            additions = ["V2_Intel.xml", "V2_Railheads.xml", "V2_Trials.xml", "V2_Rain.xml"]
            self.assertEqual(
                [node.text for node in objects],
                [
                    "V2_Reverse.xml",
                    "V2_Bread.xml",
                    *additions,
                    "V2_Bombers.xml",
                    "V2_SpecialistAudio.xml",
                    "V2_LegionSappers.xml",
                    "V2_TankArmorSupport.xml",
                    "V2_UnitOmissions.xml",
                    "V2_AICheats.xml",
                ],
            )
            self._assert_tactical_objects(files)
            localized = {r[0]: r[3] for r in rows(files)}
            self.assertEqual(len(localized), len(rows(files)))
            for leaf in additions:
                path = "Data/XML/" + leaf
                self.assertEqual(files[path], (Path("mod") / path).read_bytes())
                tsv = Path("mod/Data/Text", leaf).with_suffix(".tsv")
                for key, caption in package.fallback_labels(tsv.read_bytes()).items():
                    self.assertEqual(localized[key], caption)
            self.assertEqual(files[player_front.BREAD], (Path("mod") / player_front.BREAD).read_bytes())
            captions = package.fallback_labels(Path("mod/Data/Text/V2_Bread.tsv").read_bytes())
            self.assertEqual({r[0]: r[3] for r in rows(files) if r[0].startswith("TEXT_V2_BREAD_")}, captions)
            self._assert_headings(files)
            self._assert_held_ground(files, localized)
            hooks = package.LUA + "V2/Hooks.lua"
            corrupt = self.order[hooks].replace(b"function hooks.battle(", b"function hooks.battle( ")
            with self.assertRaises(ValueError):
                player_front._allied(rev, {hooks: corrupt})
            self.assertEqual(
                files[package.LUA + "V2/Hooks.lua"], (Path("mod") / package.LUA / "V2/Hooks.lua").read_bytes()
            )
            for key in package.RELIEF_SCRIPTS - player_front.FRESH - {package.LUA + "V2/Hooks.lua"}:
                self.assertEqual(files[key], self.order[key])
            group = ET.fromstring(files[package.CONFIG]).find("ModConfig/AdditionalInstancesXMLFiles")
            self.assertEqual(
                [i.text for i in group],
                [
                    "V2_GroundEffects.xml",
                    "V2_March.xml",
                    "V2_Advance.xml",
                    "V2_Ornes.xml",
                    "V2_CampaignFields.xml",
                    "V2_Fields.xml",
                    "V2_ModSettingsRelay.xml",
                ],
            )
            self._assert_campaign_entries(files)
            for path, leaf in (
                (pilot.FIELDS, march.TARGET),
                (player_front.ORNES, march.TARGET.replace(b"SLICE2", b"SLICE3")),
            ):
                self.assertEqual(files[path].count(leaf), package.CAMPAIGN_LEAF_REFERENCES)
                self.assertEqual(files[path].count(b"V2_ModSettingsMarchRelay.lua"), 1)
            root = package.WORK / "integrated"
            stage(root, files)
            game_data.check_lua(root, None, None)
            player_front.replay(root)
            with self.assertRaises(ValueError):
                package.player_only(files)
            self.reject_player_shortcuts(files)

    def _assert_campaign_entries(self, files):
        seats = ET.fromstring(files[march.CAMPAIGN])
        self.assertEqual(len(seats), 7)
        window = package.LUA + "V2/Mechanics/luxury.lua"
        self.assertEqual(files[window], Path("mod", window).read_bytes())
        guided = march.SCRIPTS + "V2_Guided_German.lua"
        self.assertEqual(
            files[guided],
            Path("mod", guided)
            .read_bytes()
            .replace(
                b"require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')",
                b"require('MapScripts.V2_MarchLaunch')\nrequire('MapScripts.V2_FieldPost')",
            ),
        )
        for seat in (guided, march.SCRIPTS + "V2_Bread.lua"):
            self.assertEqual(files[seat].count(b"require('MapScripts.V2_FieldPost')"), 1)
        self.assertEqual(files[guided].count(b"require('MapScripts.V2_MarchLaunch')"), 1)
        for name, script in (
            (march.ALLIES, "Bread"),
            (player_front.ALLIES_1914, "Bread"),
            (pilot.GERMAN, "Guided_German"),
            (player_front.GERMAN_1914, "Guided_German"),
            ("FAR_20X25_MAP_02_000_ALLIED", "ModSettingsMarchRelay"),
            (march.HOME, "ModSettingsMarchRelay"),
            (march.LATE, "ModSettingsMarchRelay"),
        ):
            entry = seats.find(f"Instance[@Name='{name}']")
            self.assertEqual(entry.findtext("LuaMapScriptName"), rf"lua\MapScripts\V2_{script}.lua")
        for seat_name in (march.ALLIES, player_front.ALLIES_1914, pilot.GERMAN, player_front.GERMAN_1914):
            entry = seats.find(f"Instance[@Name='{seat_name}']")
            self.assertEqual(
                entry.findtext("LuaVictoryConditionsScriptName"),
                r"lua\MapScripts\V2_ModSettingsStratRelay.lua",
            )

    def _assert_ground(self, files):
        base, *targets = ET.fromstring(files[player_front.GROUND])
        self.assertEqual(base.attrib["CanInstantiate"], "false")
        expected = set()
        for number, letter in enumerate("KLM", 4):
            for year in ("", "_1916", "_1918"):
                expected.update(f"FAR_20x25_MAP_0{number}_000_{army}{year}" for army in ("ALLIED", "GERMAN"))
            for order in ("NORMAL", "REVERSED"):
                expected.update(f"FAR_MAP_{letter}_{order}_SIDE_{side}" for side in "AB")
        self.assertEqual(len(targets), 30)
        for target in targets:
            expected.remove(target.attrib["Name"])
            self.assertEqual(target.attrib, {"Name": target.attrib["Name"], "Modify": ""})
            self.assertEqual([part.tag for part in target], ["RegionEffectGenerators", "LuaMapScriptName"])
            self.assertEqual(target.findtext("LuaMapScriptName"), r"lua\MapScripts\V2_ModSettingsPaintedRelay.lua")
        self.assertFalse(expected)
        for path in (pilot.FIELDS, player_front.ORNES, player_front.SECTORS):
            for entry in ET.fromstring(files[path]):
                if entry.find("MapFileName") is None:
                    targets.append(entry)  # Stock parents resolve before Modify.
                else:
                    self.assertEqual(entry.get("Variant"), base.attrib["Name"])
                    self.assertIsNone(entry.find("RegionEffectGenerators"))
        self.assertEqual(len(targets), 66)
        for entry in [base, *targets]:
            (regions,) = entry.findall("RegionEffectGenerators")
            self.assertEqual(regions.attrib, {"network": "server", "overwrite": ""})
            self.assertEqual(len(regions), 10)
            game_data.check_ground(regions, entry.attrib["Name"])

    def _assert_sectors(self, files, deploy):
        fields = ET.fromstring(files[player_front.SECTORS])
        counts = {
            "aachen": [2, 2],
            "abbeville": [2, 2],
            "amiens": [2, 2, 2],
            "bastogne": [2, 2],
            "beauvais": [2, 2],
            "birkenfeld": [2, 2],
            "briennelechateau": [2, 2],
            "brussels": [0, 2, 2, 2, 2],
            "calais": [0, 2, 2, 2],
            "chantilly": [2, 2, 2],
            "charleroi": [2, 2],
            "charmes": [2, 2],
            "chatillonsurseine": [2, 2],
            "chaumont": [2],
            "cochem": [2, 2],
            "colmar": [2, 2],
            "diekrich": [2, 2],
            "dinant": [2, 2, 2],
            "dunkirk": [2, 2, 2],
            "echternach": [2, 2],
            "epinal": [3, 2, 3],
            "euskirchen": [2, 2],
            "florennes": [2, 2, 2],
            "formerie": [2, 2],
            "fountainbleau": [2, 2, 2],
            "fumay": [2, 2],
            "gembloux": [2],
            "guise": [2, 2],
            "haguenau": [2, 2, 2],
            "hasselt": [2, 2],
            "homburg": [2, 2],
            "huy": [2, 2],
            "ingelheim": [2, 2],
            "kaiserlautern": [2, 2, 2],
            "karlsruhe": [2, 2],
            "kreuznach": [0, 2, 2, 2, 2],
            "langres": [2, 2],
            "larocheenardenne": [2],
            "leplessisbelleville": [2, 2, 2],
            "lesmureaux": [2, 2, 2],
            "leuven": [2, 2],
            "liege": [2, 2],
            "limburg": [2, 2],
            "luneville": [2, 2, 2],
            "luxembourg": [0, 2, 2, 2, 2],
            "malmedy": [2, 2],
            "mazerny": [2, 2],
            "merzig": [2, 2],
            "montdidier": [2, 2, 2],
            "montereaufautyonne": [2, 2],
            "montmorency": [0, 2, 2, 2],
            "montreuil": [2, 2],
            "moubeuge": [2, 2, 2],
            "nancy": [2, 2],
            "neufchateau": [2, 2],
            "nogentsurseine": [2, 2],
            "oudenaarde": [2, 2],
            "paris": [0, 2, 2, 2, 2],
            "pontoise": [2, 2],
            "provins": [0, 2, 2, 2],
            "pruem": [2, 2],
            "remagen": [2, 2],
            "rochfort": [2, 2],
            "sarrebourg": [2, 2],
            "sarrenbrucken": [2, 2],
            "sarrewerden": [2, 2, 2],
            "sedan": [2, 2, 2],
            "sens": [2],
            "sezanne": [2, 2],
            "simmern": [2, 2],
            "speyer": [2, 2],
            "stdizier": [2, 2],
            "torcy": [2, 2, 2, 2],
            "troyes": [2, 2],
            "vervins": [2, 2],
            "ypres": [2, 3, 2],
            "arras": [2, 2],
            "barleduc": [2, 2],
            "chalonsenchampagne": [2, 2],
            "chateauthierry": [0, 2, 3, 2],
            "chatillonsurmarne": [2, 2],
            "compiegne": [3, 2, 3],
            "freiburg": [2, 2],
            "ghent": [2, 2],
            "hazebrouck": [3, 2, 2],
            "labuissiere": [3, 2],
            "laon": [2, 2],
            "lille": [2, 2],
            "longwy": [2, 2],
            "meaux": [3, 2, 3],
            "metz": [0, 2, 3, 2],
            "montmirail": [2, 2],
            "morhange": [2, 2],
            "noyon": [2, 2],
            "peronne": [0, 2, 2, 3],
            "rethel": [2, 2],
            "saintemenehould": [2, 2],
            "soissons": [0, 2, 2, 3],
            "stavold": [2, 2],
            "stenay": [0, 2, 2, 3],
            "strasbourg": [2, 2],
            "thionville": [0, 0, 0, 2],
            "verdun": [3, 2, 3, 2],
            "villersbretonneux": [3, 2, 3],
            "vouziers": [2, 2],
        }
        cases = [(city, d, n) for city, line in sorted(counts.items()) for d, n in enumerate(line) if n]
        parents = approach_parents()
        for entry in [node for node in fields if node.find("MapFileName") is None]:
            self.assertEqual(entry.attrib["Variant"], parents.pop(entry.attrib["Name"]))
            self.assertEqual([node.tag for node in entry], ["LuaMapScriptName", "RegionEffectGenerators"])
            self.assertEqual(entry.findtext("LuaMapScriptName"), r"lua\MapScripts\V2_ModSettingsApproachRelay.lua")
        self.assertFalse(parents)
        fields = [entry for entry in fields if "Variant" not in entry.attrib or entry.find("MapFileName") is not None]
        last = {"thionville": (6740, 12420)}  # Ornes
        for (city, depth, count), entry, call in zip(cases, fields, deploy.call_args_list, strict=True):
            folder, pins, spec, width = call.args
            name = city + "abcde"[depth]
            self.assertEqual(folder, package.WORK / "baked" / name)
            self.assertEqual((pins, width), (Path("maps", name, "land.json").read_bytes(), 960))
            leaf = entry.attrib["Name"]
            slug = {
                "briennelechateau": "BRIENNE_LE_CHATEAU",
                "chatillonsurseine": "CHATILLON_SUR_SEINE",
                "larocheenardenne": "LA_ROCHE_EN_ARDENNE",
                "leplessisbelleville": "LE_PLESSIS_BELLEVILLE",
                "lesmureaux": "LES_MUREAUX",
                "montereaufautyonne": "MONTEREAU_FAUT_YONNE",
                "nogentsurseine": "NOGENT_SUR_SEINE",
                "stdizier": "ST_DIZIER",
                "barleduc": "BAR_LE_DUC",
                "chalonsenchampagne": "CHALONS_EN_CHAMPAGNE",
                "chateauthierry": "CHATEAU_THIERRY",
                "chatillonsurmarne": "CHATILLON_SUR_MARNE",
                "saintemenehould": "SAINTE_MENEHOULD",
                "stavold": "ST_AVOLD",
                "villersbretonneux": "VILLERS_BRETONNEUX",
            }.get(city, city.upper())
            self.assertTrue(leaf.startswith(f"V2_{slug}_D{depth}_"))
            self.assertEqual(spec["leaf"], leaf)
            self.assertEqual(entry.findtext("MapFileName"), leaf + ".ted")
            self.assertEqual(entry.findtext("LuaMapScriptName"), r"lua\MapScripts\V2_ModSettingsMarchRelay.lua")
            for bank, sign in (("NORTH", 1), ("SOUTH", -1)):
                starts = spec["starts"][bank]
                self.assertEqual(len(starts), count)
                self.assertTrue(all(y * sign > 0 for _, y in starts))
            north = city in {
                "abbeville",
                "amiens",
                "beauvais",
                "briennelechateau",
                "chantilly",
                "charmes",
                "chatillonsurseine",
                "chaumont",
                "dunkirk",
                "epinal",
                "formerie",
                "fountainbleau",
                "langres",
                "leplessisbelleville",
                "lesmureaux",
                "luneville",
                "montdidier",
                "montereaufautyonne",
                "montreuil",
                "nancy",
                "neufchateau",
                "nogentsurseine",
                "pontoise",
                "sens",
                "sezanne",
                "stdizier",
                "torcy",
                "troyes",
                "ypres",
                "arras",
                "barleduc",
                "chalonsenchampagne",
                "chatillonsurmarne",
                "chateauthierry",
                "meaux",
                "montmirail",
                "soissons",
                "villersbretonneux",
                "saintemenehould",
                "compiegne",
                "labuissiere",
                "hazebrouck",
            }
            self.assertEqual(spec["home"][1] > 0, north)
            advance = {
                "calais": -19200,
                "kreuznach": 19200,
                "montmorency": -19200,
                "paris": -19200,
                "provins": -19200,
                "verdun": -22400,
                "chateauthierry": 19200,
                "rethel": 19200,
            }.get(city, 22400)
            rear, far = ("away", "home") if north != (advance < 0) else ("home", "away")
            if city in last:
                x, y = last[city]
                self.assertEqual(spec[rear], [x, y - advance])
            last[city] = spec[far]

    def reject_player_shortcuts(self, files):
        for name in player_front.ADAPTERS:
            key = march.SCRIPTS + name + ".lua"
            with self.subTest(key=key), self.assertRaises(ValueError):
                player_front.check_player(files | {key: files[key] + b" -- altered"})
        for key, bad in (
            ("extra.lua", b"V2Engine"),
            ("bad.xml", b"V2_TEST"),
            ("bad.dll", b""),
            ("bad.lua", b"Force_Team_Win"),
            ("late.lua", b"Move_Camera"),
            ("x/v2_marchorders.lua", b""),
        ):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                player_front.check_player(files | {key: bad})

    def test_integrated_uses_played_relief_revision_not_daily_scripts(self):
        files = package.combine(self.pair, self.order, b"tile")
        sources = {"mod/" + name: self.order[name] for name in package.RELIEF_SCRIPTS}
        with patch.object(package, "snapshot", return_value=sources) as snapshot:
            package.verify_trial(files, self.pair, self.order, b"tile")
            snapshot.assert_called_once_with("d5b5b3fb42e2555140c1b07af8a9d4de0001d31c", set(sources))
            # Even identical archive and extraction bytes must match the original reviewed source.
            changed = {package.LUA + "V2/Store.lua": b"return {}"}
            with self.assertRaises(ValueError):
                package.verify_trial(files | changed, self.pair, self.order | changed, b"tile")

    @patch.object(package, "ORDER_REVISION", "HEAD")
    def test_direct_verification_rejects_unsafe_sources(self):
        files = package.combine(self.pair, self.order, b"tile")
        package.verify_trial(files, self.pair, self.order, b"tile")
        for name in (package.RELIEF_XML, package.RELIEF_XML.lower(), "V2_TEST.lua"):
            extra = {name: self.order[package.RELIEF_XML]}
            with self.subTest(name=name), self.assertRaises(ValueError):
                package.verify_trial(files | extra, self.pair | extra, self.order, b"tile")

    @patch.object(package, "ORDER_REVISION", "HEAD")
    def test_no_overlay_or_altered_payload(self):
        for conflict in ("A", "a"):
            with self.assertRaises(ValueError):
                package.combine(self.pair, self.order | {conflict: b"alias"}, b"tile")
        files = package.combine(self.pair, self.order, b"tile")
        package.verify_trial(files, self.pair, self.order, b"tile")
        with self.assertRaises(ValueError):
            package.verify_trial(files | {"extra": b""}, self.pair, self.order, b"tile")
        for name in files:
            changed = files[name] + b" " if name not in (META, package.CONFIG) else self.order[name]
            with self.subTest(changed=name), self.assertRaises(ValueError):
                package.verify_trial(files | {name: changed}, self.pair, self.order, b"tile")
            with self.subTest(missing=name), self.assertRaises(ValueError):
                package.verify_trial({k: v for k, v in files.items() if k != name}, self.pair, self.order, b"tile")


class DepotTest(DailyPair):
    def setUp(self):
        super().setUp()
        self.pair = compose(*self.sources, b"art", "Quote first", "6")
        self.files = package.depot_daily("HEAD", self.pair, historical=True)

    def verify(self, files):
        package.verify_depot(files, self.pair, self.sources, "HEAD", historical=True)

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
                package.depot_daily("HEAD", self.pair, historical=True)

    def test_reject_collisions_and_malformed_text(self):
        for path in (package.DEPOT, package.DEPOT.lower()):
            with self.assertRaises(ValueError):
                package.depot_daily("HEAD", self.pair | {path: b"other"}, historical=True)
        header, first, second = rows(self.pair)
        for line in (first[:-1], ["text_v2_depot_1", *first[1:]], [*first[:-1], "V2 Depot I (2 turns)"]):
            with self.assertRaises(ValueError):
                package.depot_daily(
                    "HEAD", self.pair | {CSV: package.encode_rows([header, line, second])}, historical=True
                )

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

    def test_wrong_base_pair(self):
        for historical in (True, False):
            wrong = self.pair | {"A": b"different field"}
            files = package.depot_daily("HEAD", wrong, historical=historical)
            with self.subTest(historical=historical), self.assertRaises(ValueError):
                package.verify_depot(files, wrong, self.sources, "HEAD", historical=historical)
            with self.assertRaises(ValueError):
                package.verify_depot(files, self.pair, self.sources, "HEAD", historical=historical)


class SiteTest(DailyPair):
    def setUp(self):
        super().setUp()
        self.pair = compose(*self.sources, b"site art", "May only", "6")
        self.files = package.depot_daily("HEAD", self.pair)

    def test_site_first_not_instead_of_i(self):
        package.verify_depot(self.files, self.pair, self.sources, "HEAD")
        self.assertEqual(self.files.keys() - self.pair.keys(), {"Data/XML/V2_DepotSite.xml"})
        self.assertEqual(ET.fromstring(self.files[META]).findtext("ModInfo/VersionLow"), "11")
        site, first, second, tech = ET.fromstring(self.files[package.SITE])
        stock = "STRATEGIC_STRUCTURE_Supply_Depot_01"
        new = "STRATEGIC_STRUCTURE_Supply_Depot_Staging"
        self.assertEqual(site.attrib, {"Name": new, "Classification": "StrategicStructure", "Variant": stock})
        self.assertEqual(
            {tag.tag: tag.text for tag in site.find("StrategicStructureComponent")},
            {
                "Level": "0",
                "RegionSupplyCapModifier": "0",
                "EnemyEspionageTheftSupplyReduction": "0",
                "TurnsToBuild": "0",
                "UpgradesTo": stock,
            },
        )
        self.assertEqual(tech.attrib, {"Name": "TECH_NODE_Storage_And_Preservation_1", "Modify": ""})
        unlocks = tech.find("TechTreeNodeComponent/FactionBuildableTypesUnlocked")
        self.assertEqual(unlocks.attrib, {"overwrite": ""})
        for number, (faction, entry) in enumerate(zip((first, second), unlocks, strict=True), 1):
            name = f"Faction{number}_Strategic"
            self.assertEqual(faction.attrib, {"Name": name, "Modify": ""})
            builds = faction.find("FactionComponent/BuildableStrategicStructureObjects")
            self.assertEqual(builds.attrib, {"append": ""})
            self.assertEqual([node.text for node in builds], [new])
            self.assertEqual(entry.findtext("Faction"), name)
            self.assertEqual([node.text for node in entry.find("Types")], [new, stock])
        self.assertEqual(
            rows(self.files),
            [
                *rows(self.pair),
                ["TEXT_V2_DEPOT_SITE", "", "", *(["V2 Depot Site"] * 20)],
                ["TEXT_V2_DEPOT_SITE_DESC", "", "", *(["No supply capacity. Test site only. Do not upgrade."] * 20)],
            ],
        )

    def test_committed_site_changes(self):
        key = "mod/" + package.SITE
        source = self.files[package.SITE]
        for old, new in (
            (b'Depot_01"', b'Depot_02"'),
            (b"<Level>0", b"<Level>1"),
            (b"CapModifier>0", b"CapModifier>400"),
            (b"Reduction>0", b"Reduction>100"),
            (b"TurnsToBuild>0", b"TurnsToBuild>2"),
            (b"Depot_01</UpgradesTo>", b"Depot_02</UpgradesTo>"),
            (b"SITE_DESC", b"SITE"),
            (b"append", b"overwrite"),
            (b"overwrite", b"append"),
            (b"Faction2_Strategic", b"Faction1_Strategic"),
            (b"Faction1_Strategic</Faction>", b"Faction2_Strategic</Faction>"),
            (b"Preservation_1", b"Preservation_2"),
            (b"Depot_01</entry>", b"Depot_Staging</entry>"),
            (b"</Level>", b"</Level><StrategicPrice>0</StrategicPrice>"),
        ):
            blob = source.replace(old, new, 1)
            self.assertNotEqual(blob, source)
            with (
                self.subTest(old=old),
                patch.object(package, "snapshot", return_value={key: blob}),
                self.assertRaises(ValueError),
            ):
                package.depot_daily("HEAD", self.pair)
        root = ET.fromstring(source)
        types = root.find(".//Types")
        types[:] = reversed(list(types))
        with patch.object(package, "snapshot", return_value={key: ET.tostring(root)}), self.assertRaises(ValueError):
            package.depot_daily("HEAD", self.pair)

    def test_collisions_and_bad_locales(self):
        for name in (package.DEPOT, package.SITE.lower()):
            with self.assertRaises(ValueError):
                package.depot_daily("HEAD", self.pair | {name: b"extra"})
        for column, change in (
            (0, " text_v2_depot_site_desc "),
            (0, "TEXT_V2_DEPOT_1"),
            (-1, "V2 DEPOT SITE"),
            (-1, ""),
        ):
            lines = rows(self.pair)
            lines[1][column] = change
            with self.assertRaises(ValueError):
                package.depot_daily("HEAD", self.pair | {CSV: package.encode_rows(lines)})

    def test_extracted_site_only(self):
        lines = rows(self.files)
        lines[-1][-1] = "Upgrade now"
        for changed in (
            {CSV: package.encode_rows(lines)},
            {CSV: package.encode_rows(lines[:-1])},
            {package.DEPOT: Path("mod", package.DEPOT).read_bytes()},
            {package.SUPPLY: b"extra"},
            {package.CONFIG: self.files[package.CONFIG].replace(b"DepotSite", b"Depot")},
            {META: self.files[META].replace(b">11<", b">10<")},
            {META: self.files[META].replace(b"May only", b"Buy twice")},
            {package.SITE: self.files[package.SITE].replace(b">0<", b">2<")},
            {"TheGreatWar_Mod.jpg": b"other"},
        ):
            with self.subTest(keys=list(changed)), self.assertRaises(ValueError):
                package.verify_depot(self.files | changed, self.pair, self.sources, "HEAD")


class DepotStockTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.src = Path(directory.name)
        self.depot = self.stock(
            "Objects/Strategic_Objects/Strategic_Structure_Objects",
            """
<ObjectTypeClass Name="STRATEGIC_STRUCTURE_Supply_Depot_01" Variant="Base_Strategic_Structure"
 Classification="StrategicStructure">
<EncyclopediaComponent>
<ObjectNameTextID>TEXT_NAME_STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01</ObjectNameTextID>
</EncyclopediaComponent>
<StrategicStructureComponent><Category>SupplyDepot</Category><Level>1</Level>
<RegionSupplyCapModifier>400</RegionSupplyCapModifier><RequiresTechTreeUnlock>true</RequiresTechTreeUnlock>
<TurnsToBuild>0</TurnsToBuild><UpgradesTo>STRATEGIC_STRUCTURE_Supply_Depot_02</UpgradesTo>
<EnemyEspionageTheftSupplyReduction>100</EnemyEspionageTheftSupplyReduction></StrategicStructureComponent>
</ObjectTypeClass>""",
        )
        self.set_price(600)
        structures = [
            f"STRATEGIC_STRUCTURE_{name}_0{tier}"
            for name in ("Air_Field", "Field_Hospital", "Mechanic_Garage", "Canteen", "SafeHouse", "Supply_Depot")
            for tier in ("12345" if name == "Supply_Depot" else "123")
        ]
        entries = "".join(f"<entry>{name}</entry>" for name in structures)
        self.factions = []
        awards = ""
        for base in ("Faction1", "Faction2"):
            self.factions.append(
                self.stock(
                    f"Objects/Misc/{base}_Strategic",
                    f'<ObjectTypeClass Name="{base}_Strategic" Classification="Faction" Variant="{base}">'
                    f"<FactionComponent><BuildableStrategicStructureObjects>{entries}</BuildableStrategicStructureObjects>"
                    "</FactionComponent></ObjectTypeClass>",
                )
            )
            awards += (
                f"<entry><Faction>{base}_Strategic</Faction><Types><entry>{structures[-5]}</entry></Types></entry>"
            )
        self.tech = self.stock(
            "Objects/Strategic/Strategic_Tech_Tree_Objects",
            '<ObjectTypeClass Name="TECH_NODE_Storage_And_Preservation_1" Classification="TechTreeNode">'
            f"<TechTreeNodeComponent><FactionBuildableTypesUnlocked>{awards}</FactionBuildableTypesUnlocked>"
            "</TechTreeNodeComponent></ObjectTypeClass>",
        )
        self.effect = self.stock(
            "Effects/Research_Effect_Generators",
            '<EffectTypeClass Name="SourcedMaterials_StrategicStructures_Cost_Reduction_Effect"><ComponentTypes>'
            '<Entry type="ModifyPlayerObjectPriceEffectComponentTypeClass" network="server">'
            f"<ObjectTypes>{entries.replace('entry', 'Entry')}</ObjectTypes><IsAdditive>True</IsAdditive>"
            "<ModifierValue>-200</ModifierValue></Entry></ComponentTypes></EffectTypeClass>",
        )

    def set_price(self, base):
        tree = ET.parse(self.depot)
        node = tree.getroot()[0]
        for tag in ("AttributeDirectoryComponent", "DynamicBaseValues", "Entry"):
            node = ET.SubElement(node, tag)
        ET.SubElement(node, "Key").text = "StrategicPrice"
        ET.SubElement(ET.SubElement(node, "Value"), "OverrideValue").text = str(base)
        tree.write(self.depot)

    def stock(self, name, node):
        path = self.src / "xml" / (name + ".xml")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(f"<ObjectTypeList>{node}</ObjectTypeList>")
        return path

    def test_buyer_replay(self):
        # Synthetic only: the sealed private check binds the shipped code by hash.
        buyer = self.src / "lua/AI/TGWStrategicAI.lua"
        buyer.parent.mkdir(parents=True)
        stub = """BuildingPriorities = {}
Gold_BuildUpgradedStructureMinimum = 1
function TGWStrategicAI:Build(region)
    local offer = PGAI.AIUtilStrategic_Get_Buildable_Structure_List(region)[0]
    local current = PGAI.AIUtilStrategic_Get_Region_Structures(region)[0]
    PGAI.AIUtilStrategic_Get_Buildable_Structure_List_Count(region)
    PGAI.AIUtilStrategic_Get_Region_Structures_Count(region)
    if not offer or self.StrategicGoldBalance < offer.BuildCost then return false end
    if current and current.Name == offer.Name then return false end
    PGAI.AIUtilStrategic_Build_Object(offer.Name, region)
    self:UpdateCurrency()
    return true
end"""
        lua = Path(os.environ.get("TWWF_CHECK_ENV", package.WORK / "checks")) / "usr/bin/lua5.1"
        command = [lua, "tools/lua/finish.lua", self.src, str(self.src) + "/", "rain"]
        buyer.write_text(stub)
        subprocess.run(command, check=True, cwd=package.ROOT)
        buyer.write_text(stub.replace("self:UpdateCurrency()", ""))
        result = subprocess.run(command, check=False, cwd=package.ROOT, capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b"purchase counts", result.stderr)

    def test_same_landing_strip(self):
        data = self.tech.read_text().replace("Storage_And_Preservation", "Air_Support_System")
        data = data.replace(package.DEPOT_ID, "STRATEGIC_STRUCTURE_Air_Field_01")
        self.tech.write_text(
            data.replace("<TechTreeNodeComponent>", "<TechTreeNodeComponent><UnlockPointCost>1</UnlockPointCost>")
        )
        match = self.depot.read_text().replace("Supply_Depot", "Air_Field").replace("SupplyDepot", "Airfield")
        self.depot.write_text(match.replace(">600<", ">500<"))
        seats = "".join(
            f"<entry>{n}</entry>" for n in ("Faction1_Strategic", "Faction2_Strategic", "Faction1", "Faction2")
        )
        rain = self.stock(
            "Objects/Strategic/Strategic_Region_Effects",
            '<ObjectTypeClass Name="Strategic_Region_Effect_Rainy_Season"><StrategicRegionEffectComponent>'
            f"<AffectsFactions>{seats}</AffectsFactions><AffectsFactionTypes>{seats}</AffectsFactionTypes>"
            "</StrategicRegionEffectComponent></ObjectTypeClass>",
        )
        package.rain_stock(self.src)
        for target, term in (
            (self.tech, "Faction1_Strategic"),
            (self.factions[1], "Air_Field_01"),
            (self.depot, "500"),
            (rain, "Faction2_Strategic"),
        ):
            original = target.read_text()
            self.assertIn(term, original)
            target.write_text(original.replace(term, "other"))
            with self.assertRaises(ValueError):
                package.rain_stock(self.src)
            target.write_text(original)

    def test_require_empty_sidings(self):
        tree = ET.parse(self.depot)
        for index, bonus in enumerate((10, 25, 40), 1):
            node = ET.SubElement(tree.getroot(), "ObjectTypeClass", Name=f"STRATEGIC_STRUCTURE_Canteen_0{index}")
            node.append(
                ET.fromstring(
                    f"<StrategicStructureComponent><Level>{index}</Level><Category>Canteen</Category>"
                    "<RegionSupplyCapModifier>0</RegionSupplyCapModifier><TurnsToBuild>0</TurnsToBuild>"
                    "<RequiresTechTreeUnlock>true</RequiresTechTreeUnlock>"
                    f"<CarePackageCostReduction>0.{index}</CarePackageCostReduction>"
                    f"<ConstructionBonusRegionMaxMoraleModifier>{bonus}</ConstructionBonusRegionMaxMoraleModifier>"
                    "</StrategicStructureComponent>"
                )
            )
        tree.write(self.depot)
        package.sidings_stock(self.src)
        for field in (
            "RegionSupplyCapModifier",
            "CarePackageCostReduction",
            "ConstructionBonusRegionMaxMoraleModifier",
        ):
            for value in tree.findall(f"ObjectTypeClass/StrategicStructureComponent/{field}"):
                original = value.text
                value.text = "100"
                tree.write(self.depot)
                with self.subTest(field=field, original=original), self.assertRaises(ValueError):
                    package.sidings_stock(self.src)
                value.text = original

    def test_stock_drift(self):
        package.depot_stock(self.src)
        for path, old, new in (
            (self.depot, "Base_Strategic_Structure", "Other"),
            (self.depot, "Depot_01", "Depot_02"),
            (self.depot, ">1<", ">2<"),
            (self.depot, "400", "401"),
            (self.depot, "600", "400"),
            (self.depot, "true", "false"),
            (self.depot, ">0<", ">2<"),
            (self.depot, "Depot_02", "Depot_03"),
            (self.tech, "Faction2", "Faction1"),
            (self.tech, "Depot_01", "Depot_02"),
            (self.tech, "</Types>", "<entry>More</entry></Types>"),
            (self.effect, "-200", "-100"),
            (self.effect, "Depot_05", "Depot_Staging"),
            (self.factions[0], "Depot_04", "Depot_05"),
            (self.factions[1], "Depot_05", "Depot_Staging"),
        ):
            original = path.read_text()
            path.write_text(original.replace(old, new, 1))
            with self.subTest(name=path.stem, old=old), self.assertRaises(ValueError):
                package.depot_stock(self.src)
            path.write_text(original)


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
    def test_campaign_layer_seal_rechecks_every_pin_after_validation(self):
        with tempfile.TemporaryDirectory(dir=package.ROOT) as tmp, patch.object(package, "WORK", Path(tmp).resolve()):
            root = package.WORK
            source = root / "field.ted"
            data = b"signed land"
            source.write_bytes(data)
            name = "V2/Data/Art/Maps/field.ted"
            files = {name: package.CampaignLayer(source, package.digest(data))}
            self.assertEqual(package.checksums(files), package.checksums({name: data}))
            files["SHA256SUMS"] = package.checksums(files)
            out = root / "ok"
            out.mkdir()
            path, pin = package.archive_check(files, out, "front.zip", lambda _: None)
            self.assertEqual(pin, package.digest((root / path).read_bytes()))
            self.assertEqual((out / name).read_bytes(), data)
            out = root / "changed"
            out.mkdir()
            with self.assertRaisesRegex(ValueError, "sample drift"):
                package.archive_check(files, out, "front.zip", lambda _: source.write_bytes(b"altered map"))
            self.assertFalse((out / "front.zip").exists())
            source.unlink()
            source.symlink_to(root / "ok" / name)
            with self.assertRaisesRegex(ValueError, "unsafe sample"):
                stage(root / "stage", files)

    def test_rain_blocks_only_new_airfields(self):
        with tempfile.TemporaryDirectory(dir=package.ROOT) as tmp, patch.object(package, "WORK", Path(tmp).resolve()):
            out = package.WORK / "seal"
            out.mkdir()
            selected = []
            package.campaign_archive("HEAD", out, selected.append, kit="rain")
            self.assertEqual(selected, [out / package.TEST_ROOT])
            files = package.readback(selected[0])
            effect = "Data/XML/V2_Rain.xml"
            self.assertEqual(set(files), {META, package.CONFIG, package.ART, effect, CSV})
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(files)
            identity = ET.fromstring(files[META]).find("ModInfo")
            self.assertEqual(identity.findtext("Name"), "V2_TEST rain")
            self.assertEqual(identity.findtext("ModTypeText"), package.GENERAL)
            self.assertEqual((out / "INSTALL.md").read_bytes(), Path(package.RAIN_GUIDE).read_bytes())
            game_data.check_xml(selected[0], None)
            links = ET.fromstring(files[package.CONFIG]).findall("ModConfig/AdditionalGameObjectXMLFiles/Entry")
            self.assertEqual([entry.text for entry in links], ["V2_Rain.xml"])
            package.rain_rule(files[effect])
            with self.assertRaises(ValueError):
                package.rain_rule(files[effect].replace(b"Air_Field_01", b"Air_Field_02"))
            with self.assertRaises(ValueError):
                package.rain_rule(files[effect].replace(b"<Limiters>", b"<AffectsFactions/><Limiters>"))
            (rain,) = ET.fromstring(files[effect])
            self.assertEqual(rain.attrib, {"Name": "Strategic_Region_Effect_Rainy_Season", "Modify": ""})
            blocked = rain.findall("StrategicRegionEffectComponent/Limiters/BlocksStructureTypes/entry")
            self.assertEqual([entry.text for entry in blocked], ["STRATEGIC_STRUCTURE_Air_Field_01"])
            self.assertEqual(
                [row[0] for row in rows(files)[1:]], [node.text for node in rain.find("EncyclopediaComponent")]
            )

    def campaign_rule(self, kit):
        with tempfile.TemporaryDirectory(dir=package.ROOT) as tmp, patch.object(package, "WORK", Path(tmp).resolve()):
            out = package.WORK / kit
            out.mkdir()
            package.campaign_archive("HEAD", out, lambda root: game_data.check_xml(root, None), kit=kit)
            files = package.readback(out / package.TEST_ROOT)
            key = f"Data/XML/V2_{kit.capitalize()}.xml"
            self.assertEqual(set(files), {META, package.CONFIG, package.ART, key, CSV})
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(files)
            self.assertEqual((out / "INSTALL.md").read_bytes(), Path(package.CAMPAIGN_GUIDES[kit]).read_bytes())
            self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST " + kit)
            (group,) = ET.fromstring(files[package.CONFIG]).find("ModConfig")
            (link,) = group
            self.assertEqual((group.tag, link.text), ("AdditionalGameObjectXMLFiles", Path(key).name))
            return files

    @staticmethod
    def _commission_regions():
        # Synthetic starting layout: 105 real towns, two empty controls, 44 spacers.
        root = ET.Element("Regions")
        for i in range(1, 150):
            region = ET.SubElement(root, "Region", Id=str(i))
            prefix = "Strategic" if i <= package.TOWN_COUNT else "Spacer"
            ET.SubElement(region, "ObjectTypeName").text = f"{prefix}_Region_{i}"
            if i <= package.TOWN_COUNT:
                ET.SubElement(region, "StartingOwnerFaction").text = package.DEPOT_FACTIONS[0]
            if i in range(40, 61):
                ET.SubElement(ET.SubElement(region, "StartingStructures"), "Entry").text = package.DEPOT_ID
        return root

    def _check_commission_seal(self, files, out):
        self.assertEqual(len(files), 15)
        self.assertFalse(any("regions" in key.casefold() for key in files))
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST commission")
        self.assertEqual((out / "INSTALL.md").read_bytes(), Path(package.COMMISSION_GUIDE).read_bytes())
        self.assertIn(b"1, 2, 3, 4, 5, 6, 7, 8,", files[package.LUA + "V2/Mechanics/commissionData.lua"])
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only(files)
        (binding,) = ET.fromstring(files["Data/XML/V2_Works.xml"])
        self.assertEqual([field.tag for field in binding], ["LuaMapScriptName"])
        card = ET.fromstring(files["Data/XML/V2_Commission.xml"])
        first, ready, *higher = card.findall("ObjectTypeClass[StrategicStructureComponent]")
        self.assertEqual(
            (first.get("Name"), first.findtext("StrategicStructureComponent/UpgradesTo")),
            (package.WORKS_ID, package.DEPOT_ID),
        )
        self.assertEqual(
            (first.get("Variant"), ready.attrib), (package.DEPOT_ID, {"Name": package.DEPOT_ID, "Modify": ""})
        )
        self.assertEqual([n.findtext(".//OverrideValue") for n in [first, ready]], ["600", "200"])
        self.assertEqual([n.findtext(".//RegionSupplyCapModifier") for n in [first, ready]], ["0", "400"])
        self.assertEqual([n.findtext(".//EnemyEspionageTheftSupplyReduction") for n in [first, ready]], ["0", "100"])
        self.assertEqual([n.findtext(".//Level") for n in [first, ready, *higher]], list("123456"))
        self.assertEqual([n.text for n in card.findall(".//BlocksStructureTypes/entry")], [package.DEPOT_ID])
        for group in ("BuildableStrategicStructureObjects", "Types"):
            self.assertEqual([n.text for n in card.findall(f".//{group}/entry")].count(package.WORKS_ID), 2)
        return binding

    def _reject_custom_regions(self, out, binding, before):
        xml = out / package.TEST_ROOT / "Data/XML"
        where = xml / "Strategic/V2_Regions_1916.xml"
        where.parent.mkdir()
        where.write_bytes(before)
        with self.assertRaisesRegex(ValueError, "unknown/empty root Regions"):
            game_data.check_xml(out / package.TEST_ROOT, None)
        where.unlink()
        ET.SubElement(binding, "StrategicRegionsFileName").text = r"Strategic\V2_Regions_1916.xml"
        book = ET.Element("Instances")
        book.append(binding)
        (xml / "V2_Works.xml").write_bytes(ET.tostring(book))
        with self.assertRaisesRegex(ValueError, "unresolved regions"):
            game_data.check_xml(out / package.TEST_ROOT, None)

    def test_commission_sites(self):
        root = self._commission_regions()
        before = ET.tostring(root)
        replaced = before.replace(package.DEPOT_ID.encode(), package.WORKS_ID.encode())
        name = "CAMPAIGN_STRATEGIC_ALLIES_01"
        with (
            daily_workspace(),
            patch.object(package, "_allied_instance", return_value=name),
            patch.object(package, "depot_stock") as stock,
            patch.object(package, "REGION_DIGEST", package.digest(before)),
        ):
            src = package.WORK / "game/ModTools/src"
            path = src / "xml/Strategic/Regions_1916.xml"
            path.parent.mkdir(parents=True)
            path.write_bytes(before)
            instance = src / "xml/Instances.xml"
            tech = "TECH_NODE_Sourced_Materials_1"
            sides = "".join(
                f"<Entry><Key>{side}</Key><Value><Entry>{tech}</Entry><Entry>{package.DEPOT_TECH}</Entry></Value></Entry>"
                for side in package.DEPOT_FACTIONS
            )
            definition = (
                f'<Instances><Instance Name="{name}"><StartingTechMap>{sides}</StartingTechMap></Instance></Instances>'
            )
            instance.write_text(definition)
            out = package.WORK / "depot"
            out.mkdir()
            package.commission_archive("HEAD", out, lambda root: game_data.check_xml(root, None))
            stock.assert_called_once_with(src)
            files = package.readback(out / package.TEST_ROOT)
            self.assertEqual(path.read_bytes(), before)
            binding = self._check_commission_seal(files, out)
            for owner in package.DEPOT_FACTIONS:
                instance.write_text(
                    definition.replace(f"{owner}</Key><Value><Entry>{tech}", f"{owner}</Key><Value><Entry>other")
                )
                with self.assertRaises(ValueError):
                    package._commission_start(src)
            instance.write_text(definition)
            for wrong in (before + b" ", replaced):
                path.write_bytes(wrong)
                with self.assertRaises(ValueError):
                    package._commission_start(src)
            self._reject_custom_regions(out, binding, before)
        ET.SubElement(root[7], "StartingStructures")
        with self.assertRaises(ValueError):
            package._commission_towns(root)

    @staticmethod
    def _upkeep_fronts():
        # A two-way line of towns; the last edge is to an excluded spacer.
        fronts = ET.Element("ObjectTypeList")
        positions = range(1, 107)
        for i in positions:
            node = ET.SubElement(fronts, "ObjectTypeClass", Classification="StrategicRegion")
            part = ET.SubElement(node, "StrategicRegionComponent")
            ET.SubElement(part, "RegionId").text = str(i)
            links = ET.SubElement(part, "Fronts")
            for other in (i - 1, i + 1):
                if other in positions:
                    ET.SubElement(ET.SubElement(links, "Entry"), "RegionId").text = str(other)
        return package.xml_bytes(fronts)

    def _longwy(self, files, src):
        strategy, manual = ET.fromstring(files["Data/XML/V2_Quartermaster.xml"])
        self.assertEqual(strategy.get("Name"), "CAMPAIGN_STRATEGIC_ALLIES_01")
        self.assertEqual(manual.attrib, {"Name": "FAR_20x25_MAP_02_V1_000_ALLIED_1916", "Modify": ""})
        self.assertEqual([k.tag for k in manual], ["LuaMapScriptName"])
        self.assertEqual(manual.findtext("LuaMapScriptName"), r"lua\MapScripts\V2_FrontA.lua")
        self.assertNotIn(package.FRONT_AGE, files)
        self.assertIn(
            b"('longwy',11,require('MapScripts.V2_TESTOffer'))", files[package.LUA + "MapScripts/V2_FrontA.lua"]
        )
        for script in (package.TEST_SCRIPT, package.TEST_OFFER):
            self.assertEqual(files[package.LUA + "MapScripts/" + Path(script).name], Path(script).read_bytes())
        for name in ("Instances.xml", "GameConstants.xml"):
            original = (src / name).read_bytes()
            (src / name).write_bytes(original + b" ")
            with self.assertRaises(ValueError):
                package._upkeep_offer("HEAD", {}, src)
            (src / name).write_bytes(original)

    def test_upkeep_pattern(self):
        template = Path("mod/Data/XML/V2_Upkeep.xml").read_bytes()
        for key in (b"EVENT_V2_UPKEEP_QUOTE", b"TEXT_V2_UPKEEP_QUOTE"):
            with self.assertRaises(ValueError):
                package._upkeep_reports(template.replace(key, b"WRONG"))
        with self.assertRaises(ValueError):
            package._upkeep_reports(package._upkeep_reports(template))

    def test_upkeep(self):
        regions = self._commission_regions()
        regions[31].find("StartingOwnerFaction").text = package.DEPOT_FACTIONS[1]
        towns, fronts = package.xml_bytes(regions), self._upkeep_fronts()
        instances = b'<Instances><Instance Name="base_simplerts_campaign_region_instance"/></Instances>'
        constants = b"<GameConstants/>"
        with (
            daily_workspace(),
            patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"),
            patch.object(package, "REGION_DIGEST", package.digest(towns)),
            patch.object(package, "FRONTS_DIGEST", package.digest(fronts)),
            patch.object(package, "UPKEEP_INSTANCES", package.digest(instances)),
            patch.object(package, "UPKEEP_CONSTANTS", package.digest(constants)),
        ):
            src = package.WORK / "game/ModTools/src/xml"
            regions_path = src / "Strategic/Regions_1916.xml"
            front_path = src / "Objects/Strategic/Strategic_Regions.xml"
            for path, contents in ((regions_path, towns), (front_path, fronts)):
                path.parent.mkdir(parents=True)
                path.write_bytes(contents)
            (src / "Instances.xml").write_bytes(instances)
            (src / "GameConstants.xml").write_bytes(constants)
            out = package.WORK / "cost"
            out.mkdir()
            package.upkeep_archive("HEAD", out, lambda root: game_data.check_xml(root, None))
            files = package.readback(out / package.TEST_ROOT)
            self.assertEqual(len(files), 19)
            self._longwy(files, src)
            config = ET.fromstring(files[package.CONFIG]).find("ModConfig")
            self.assertEqual(
                [(c.tag, c.findtext("Entry")) for c in config],
                [
                    ("AdditionalGameObjectXMLFiles", "V2_Upkeep.xml"),
                    ("AdditionalInstancesXMLFiles", "V2_Quartermaster.xml"),
                ],
            )
            cards = ET.fromstring(files["Data/XML/V2_Upkeep.xml"])
            self.assertEqual(
                [card.get("Name") for card in cards],
                [
                    f"EVENT_V2_UPKEEP_{tag}"
                    for tag in ("QUOTE", "JUNE", "JUNE_LONGWY", "JUNE_METZ", "JULY", "JULY_LONGWY", "JULY_METZ", "STOP")
                ],
            )
            for card in cards:
                self.assertEqual(
                    card.findtext("EncyclopediaComponent/ObjectDescriptionTextID"),
                    card.get("Name").replace("EVENT_", "TEXT_"),
                )
                panel = card.find("StrategicEventComponent")
                self.assertEqual(panel.findtext("GUIEventStartPaneType"), "HistoricalReferenceEventPane")
                self.assertEqual(panel.findtext("CompletionType"), "Auto")
                self.assertEqual(panel.findtext("DisplayFromUnreadQueue"), "False")
                self.assertEqual(panel.findtext("Objectives/Entry/ObjectiveType"), "DisplayOnly")
                self.assertEqual(len(panel.find("FactionRewards")), 0)
                self.assertIsNone(panel.find(".//Amount"))
            self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST upkeep")
            self.assertEqual((out / "INSTALL.md").read_bytes(), Path(package.UPKEEP_GUIDE).read_bytes())
            rows_lua = files[package.LUA + "V2/Mechanics/upkeepData.lua"]
            self.assertIn(b"'32:2:31,33'", rows_lua)
            self.assertIn(b"'105:1:104', '106:0:'", rows_lua)
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(files)
            for path in (regions_path, front_path):
                before = path.read_bytes()
                path.write_bytes(before + b" ")
                with self.assertRaises(ValueError):
                    package._upkeep_graph(src)
                path.write_bytes(before)
        edges = {(i, i + 1) for i in range(1, 105)}
        with self.assertRaises(ValueError):
            package._upkeep_rows(regions, edges)

    def test_bread_choice(self):
        name = "CAMPAIGN_STRATEGIC_ALLIES_01"
        with daily_workspace(), patch.object(package, "_allied_instance", return_value=name):
            out = package.WORK / "offer"
            out.mkdir()
            package.bread_archive("HEAD", out, lambda root: game_data.check_xml(root, None))
            game_data.check_lua(out / package.TEST_ROOT, None, None)
            files = package.readback(out / package.TEST_ROOT)
            self.assertEqual(len(files), 16)
            self.assertIn(package.LUA + "V2/Mechanics/luxury.lua", files)
            self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST bread")
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(files)
            (config,) = ET.fromstring(files[package.CONFIG])
            self.assertEqual(
                [(c.tag, c.findtext("Entry")) for c in config],
                [("AdditionalGameObjectXMLFiles", "V2_Bread.xml"), ("AdditionalInstancesXMLFiles", "V2_Bakers.xml")],
            )
            card, carts, stores = ET.fromstring(files["Data/XML/V2_Bread.xml"])
            self.assertEqual(card.get("Name"), "EVENT_V2_AMIENS_BREAD")
            component = card.find("StrategicEventComponent")
            self.assertEqual(component.findtext("CompletionType"), "PlayerChoice")
            self.assertEqual(component.findtext("DisplayFromUnreadQueue"), "False")
            self.assertIsNone(component.find("FactionRewards"))
            self.assertEqual(len(component.findall(".//Amount")), 2)
            for i, (currency, amount, price) in enumerate(
                (("Resources", "-400", "400 Gold"), ("Supply", "-200", "200 Supply")), 1
            ):
                (side,) = component.find(f"FactionChoiceRewards0{i}")
                self.assertEqual(side.findtext("Faction"), "Faction1_Strategic")
                (reward,) = side.find("Rewards")
                self.assertEqual([r.text for r in reward], ["Currency", currency, amount])
                key = card.findtext(f".//Choice0{i}ButtonTextID")
                (button,) = [r[3] for r in rows(files) if r[0] == key]
                self.assertIn(price, button)

        pane = carts.find("StrategicEventComponent")
        settings = {
            "GUIEventStartPaneType": "HistoricalReferenceEventPane",
            "CompletionType": "Auto",
            "DurationTurns": "0",
            "CanBeFailed": "False",
            "DisplayFromUnreadQueue": "False",
            "TrackWithCompletedEvents": "True",
            "Objectives/Entry/ObjectiveType": "DisplayOnly",
            "GUIEventCompletePaneType": None,
            "FactionRewardAllFactions": None,
        }
        self.assertEqual({key: pane.findtext(key) for key in settings}, settings)
        (replacement,) = stores.find("StrategicEventComponent")
        self.assertEqual((replacement.tag, replacement.attrib), ("FactionRewards", {"overwrite": ""}))
        labels = {row[0]: row[3] for row in rows(files)}
        for i, (receipt, branch, currency, amount, benefit) in enumerate(
            (
                (carts, "CARTS", "Supply", "50", "50 national Supply"),
                (stores, "STORES", "Resources", "100", "100 Gold"),
            ),
            1,
        ):
            attrs = {"Name": f"EVENT_V2_AMIENS_{branch}", "Classification": "StrategicEvent"}
            if receipt is stores:
                attrs["Variant"] = carts.get("Name")
            self.assertEqual(receipt.attrib, attrs)
            event, text = receipt
            (side,) = event.find("FactionRewards")
            self.assertEqual(side.findtext("Faction"), "Faction1_Strategic")
            (reward,) = side.find("Rewards")
            self.assertEqual(event.findall(".//RewardType"), [reward.find("RewardType")])
            self.assertEqual(
                [(r.tag, r.text) for r in reward],
                [("RewardType", "Currency"), ("CurrencyType", currency), ("Amount", amount)],
            )
            quote = labels[card.findtext(f".//Choice0{i}DescriptionTextID")]
            self.assertIn("June", quote)
            self.assertIn(benefit, quote)
            self.assertIn(benefit, labels[text.findtext("ObjectDescriptionTextID")])
            self.assertIn("Amiens", labels[text.findtext("ObjectNameTextID")])

    def test_volunteer_railheads(self):
        files = self.campaign_rule("railheads")
        _, quote = rows(files)
        brit, german, tech = ET.fromstring(files["Data/XML/V2_Railheads.xml"])
        for node, nation, site in ((brit, "British", 35), (german, "German", 61)):
            self.assertEqual(
                node.attrib,
                {"Name": f"V2_Rail_{nation}", "Classification": "Corps", "Variant": f"CORPS_{nation}_Base"},
            )
            (corps,) = node
            (station,) = corps
            self.assertEqual((corps.tag, station.tag), ("CorpsComponent", "StartingStrategicRegion"))
            self.assertEqual(station.text, f"Strategic_Region_{site}")
        self.assertEqual(tech.attrib, {"Name": "TECH_NODE_Recruitment_Drive_1", "Modify": ""})
        labels, unlock = tech
        self.assertEqual((labels.tag, unlock.tag), ("EncyclopediaComponent", "TechTreeNodeComponent"))
        (text,) = labels
        self.assertEqual((text.tag, text.text), ("ObjectDescriptionTextID", quote[0]))
        for location in ("Abbeville", "Paris", "Ghent", "Kreuznach"):
            self.assertIn(location, quote[3])
        (grants,) = unlock
        self.assertEqual((grants.tag, grants.attrib), ("FactionCorpsTypesSpawned", {"overwrite": ""}))
        self.assertEqual(
            [(row.findtext("Faction"), [e.text for e in row.findall("Types/entry")]) for row in grants],
            [
                ("Faction1_Strategic", [brit.get("Name"), "CORPS_French_Base"]),
                ("Faction2_Strategic", [german.get("Name"), "CORPS_German_Base"]),
            ],
        )

    def test_railheads_requires_original_grants(self):
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp)
            tech = src / "xml/Objects/Strategic/Strategic_Tech_Tree_Objects.xml"
            corps = src / "xml/Objects/Misc/Corps_Objects.xml"
            for path in (tech, corps):
                path.parent.mkdir(parents=True)
            stock = ET.Element("ObjectTypeList")
            homes = []
            for nation, site in (("German", 31), ("British", 58), ("French", 1)):
                unit = ET.SubElement(stock, "ObjectTypeClass", Name=f"CORPS_{nation}_Base", Classification="Corps")
                home = ET.SubElement(ET.SubElement(unit, "CorpsComponent"), "StartingStrategicRegion")
                home.text = f"Strategic_Region_{site}"
                homes.append(home)
            unlock = ET.Element("ObjectTypeList")
            node = ET.SubElement(unlock, "ObjectTypeClass", Name="TECH_NODE_Recruitment_Drive_1")
            data = ET.SubElement(node, "TechTreeNodeComponent")
            cost = ET.SubElement(data, "UnlockPointCost")
            cost.text = "1"
            grants = ET.SubElement(data, "FactionCorpsTypesSpawned")
            for side, pair in enumerate((("British", "French"), ("German", "German")), 1):
                row = ET.SubElement(grants, "entry")
                ET.SubElement(row, "Faction").text = f"Faction{side}_Strategic"
                units = ET.SubElement(row, "Types")
                for name in pair:
                    ET.SubElement(units, "entry").text = f"CORPS_{name}_Base"
            ET.ElementTree(stock).write(corps)
            ET.ElementTree(unlock).write(tech)
            package.railheads_stock(src)
            for field in (cost, *homes, *grants.findall("entry/Types/entry")):
                original = field.text
                field.text = "2"
                ET.ElementTree(stock).write(corps)
                ET.ElementTree(unlock).write(tech)
                with self.assertRaises(ValueError):
                    package.railheads_stock(src)
                field.text = original

    def test_ration_sidings(self):
        files = self.campaign_rule("sidings")
        _, tech, *quotes = rows(files)
        unlock, *sites = ET.fromstring(files["Data/XML/V2_Sidings.xml"])
        self.assertEqual(unlock.attrib, {"Name": "TECH_NODE_Controlled_Sobriety_1", "Modify": ""})
        (description,) = unlock
        (text,) = description
        self.assertEqual(
            (description.tag, text.tag, text.text), ("EncyclopediaComponent", "ObjectDescriptionTextID", tech[0])
        )
        self.assertIn("100", tech[3])
        for i, (site, quote, morale) in enumerate(zip(sites, quotes, (10, 25, 40), strict=True), 1):
            self.assertEqual(site.attrib, {"Name": f"STRATEGIC_STRUCTURE_Canteen_0{i}", "Modify": ""})
            component, labels = site
            self.assertEqual(component.tag, "StrategicStructureComponent")
            (cap,) = component
            self.assertEqual((cap.tag, cap.text), ("RegionSupplyCapModifier", "100"))
            self.assertEqual(labels.tag, "EncyclopediaComponent")
            self.assertEqual(
                [(x.tag, x.text) for x in labels],
                [("ObjectDescriptionTextID", quote[0]), ("EncyclopediaDescriptionTextID", quote[0])],
            )
            for fact in ("+100 Supply Pipeline", f"+{morale} maximum morale", f"{i * 10}% less"):
                self.assertIn(fact, quote[3])

    def test_siege_trains(self):
        files = self.campaign_rule("siege")
        _, title, description = rows(files)
        self.assertEqual(title[3], "Siege Train")
        self.assertIn("120 Combat Supply", description[3])
        guns = ET.fromstring(files["Data/XML/V2_Siege.xml"])
        for unit, side in zip(guns, ("Allied", "CP"), strict=True):
            self.assertEqual(unit.attrib, {"Name": f"CORPS_{side}_Siege_Artillery_Base", "Modify": ""})
            corps, labels = unit
            self.assertEqual(corps.tag, "CorpsComponent")
            (capacity,) = corps
            self.assertEqual((capacity.tag, capacity.text), ("RegionSupplyCapModifier", "120"))
            self.assertEqual(labels.tag, "EncyclopediaComponent")
            self.assertEqual(labels.findtext("ObjectNameTextID"), title[0])
            self.assertEqual(labels.findtext("ObjectDescriptionTextID"), description[0])

    def test_siege_refuses_stock_supply(self):
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp)
            path = src / "xml/Objects/Misc/Corps_Objects.xml"
            path.parent.mkdir(parents=True)
            root = ET.Element("ObjectTypeList")
            for side in ("Allied", "CP"):
                gun = ET.SubElement(root, "ObjectTypeClass", Name=f"CORPS_{side}_Siege_Artillery_Base")
                ET.SubElement(ET.SubElement(gun, "CorpsComponent"), "RegionSupplyCapModifier").text = "0"
            tree = ET.ElementTree(root)
            tree.write(path)
            package.siege_stock(src)
            for modifier in root.iter("RegionSupplyCapModifier"):
                modifier.text = "120"
                tree.write(path)
                with self.assertRaises(ValueError):
                    package.siege_stock(src)
                modifier.text = "0"

    def test_field_trials(self):
        files = self.campaign_rule("trials")
        allied, central = ET.fromstring(files["Data/XML/V2_Trials.xml"])
        _, title, french, german, fr_goal, de_goal, complete, lost = rows(files)
        self.assertEqual(title[3], "Field Trials")
        for event, suffix, unit, brief, goal, winner in (
            (allied, "F1_200", "French", french, fr_goal, 1),
            (central, "F2_201", "German", german, de_goal, 2),
        ):
            self.assertEqual(event.attrib, {"Name": "EVENT_OBJ_" + suffix, "Modify": ""})
            rule, labels = event
            self.assertEqual((rule.tag, labels.tag), ("StrategicEventComponent", "EncyclopediaComponent"))
            objectives, rewards = rule
            self.assertEqual(
                ET.canonicalize(ET.tostring(objectives), strip_text=True),
                '<Objectives overwrite=""><Entry><ObjectiveType>BuildObjectTactical</ObjectiveType>'
                f"<ObjectTypes><entry>COMPANY_Infantry_{unit}</entry></ObjectTypes>"
                "<ObjectAmount>2</ObjectAmount></Entry></Objectives>",
            )
            self.assertEqual((rewards.tag, rewards.attrib, len(rewards)), ("FactionRewards", {"overwrite": ""}, 2))
            for seat, row in enumerate(rewards, start=1):
                side, payout = row
                self.assertEqual((side.tag, side.text, payout.tag), ("Faction", f"Faction{seat}_Strategic", "Rewards"))
                award = (
                    (
                        "<Entry><RewardType>Currency</RewardType><CurrencyType>TechPoints</CurrencyType>"
                        "<Amount>1</Amount></Entry>"
                    )
                    if seat == winner
                    else ""
                )
                self.assertEqual(ET.canonicalize(ET.tostring(payout), strip_text=True), f"<Rewards>{award}</Rewards>")
            self.assertIn(f"two regular {unit} infantry companies", brief[3])
            self.assertIn("acknowledge their report to collect one Research Point, even in defeat", brief[3])
            self.assertIn("Acknowledge this report to collect one Research Point", complete[3])
            self.assertIn(unit, goal[3])
            self.assertEqual(labels.findtext("ObjectNameTextID"), title[0])
            self.assertEqual(labels.findtext("ObjectDescriptionTextID"), brief[0])
            info = labels.find("Faction01StrategicEventInfo")
            self.assertEqual(info.findtext("Objective01TextID"), goal[0])
            self.assertEqual(info.findtext("ResultCompleteTextID"), complete[0])
            for outcome in ("Expired", "Failed"):
                self.assertEqual(info.findtext(f"Result{outcome}TextID"), lost[0])

    def test_about_face(self):
        files = self.campaign_rule("turn")
        south, north = ET.fromstring(files["Data/XML/V2_Turn.xml"])
        base = "Firing_Trench_Basic"
        self.assertEqual(south.attrib, {"Name": base, "Modify": ""})
        self.assertEqual(north.attrib, {"Name": base + "_03", "Modify": ""})
        (tooltip,) = south
        labels, directory, construction, settings = north
        self.assertEqual(directory.tag, "AttributeDirectoryComponent")
        (entry,) = directory.find("DynamicBaseValues")
        self.assertEqual(entry.findtext("Key"), "TacticalPrice")
        self.assertEqual(entry.findtext("Value/OverrideValue"), "1")
        self.assertEqual(construction.tag, "StructureConstructionComponent")
        self.assertEqual(construction.findtext("InitialPrice"), "1")
        description = ET.fromstring(files[META]).findtext("ModInfo/Description")
        self.assertIn("arrows up: try Upgrade: 1 to point them down", description)
        _, source, note = rows(files)
        self.assertEqual(tooltip.findtext("ObjectDescriptionTextID"), note[0])
        self.assertEqual(labels.findtext("ObjectNameTextID"), source[0])
        self.assertIn("Upgrade: 1", note[3])
        self.assertIn("face south", note[3])
        self.assertEqual(
            ET.canonicalize(ET.tostring(settings), strip_text=True),
            '<StructureComponent><UpgradesIntoList overwrite=""><Entry>Firing_Trench_Basic</Entry>'
            "</UpgradesIntoList></StructureComponent>",
        )

    def test_refuse_wrong_trench(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "xml/Objects/Prototype_Test/Trench_Firing_Basic.xml"
            path.parent.mkdir(parents=True)
            good = (
                '<ObjectTypeList><ObjectTypeClass Name="Firing_Trench_Basic">'
                "<StructureConstructionComponent><InitialPrice>2</InitialPrice></StructureConstructionComponent>"
                "<AttributeDirectoryComponent><DynamicBaseValues><Entry><Key>TacticalPrice</Key>"
                "<Value><OverrideValue>2</OverrideValue></Value></Entry></DynamicBaseValues></AttributeDirectoryComponent>"
                "<BrushComponent><BrushName>Trench_Firing_Basic_04</BrushName></BrushComponent></ObjectTypeClass>"
                '<ObjectTypeClass Name="Firing_Trench_Basic_03" Variant="Firing_Trench_Basic">'
                "<BrushComponent><BrushName>Trench_Firing_Basic_01</BrushName></BrushComponent>"
                '<StructureComponent><UpgradesIntoList overwrite=""><Entry>Trench_Triangle_Test_03</Entry>'
                "<Entry>Firing_Trench_Advanced_03</Entry></UpgradesIntoList></StructureComponent>"
                "</ObjectTypeClass></ObjectTypeList>"
            )
            path.write_text(good)
            package.turn_stock(Path(tmp))
            for item in [
                "Basic_04",
                "Basic_01",
                "Advanced_03",
                'Variant="Firing_Trench_Basic',
                "InitialPrice>2",
                "OverrideValue>2",
            ]:
                path.write_text(good.replace(item, item + "9"))
                with self.subTest(item=item), self.assertRaises(ValueError):
                    package.turn_stock(Path(tmp))

            for component in ("StructureConstructionComponent", "AttributeDirectoryComponent"):
                path.write_text(good.replace("<StructureComponent>", f"<{component}/><StructureComponent>"))
                with self.subTest(component=component), self.assertRaises(ValueError):
                    package.turn_stock(Path(tmp))

    def test_amiens_uses_the_same_orders_and_research(self):
        intel = self.campaign_rule("intel")
        name = "CAMPAIGN_STRATEGIC_ALLIES_01"
        with daily_workspace(), patch.object(package, "_allied_instance", return_value=name):
            base = package._allied_files("HEAD", "bread", "Bakers")
            out = package.WORK / "pair"
            out.mkdir()
            package.amiens_archive("HEAD", out, lambda root: game_data.check_xml(root, None))
            game_data.check_lua(out / package.TEST_ROOT, None, None)
            paired = package.readback(out / package.TEST_ROOT)
            exclude = {META, package.ART, package.CONFIG, CSV}
            expected = {k: v for files in (base, intel) for k, v in files.items() if k not in exclude}
            self.assertEqual({k: v for k, v in paired.items() if k not in exclude}, expected)
            self.assertEqual(rows(paired), [*rows(base), *rows(intel)[1:]])
            links = ET.fromstring(paired[package.CONFIG]).findall(".//Entry")
            self.assertEqual([node.text for node in links], ["V2_Bread.xml", "V2_Intel.xml", "V2_Bakers.xml"])
            self.assertEqual(ET.fromstring(paired[META]).findtext("ModInfo/Name"), "V2_TEST amiens")
            with self.assertRaises(ValueError):
                package.add_intel("HEAD", paired)
            with self.assertRaises(ValueError):
                package.add_intel("HEAD", base | {CSV: intel[CSV]})

            labels = rows(intel)
            labels[1][0] = labels[1][0].lower()
            for conflict in (
                {"data/Xml/v2_INTEL.Xml": b""},
                {package.CONFIG: paired[package.CONFIG].replace(b"V2_Intel.xml", b"v2_intel.xml")},
                {CSV: package.encode_rows(labels[:2])},
            ):
                with self.assertRaises(ValueError):
                    package.add_intel("HEAD", base | conflict)

    def test_combine_proven_campaign_rules(self):
        kits = ("intel", "rain", "railheads", "trials")
        singles = [self.campaign_rule(kit) for kit in kits]
        with daily_workspace(), patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"):
            files = package._allied_files("HEAD", "bread", "Bakers")
            before = files.copy()
            for invalid in (("intel", "rain", "intel"), ("railheads", "reserve")):
                with self.assertRaises(ValueError):
                    package.add_campaign_rules("HEAD", files, invalid)
                self.assertEqual(files, before)
            package.add_campaign_rules("HEAD", files, iter(kits))
            table = rows(before)
            expected = before.copy()
            names = ["V2_Bread.xml"]
            for kit, single in zip(kits, singles, strict=True):
                path = f"Data/XML/V2_{kit.capitalize()}.xml"
                names.append(Path(path).name)
                expected[path] = single[path]
                table.extend(rows(single)[1:])
            (group,) = ET.fromstring(files[package.CONFIG]).findall("ModConfig/AdditionalGameObjectXMLFiles")
            self.assertEqual([node.text for node in group], names)
            self.assertEqual(rows(files), table)
            self.assertEqual(files, expected | {k: files[k] for k in (package.CONFIG, CSV)})
            folder = package.WORK / "combined"
            package.stage(folder, files)
            game_data.check_xml(folder, None)

    def test_one_intelligence_section(self):
        files = self.campaign_rule("intel")
        key = "Data/XML/V2_Intel.xml"
        first, army, house = ET.fromstring(files[key])
        _, name, description, price, extra, second = rows(files)
        # Shadows in the Night names this research independently of the tech tree.
        self.assertEqual(extra[3], "Agent Housing")
        self.assertIn(f"Research {extra[3]}", description[3])
        self.assertIn("one espionage mission per turn", description[3])
        self.assertIn("Army Intel for 300 Gold", price[3])
        self.assertIn("Safe House I", second[3])
        self.assertIn("two new espionage missions per turn", second[3])
        self.assertEqual(army.attrib, {"Name": "TECH_NODE_Intelligence_Warfare_2", "Modify": ""})
        (tooltip,) = army
        self.assertEqual(tooltip.findtext("ObjectDescriptionTextID"), price[0])
        for node, tech, limit, text in [
            (first, "Intelligence_Warfare_1", 1, [name[0], description[0]]),
            (house, "Regional_Espionage_1", 2, [extra[0], second[0]]),
        ]:
            self.assertEqual(node.attrib, {"Name": "TECH_NODE_" + tech, "Modify": ""})
            labels, component = node
            self.assertEqual((labels.tag, component.tag), ("EncyclopediaComponent", "TechTreeNodeComponent"))
            self.assertEqual([item.text for item in labels], text)
            self.assertEqual(
                ET.canonicalize(ET.tostring(component), strip_text=True),
                "<TechTreeNodeComponent><SetPlayerAttributes><entry>"
                f"<attribute>MaxStartNewEspionageMissionsPerTurn</attribute><modifier_value>{limit}</modifier_value>"
                "</entry></SetPlayerAttributes></TechTreeNodeComponent>",
            )

    def test_refuse_existing_intelligence_limit(self):
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp)
            xml = src / "xml/Objects"
            players = xml / "Misc/Players.xml"
            tree = xml / "Strategic/Strategic_Tech_Tree_Objects.xml"
            for path in (players, tree):
                path.parent.mkdir(parents=True)
            pair = "".join(
                f'<ObjectTypeClass Name="{role}Player"><AttributeDirectoryComponent><DynamicBaseValues>'
                "<Entry><Key>MaxStartNewEspionageMissionsPerTurn</Key><Value><OverrideValue>-1</OverrideValue>"
                "</Value></Entry></DynamicBaseValues></AttributeDirectoryComponent></ObjectTypeClass>"
                for role in ("AI", "Human")
            )
            tech = "".join(
                f'<ObjectTypeClass Name="TECH_NODE_{name}_1"><TechTreeNodeComponent>'
                "<UnlockPointCost>1</UnlockPointCost>"
                f"<AppliedPlayerStates><entry>TECH_WSTG_{state}_1</entry></AppliedPlayerStates>"
                "</TechTreeNodeComponent></ObjectTypeClass>"
                for name, state in (("Intelligence_Warfare", "IntWarfare"), ("Regional_Espionage", "RegionEsp"))
            )
            for path, content in ((players, pair), (tree, tech)):
                path.write_text(f"<ObjectTypeList>{content}</ObjectTypeList>")
            package.intel_stock(src)
            for path, before, after in (
                (players, "-1", "1"),
                (tree, "<Applied", "<SetPlayerAttributes/><Applied"),
                (tree, "RegionEsp_1", "RegionEsp_2"),
                (tree, "PointCost>1", "PointCost>2"),
            ):
                original = path.read_text()
                path.write_text(original.replace(before, after, 1))
                with self.assertRaises(ValueError):
                    package.intel_stock(src)
                path.write_text(original)

    def test_reserve_preserves_morale_and_last_tier(self):
        with tempfile.TemporaryDirectory(dir=package.ROOT) as tmp, patch.object(package, "WORK", Path(tmp).resolve()):
            out = package.WORK / "reserve"
            out.mkdir()
            package.campaign_archive("HEAD", out, lambda root: game_data.check_xml(root, None), kit="reserve")
            files = package.readback(out / package.TEST_ROOT)
            constants = "Data/XML/V2_Transport.xml"
            nodes = "Data/XML/V2_Reserve.xml"
            self.assertEqual(set(files), {META, package.CONFIG, package.ART, constants, nodes, CSV})
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(files)
            info = ET.fromstring(files[META]).find("ModInfo")
            self.assertEqual(
                (info.findtext("Name"), info.findtext("ModTypeText")), ("V2_TEST reserve", package.GENERAL)
            )
            self.assertEqual((out / "INSTALL.md").read_bytes(), Path(package.RESERVE_GUIDE).read_bytes())
            (config,) = ET.fromstring(files[package.CONFIG])
            self.assertEqual(
                [(group.tag, group.findtext("Entry")) for group in config],
                [
                    ("AdditionalGameObjectXMLFiles", Path(nodes).name),
                    ("AdditionalGameConstantsXMLFiles", Path(constants).name),
                ],
            )
            (tiers,) = ET.fromstring(files[constants])
            self.assertEqual([group.attrib for group in tiers], [{"overwrite": ""}] * 2)
            self.assertEqual(
                [(group.tag, [item.text for item in group.findall("entry")]) for group in tiers],
                [
                    ("StrategicPurchaseCarePackageCostResources", ["900", "750", "600"]),
                    ("StrategicPurchaseCarePackageBonusCorpsMovements", ["true"] * 3),
                ],
            )
            labels = []
            for tier, node in enumerate(ET.fromstring(files[nodes]), 1):
                self.assertEqual(node.attrib, {"Name": f"TECH_NODE_Care_Packages_{tier}", "Modify": ""})
                (component,) = node
                self.assertEqual(component.tag, "EncyclopediaComponent")
                labels.extend(item.text for item in component)
            self.assertEqual(labels, [row[0] for row in rows(files)[1:]])
            self.assertEqual(len(labels), 4)

    def test_reject_shifted_care_packages(self):
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp)
            path = src / "xml/GameConstants.xml"
            path.parent.mkdir()
            stock = (
                "<GameConstants><GameConstantsClass>"
                "<StrategicPurchaseCarePackageTiers>3</StrategicPurchaseCarePackageTiers>"
                "<StrategicPurchaseCarePackageCostResources><entry>600</entry><entry>600</entry><entry>600</entry>"
                "</StrategicPurchaseCarePackageCostResources>"
                "<StrategicPurchaseCarePackageMaxMoraleGains><entry>0</entry><entry>10</entry><entry>20</entry>"
                "</StrategicPurchaseCarePackageMaxMoraleGains>"
                "<StrategicPurchaseCarePackageBonusCorpsMovements><entry>false</entry><entry>false</entry>"
                "<entry>true</entry></StrategicPurchaseCarePackageBonusCorpsMovements>"
                "</GameConstantsClass></GameConstants>"
            )
            path.write_text(stock)
            package.reserve_stock(src)
            for old, new in (
                (">3<", ">2<"),
                ("600", "900"),
                (">0<", ">10<"),
                ("false", "true"),
                ("<entry>true</entry>", ""),
            ):
                path.write_text(stock.replace(old, new, 1))
                with self.assertRaises(ValueError):
                    package.reserve_stock(src)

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

    @staticmethod
    def _personalities():
        xml = ET.Element("AI_Personalities")
        for role, suffix in [("Balanced", ""), ("BalancedStrategic", "Strategic")]:
            node = ET.SubElement(xml, "AIPersonalityTypeClass", name=role)
            ET.SubElement(node, "LuaFilename").text = rf"lua\AI\TGW{suffix}AI.lua"
        return ET.tostring(xml)

    @contextmanager
    def _commanders(self, raw):
        with tempfile.TemporaryDirectory(dir=package.ROOT) as tmp, patch.object(package, "WORK", Path(tmp).resolve()):
            src = package.WORK / "game/ModTools/src"
            inputs = {key: raw if key.endswith(".xml") else key.encode() for key in package.ENTRY_SOURCES}
            for key, contents in inputs.items():
                (src / key).parent.mkdir(exist_ok=True, parents=True)
                (src / key).write_bytes(contents)
            out = package.WORK / "build"
            out.mkdir()
            yield out, {name: package.digest(data) for name, data in inputs.items()}

    def test_measure_rejects_ambiguous_observation(self):
        old = b"'CapturePoint'"
        for data in (b"", old + old):
            with self.assertRaises(ValueError):
                package._ai_edit(data, old, b"'ScoreTrackCapturePoint'")

    @staticmethod
    def _trial_entry():
        return (
            b"require('AI.TGWAI')\n" + b"local stub = require('trial')\n" * 16 + b"local HOST = {}\n"
            b"function V2_BestAI_ActivateFromAIData(is_reload)\n    local HOST = V2_TacEntry_Host()\n"
            b"    if is_reload then\n        if type(DefenseManager) == 'table' then end\n"
            b"    elseif HOST.active_strategy then end\n"
            b"    -- Optional AI advantage toggle\n    free_vision_on = true\n"
            b"    local params = {\n        dll_engine = V2Engine,\n    }\n"
            b"    pcall(HOST.active_strategy.install, ctx, params)\n    HOST.active_rpc_applied = raw_rpc\n"
            b"        if ok_f and res ~= nil then\n            return res\n        end\n    end\n"
            b"    if type(HOST.orig_purchase_trenches) == 'function' then end\n"
            b"    elseif HOST.orig_om_init == nil and Timer then\n"
            b"        local t = Timer:Create('V2BestAIDeferredActivate')\n"
        )

    @staticmethod
    def _trial_strategy(strategy):
        return b"free_vision = (p.free_vision == true),\n" + b"".join(
            (
                f"function M.{name}()\n    local gd = {{}}\n    if gd then\n"
                "        gd.V2PersonaId = h.chosen_id\n    end\n"
                f"    h.{strategy}.{name}(ctx, h.merged)\nend\n"
            ).encode()
            for name in ("on_init", "rehydrate", "uninstall")
        )

    def test_measure_pins_study_and_leaves_stock_strategic(self):
        raw = self._personalities()
        with self._commanders(raw) as (out, expected):
            study = out.parent / "study"
            study.mkdir()
            source = self._trial_entry()
            with self.assertRaisesRegex(ValueError, "unexpected engine reference"):
                package._witness(source + b"return V2Engine")
            table = ET.Element("GameConstants")
            fields = ET.SubElement(table, "GameConstantsClass")
            for mode in ("ProgressiveCampaign", "Historic", "Skirmish"):
                group = ET.SubElement(fields, mode + "DifficultyInfo")
                for tier in ("VeryEasy", "Easy", "Normal", "Hard", "VeryHard"):
                    item = ET.SubElement(group, "Entry")
                    ET.SubElement(item, "Key").text = tier
                    ET.SubElement(ET.SubElement(item, "Value"), "SupplyMultiplier").text = "1.15"
            prefix = package.LUA + "AI/V2_Strategies/"
            files = {
                package.AI_ENTRY: source,
                prefix + "attack_utils.lua": b"local U = {}\nif game.Is_Object_In_State(ref, 'InWire') then end",
                prefix + "tactical_utils.lua": (
                    b"local U = {}\nlocal state = 'CapturePoint'\n    local obj_set = game.Create_ObjectSet()\n"
                    b"    game.Collect_Objects_By_Type(obj_set, 'CAPTURE_POINT')\n"
                    b"    for _, ref in pairs(game.ObjectSet_As_Table(obj_set)) do\n        add_cp(ref)\n    end"
                ),
                prefix
                + "v2_counterplay_defense_v8.lua": b"pcall(check, ref, 'CapturePoint')\nif ctx.timer and s then end",
                prefix + "v2_adaptive_assault_v6.lua": b"if ctx.timer and s then end",
                prefix + "v2_persona_attack.lua": self._trial_strategy("AssaultV6"),
                prefix + "v2_persona_defense.lua": self._trial_strategy("DefenseV8"),
                prefix + "v2_fortify_variety.lua": b"        local base_type = asset.ObjectType",
                prefix + "v2_persona_fortify.lua": (
                    b"    gd.V2PersonaId = chosen_id\n"
                    b"    return h.Variety.run(pbm, ai_player, budget, trench_layout, gd, ctx, merged)"
                ),
                "Data/" + package.AI_FAIR: ET.tostring(table),
                "Data/" + package.AI_LABELS: b"TEXT_TEST\tSoldier cheats\n",
            }
            with patch.object(package, "AI_STUDY", study), self.assertRaises(FileNotFoundError):
                package._study_files()
            with (
                patch.object(package, "ENTRY_SOURCES", expected),
                patch.object(package, "_study_files", return_value=files),
            ):
                package.measure_archive("HEAD", out, lambda _: None)
            kit = self._assert_ai_tactical_kit(out, raw)
            self.assertEqual(kit["Data/" + package.AI_FAIR].count(b">1.0<"), 15)
            self.assertNotIn("cheats", rows(kit)[1][3])
            self.assertIn(b"U.perception.enemy_wire(ctx, ref, kind, U)", kit[prefix + "attack_utils.lua"])
            self.assertIn(b"U.perception.owned(data, add_cp)", kit[prefix + "tactical_utils.lua"])
            for member in ("tactical_utils.lua", "v2_counterplay_defense_v8.lua"):
                self.assertIn(b"'ScoreTrackCapturePoint'", kit[prefix + member])
            self.assertNotIn(b"V2Engine", kit[package.AI_ENTRY])
            self.assertNotIn(b"free_vision_on = true", kit[package.AI_ENTRY])
            self._check_delivery(kit, prefix)
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(kit)

    def _assert_ai_tactical_kit(self, out, raw):
        kit = package.readback(out / "V2_TEST")
        self.assertEqual(
            kit["Data/XML/AIDefaultPersonalities.xml"], raw.replace(b"TGWAI.lua", b"V2_BestAI_Tactical.lua")
        )
        self.assertEqual(ET.fromstring(kit[package.CONFIG])[0][0][0].text, Path(package.AI_FAIR).name)
        return kit

    def _check_delivery(self, kit, prefix):
        script = kit[package.AI_ENTRY]
        self.assertIn(b"pcall(require, 'AI.V2_TESTPersona')", script)
        self.assertIn(b"not HOST.deferred_timer_armed", script)
        self.assertIn(b"HOST.measure.stock_fortify(", script)
        self.assertIn(b"ctx.spawn_attempted = true", kit[prefix + "v2_fortify_variety.lua"])
        self.assertIn(b"not s.tick_timer", kit[prefix + "v2_counterplay_defense_v8.lua"])
        self.assertIn(b"not s.plan_timer", kit[prefix + "v2_adaptive_assault_v6.lua"])
        for role in ("attack", "defense"):
            wrapper = kit[prefix + f"v2_persona_{role}.lua"]
            self.assertLess(wrapper.index(b".on_init(ctx,"), wrapper.index(b"gd.V2PersonaId"))
            self.assertLess(
                wrapper.index(b".rehydrate(ctx,"),
                wrapper.index(b"gd.V2PersonaId", wrapper.index(b"function M.rehydrate")),
            )
        self.assertIn(b"fog_honest =", kit[prefix + "v2_persona_defense.lua"])
        self.assertIn(b"if result ~= nil then gd.V2PersonaId", kit[prefix + "v2_persona_fortify.lua"])
        markers = {name for name in kit if "/AI/V2_TEST_" in name}
        self.assertEqual(len(markers), 54)
        for name in markers:
            if name.endswith("_ack.lua"):
                self.assertEqual(kit[name], b"return true\n")
            else:
                ack = Path(name).stem + "_ack"
                self.assertIn(package.LUA + f"AI/{ack}.lua", markers)
                self.assertEqual(kit[name], f"return require('AI.{ack}') == true\n".encode())

    def _assert_stage_ai_kit(self, kit, raw, witness_or_attach, prefix, receipts):
        self.assertEqual(
            kit["Data/XML/AIDefaultPersonalities.xml"], raw.replace(b"TGWAI.lua", b"V2_BestAI_Tactical.lua")
        )
        self.assertNotIn("Data/" + package.AI_FAIR, kit)
        self.assertNotIn(package.CONFIG, kit)
        expected_attach = (
            witness_or_attach
            if isinstance(witness_or_attach, bytes)
            else f"V2_BestAI_AttachWitness(require('AI.{witness_or_attach}').create(require))".encode()
        )
        self.assertIn(expected_attach, kit[package.AI_ENTRY])
        self.assertIn(f"{package.LUA}V2/Mechanics/general_personas.lua", kit)
        self.assertIn(f"{package.LUA}V2/Mechanics/general_personasData.lua", kit)
        for name, data in kit.items():
            if name.endswith(".lua"):
                self.assertNotIn(b"V2Engine", data)
                self.assertNotIn(b"InWire", data)
        markers = {name for name in kit if f"/AI/{prefix}_" in name}
        self.assertEqual(len(markers), len(receipts) * 2)
        for name in receipts:
            self.assertEqual(
                kit[f"{package.LUA}AI/{prefix}_{name}.lua"],
                f"return require('AI.{prefix}_{name}_ack') == true\n".encode(),
            )
            self.assertEqual(kit[f"{package.LUA}AI/{prefix}_{name}_ack.lua"], b"return true\n")
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only(kit)

    def test_stage1_ai_archive_seals_repo_native_files(self):
        raw = self._personalities()
        with self._commanders(raw) as (out, expected):
            with patch.object(package, "ENTRY_SOURCES", expected):
                package.stage1_ai_archive("HEAD", out, lambda root: game_data.check_xml(root, None))
            kit = package.readback(out / "V2_TEST")
            self._assert_stage_ai_kit(kit, raw, "V2_TESTAiStage1", "V2_TEST", package.STAGE1_AI_RECEIPTS)

    def test_stage2_ai_archive_seals_repo_native_files(self):
        raw = self._personalities()
        with self._commanders(raw) as (out, expected):
            with patch.object(package, "ENTRY_SOURCES", expected):
                package.stage2_ai_archive("HEAD", out, lambda root: game_data.check_xml(root, None))
            kit = package.readback(out / "V2_TEST")
            self._assert_stage_ai_kit(kit, raw, "V2_TESTAiStage2", "V2_TEST2", package.STAGE2_AI_RECEIPTS)
            self.assertIn(f"{package.LUA}AI/V2_Strategies/V2_AI_Attack.lua", kit)
            self.assertIn(f"{package.LUA}V2/Mechanics/enemy_commander_attack.lua", kit)

    def test_stage5_ai_archive_seals_repo_native_files(self):
        raw = self._personalities()
        attach = (
            b"V2_BestAI_AttachTrenchSiting("
            b"require('V2.Mechanics.trench_sitingData'), "
            b"require('V2.Mechanics.trench_siting'), "
            b"require('AI.V2_Strategies.V2_AI_TrenchSiting'), "
            b"require('AI.V2_TESTAiStage5').create(require), "
            b"{ run_e1_probe = true })"
        )
        with self._commanders(raw) as (out, expected):
            with patch.object(package, "ENTRY_SOURCES", expected):
                pin = package.stage5_ai_archive("HEAD", out, lambda root: game_data.check_xml(root, None))
            with ZipFile(package.WORK / pin[0]) as archive:
                self.assertEqual(archive.read("INSTALL.md"), Path(package.STAGE5_AI_GUIDE).read_bytes())
            kit = package.readback(out / "V2_TEST")
            self._assert_stage_ai_kit(kit, raw, attach, "V2_TEST5", package.STAGE5_AI_RECEIPTS)
            self.assertNotIn(b"V2_BestAI_AttachWitness(require", kit[package.AI_ENTRY])
            self.assertIn(f"{package.LUA}V2/Mechanics/trench_siting.lua", kit)
            self.assertIn(f"{package.LUA}V2/Mechanics/trench_sitingData.lua", kit)
            self.assertIn(f"{package.LUA}AI/V2_Strategies/V2_AI_TrenchSiting.lua", kit)
            self.assertIn(f"{package.LUA}AI/V2_TESTAiStage5.lua", kit)

    def test_stage6_ai_archive_seals_repo_native_files(self):
        raw = self._personalities()
        with self._commanders(raw) as (out, expected):
            with patch.object(package, "ENTRY_SOURCES", expected):
                pin = package.stage6_ai_archive("HEAD", out, lambda root: game_data.check_xml(root, None))
            with ZipFile(package.WORK / pin[0]) as archive:
                self.assertEqual(archive.read("INSTALL.md"), Path(package.STAGE6_AI_GUIDE).read_bytes())
            kit = package.readback(out / "V2_TEST")
            self.assertNotIn(package.ENTRY_XML, kit)
            self.assertEqual(
                kit["Data/XML/AIDefaultPersonalities.xml"],
                raw.replace(b"TGWAI", b"V2_BestAI_Tactical").replace(b"TGWStrategicAI", b"V2_BestAI_Strategic"),
            )
            self.assertNotIn(b"V2_BestAI_AttachWitness(require", kit[package.AI_ENTRY])
            self.assertNotIn(b"V2_BestAI_AttachPersonas(require(", kit[package.AI_ENTRY])
            self.assertNotIn(b"V2_BestAI_Strat_AttachPersonas(require(", kit[package.AI_STRATEGIC_ENTRY])
            self.assertIn(
                b"V2_BestAI_Strat_AttachWitness(require('AI.V2_TESTAiStage6').create(require))",
                kit[package.AI_STRATEGIC_ENTRY],
            )
            self.assertIn(f"{package.LUA}AI/V2_Strategies/V2_AI_Strategic.lua", kit)
            self.assertIn(f"{package.LUA}V2/Mechanics/enemy_commander_strategic.lua", kit)
            self.assertIn(f"{package.LUA}V2/Mechanics/general_personas.lua", kit)
            self.assertIn(f"{package.LUA}V2/Mechanics/general_personasData.lua", kit)
            markers = {name for name in kit if "/AI/V2_TEST6_" in name}
            self.assertEqual(len(markers), len(package.STAGE6_AI_RECEIPTS) * 2)
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(kit)

    def test_entry_seals_only_two_personalities_and_passive_scripts(self):
        raw = self._personalities()
        with self._commanders(raw) as (out, expected):
            with self.assertRaises(ValueError):
                package.entry_archive("HEAD", out, self.fail)
            seen = []
            with patch.object(package, "ENTRY_SOURCES", expected):
                pin = package.entry_archive("HEAD", out, seen.append)
            self.assertEqual(seen, [out / "V2_TEST"])
            files = package.readback(seen[0])
            self.assertEqual(
                files.pop(package.ENTRY_XML),
                raw.replace(b"TGWAI", b"V2_TESTTactical").replace(b"TGWStrategicAI", b"V2_TESTStrategic"),
            )
            self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST entry")
            self.assertEqual(len(ET.fromstring(files[package.CONFIG]).find("ModConfig")), 0)
            for role in ("Strategic", "Tactical", "Entry"):
                script = f"V2_TEST{role}.lua"
                self.assertEqual(files.pop(package.LUA + "AI/" + script), (Path("tools/lua") / script).read_bytes())
            self.assertEqual(set(files), {META, package.ART, package.CONFIG})
            with self.assertRaises(ValueError):
                package.original(pin)
        for broken in (
            raw.replace(b"BalancedStrategic", b"Balanced"),
            raw.replace(b"TGWAI", b"TGWStrategicAI"),
            raw.replace(b"</AI_", b"<unknown/></AI_"),
        ):
            with self.assertRaises(ValueError):
                package._entry_bindings(broken)
            with self.assertRaises(ValueError):
                package._entry_bindings(broken, silent=True)

    def test_approach_redirects_only_balanced_to_the_shadow_reader(self):
        raw = self._personalities()
        with self._commanders(raw) as (out, expected):
            with self.assertRaises(ValueError):
                package.approach_archive("HEAD", out, self.fail)
            seen = []
            with patch.object(package, "ENTRY_SOURCES", expected):
                pin = package.approach_archive("HEAD", out, seen.append)
            self.assertEqual(seen, [out / package.TEST_ROOT])
            with ZipFile(package.WORK / pin[0]) as archive:
                self.assertEqual(archive.read("INSTALL.md"), Path("docs/tests/approach.md").read_bytes())
            files = package.readback(seen[0])
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(files)
            with self.assertRaises(ValueError):
                package.original(pin)
            bindings = files.pop("Data/XML/AIDefaultPersonalities.xml")
            self.assertEqual(bindings, raw.replace(b"TGWAI", b"V2_TESTApproach"))
            self.assertEqual(
                ET.canonicalize(files[package.CONFIG], strip_text=True),
                "<ModConfigs><ModConfig></ModConfig></ModConfigs>",
            )
            self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST approach")
            modules = "Log Util Store Config Core Hooks Mechanics/block Mechanics/blockData Reserve Picket"
            for module in modules.split():
                path = f"{package.LUA}V2/{module}.lua"
                self.assertEqual(files.pop(path), Path("mod", path).read_bytes())
            ai = package.LUA + "AI/V2_TEST"
            self.assertEqual(files.pop(ai + "Approach.lua"), Path("tools/lua/V2_TESTApproach.lua").read_bytes())
            stages = (
                "ready eligible excluded paid unmatched mismatch overlap interrupted "
                "delegate_failed load install_failed guard quiet divided covered breach race shadow "
                "opening_fault purchase_fault decision_fault receipt_fault"
            )
            for stage in stages.split():
                self.assertEqual(files.pop(f"{ai}_{stage}.lua"), b"-- V2_TEST: passive decision receipt.\n")
            self.assertEqual(set(files), {META, package.ART, package.CONFIG})

    def test_silent_only_changes_tactical_commander_on_wallet_field(self):
        raw = self._personalities()
        stem, *pin = package.KITS["belleau"]
        entry = package.LUA + f"MapScripts/{stem}.lua"
        files = sample([entry, "Data/Art/example.ted"])
        files[META] = Path("mod", META).read_bytes()
        with (
            self._commanders(raw) as (out, expected),
            patch.object(package, "original", side_effect=lambda *a, **kw: files.copy()) as load,
        ):
            with self.assertRaises(ValueError):
                package.silent_archive("HEAD", out, self.fail)
            load.reset_mock()
            seen = []
            with patch.object(package, "ENTRY_SOURCES", expected):
                sealed = package.silent_archive("HEAD", out, seen.append)
            load.assert_called_once_with(tuple(pin), stem=stem)
            self.assertEqual(seen, [out / package.TEST_ROOT])
            with ZipFile(package.WORK / sealed[0]) as archive:
                self.assertEqual(archive.read("INSTALL.md"), Path(package.SILENT_GUIDE).read_bytes())
            result = package.readback(seen[0])
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(result)
            self.assertEqual(result.pop("Data/XML/AIDefaultPersonalities.xml"), raw.replace(b"TGWAI", b"V2_TESTSilent"))
            blank = result.pop(package.LUA + "AI/V2_TESTSilent.lua")
            self.assertEqual(blank, b"-- V2_TEST: intentionally no tactical commander.\n")
            identity = ET.fromstring(result.pop(META)).find("ModInfo")
            self.assertEqual(identity.findtext("Name"), "V2_TEST silent")
            self.assertEqual(identity.findtext("ModTypeText"), package.GENERAL)
            result.pop(package.ART)
            files.pop(META)
            files.pop(package.ART)
            files[entry] += b"\nrequire('MapScripts.V2_TESTWallet')\n"
            files[package.LUA + "MapScripts/V2_TESTWallet.lua"] = Path(package.TEST_WALLET).read_bytes()
            self.assertEqual(result, files)

    def test_march_preserves_the_route_and_adds_only_the_empty_opponent(self):
        raw = self._personalities()
        field = sample([package.LUA + "MapScripts/V2_TESTRoute.lua", "Data/Art/hill.ted"])
        field[META] = Path("mod", META).read_bytes()
        xml = "Data/XML/AIDefaultPersonalities.xml"
        with (
            self._commanders(raw) as (out, expected),
            patch.object(package, "ENTRY_SOURCES", expected),
            patch("tools.maps.mapformat.route.assemble", return_value=(field.copy(), (1, 2))),
            patch("tools.maps.mapformat.route.replay") as replay,
        ):
            for collision in (xml, xml.upper(), package.LUA + "ai/v2_testsilent.lua"):
                with self.subTest(collision=collision), self.assertRaises(ValueError):
                    package._silent_opponent({collision: b"conflict"})
            package.route_archive("HEAD", out, "lua", march=True)
            root = out / package.TEST_ROOT
            replay.assert_called_once_with("lua", root, package.WORK / "game/ModTools/src", (1, 2))
            sealed = package.readback(root)
            self.assertEqual((out / "INSTALL.md").read_bytes(), Path(package.ROUTE_GUIDE).read_bytes())
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(sealed)
            self.assertEqual(ET.fromstring(sealed[META]).findtext("ModInfo/Name"), "V2_TEST march")
            self.assertEqual(sealed.pop(xml), raw.replace(b"TGWAI", b"V2_TESTSilent"))
            self.assertEqual(
                sealed.pop(package.LUA + "AI/V2_TESTSilent.lua"), b"-- V2_TEST: intentionally no tactical commander.\n"
            )
            for key in (META, package.ART):
                del sealed[key], field[key]
            self.assertEqual(sealed, field)

    def test_duty_seals_only_pinned_tactical_entry_and_empty_import(self):
        files = sample([package.LUA + "MapScripts/V2_WAIST_00.lua"])
        files[META] = Path("mod", META).read_bytes()
        files[package.CONFIG] = b"<ModConfigs><ModConfig><Field/></ModConfig></ModConfigs>"
        with (
            self._commanders(self._personalities()) as (out, expected),
            patch.object(package, "_wallet_files", side_effect=lambda rev: files.copy()),
        ):
            pins = {}
            for name in ("ATTACK", "DefaultData"):
                source = package.WORK / f"game/ModTools/src/lua/lua/AI/data/{name}.lua"
                source.parent.mkdir(exist_ok=True)
                source.write_bytes(name.encode())
                pins[name] = package.digest(name.encode())
            with self.assertRaises(ValueError):
                package.duty_archive("HEAD", out, self.fail)
            with patch.object(package, "DUTY_DATA", pins), patch.object(package, "ENTRY_SOURCES", expected):
                seen = []
                sealed = package.duty_archive("HEAD", out, seen.append)
            self.assertEqual(seen, [out / package.TEST_ROOT])
            with ZipFile(package.WORK / sealed[0]) as archive:
                self.assertEqual(archive.read("INSTALL.md"), Path(package.DUTY_GUIDE).read_bytes())
            result = package.readback(seen[0])
            main = package.LUA + "AI/TGWAI.lua"
            self.assertEqual(result[main], b"lua/lua/AI/TGWAI.lua\nrequire('AI.V2_TESTDuty')\n")
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only({main: result.pop(main)})
            self.assertRegex(result.pop(package.LUA + "AI/V2_TESTDuty.lua"), rb"\A--[^\r\n]*\n\Z")
            for name in pins:
                self.assertEqual(
                    result.pop(package.LUA + f"AI/data/{name}.lua"),
                    f"{name}\nrequire('AI.V2_TEST{name}')\n".encode(),
                )
                self.assertRegex(result.pop(package.LUA + f"AI/V2_TEST{name}.lua"), rb"\A--[^\r\n]*\n\Z")
            for directory, marker in (("Art/XML", b"V2_TESTArt"), ("XML", b"V2_TESTFlat")):
                xml = result.pop(f"Data/{directory}/AIDefaultPersonalities.xml")
                self.assertEqual(xml, self._personalities().replace(b"TGWAI", marker))
                self.assertEqual(result.pop(package.LUA + "AI/" + marker.decode() + ".lua"), b"require('AI.TGWAI')\n")
            config = ET.fromstring(result.pop(package.CONFIG)).find("ModConfig")
            self.assertIsNotNone(config.find("Field"))
            self.assertEqual(
                [node.text for node in config.findall("AdditionalAIScripts/Entry")],
                ["V2_TESTAddA.lua", r"lua\AI\V2_TESTAddB.lua", "AI.V2_TESTAddC"],
            )
            for path in ("V2_TESTAddA", "AI/V2_TESTAddB", "AI/V2_TESTAddC"):
                self.assertRegex(result.pop(package.LUA + path + ".lua"), rb"\A--[^\r\n]*\n\Z")
            files.pop(package.CONFIG)
            self.assertEqual(ET.fromstring(result[META]).findtext("ModInfo/Name"), "V2_TEST duty")
            for name in (META, package.ART):
                files.pop(name)
                result.pop(name)
            self.assertEqual(result, files)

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

    def test_drill_cannot_spend_or_build(self):
        with daily_workspace():
            out = package.WORK / "drill"
            out.mkdir()
            package.drill_archive("HEAD", out, lambda root: game_data.check_xml(root, None))
            files = package.readback(out / package.TEST_ROOT)
        self.assertEqual(len(files), 21)
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST drill")
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only(files)
        xml = ET.fromstring(files["Data/XML/V2_Parapet.xml"])
        self.assertEqual(len(xml), 1)
        self.assertEqual(xml[0].get("Name"), "V2_TURN_AT_X")
        event = xml[0].find("StrategicEventComponent")
        self.assertEqual(event.findtext("CompletionType"), "PlayerChoice")
        self.assertFalse(any("Reward" in node.tag or node.tag == "Amount" for node in xml.iter()))
        for i, verb in enumerate(("TURN", "KEEP"), 1):
            scripts = event.find("TacticalModeScriptSettings")
            self.assertEqual(scripts.findtext(f"OnHardChoicePaneChoice0{i}"), f"V2_X_{verb}")
            self.assertEqual(scripts.findtext(f"OnHardChoiceCompletionPaneChoice0{i}Continue"), f"V2_X_{verb}_CONFIRM")
        labels = {row[0]: row[3] for row in rows(files)[1:]}
        self.assertEqual(labels["TEXT_V2_X_TITLE"], "Engineers' drill at X")
        info = xml[0].find("EncyclopediaComponent/Faction01StrategicEventInfo")
        # The game shows generic CHOOSE buttons, so each heading must quote its own price.
        for i, price in enumerate(("Turn north: 1 Supply", "Leave it: free"), 1):
            for field in ("Title", "Button"):
                self.assertEqual(labels[info.findtext(f"Choice0{i}{field}TextID")], price)
            self.assertIn("Nothing will be spent", labels[info.findtext(f"Choice0{i}ResultTextID")])
        folder = package.LUA + "MapScripts/"
        self.assertIn(b"V2_TESTDrill", files[folder + "V2_FrontA.lua"])
        self.assertNotIn(b"V2_TESTDrill", files[folder + "V2_FrontB.lua"])
        self.assertNotIn(package.FRONT_AGE, files)
        for name, data in files.items():
            if name.endswith(".lua"):
                for action in (
                    b"V2Engine",
                    b"Modify_Player_Currency",
                    b"Request_Create_Structure",
                    b"Set_Player_Currency",
                ):
                    self.assertNotIn(action, data)

    def test_sites_only_overlays_the_first_deployment(self):
        files = package.sites_files("HEAD")
        folder = package.LUA + "MapScripts/"
        entries = [folder + f"V2_Front{leaf}.lua" for leaf in "AB"]
        self.assertEqual(
            set(files),
            {
                META,
                package.ART,
                package.CONFIG,
                package.FRONT_LEAVES,
                *entries,
                folder + "V2_Front.lua",
                *(folder + f"V2_TEST{part}.lua" for part in ("State", "Work", "Bounds", "Survey", "Sites")),
            },
        )
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST sites")
        self.assertNotIn(b"GameConstants", files[package.CONFIG])
        for entry in entries:
            body = Path("mod", entry).read_bytes() + b"\nrequire('MapScripts.V2_TESTState')\n"
            if entry == entries[0]:
                body = body.replace(
                    b"\nrequire('MapScripts.V2_TESTState')", b"\nlocal state = require('MapScripts.V2_TESTState')"
                )
                body += (
                    b"require('MapScripts.V2_TESTSurvey')(require('MapScripts.V2_TESTBounds'),"
                    b"nil,nil,require('MapScripts.V2_TESTSites'),state)\n"
                )
            self.assertEqual(files[entry], body)
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only(files)

    def test_joints_replace_the_site_pages_only_on_the_first_deployment(self):
        sites = package.sites_files("HEAD")
        probe = package.sites_files("HEAD", joints=True)
        folder = package.LUA + "MapScripts/"
        a = folder + "V2_FrontA.lua"
        self.assertEqual(ET.fromstring(probe[META]).findtext("ModInfo/Name"), "V2_TEST joints")
        self.assertEqual(sites.keys() - probe.keys(), {folder + f"V2_TEST{p}.lua" for p in ("Bounds", "Sites")})
        self.assertEqual(
            probe.keys() - sites.keys(),
            {folder + "V2_Joints.lua", folder + "V2_TESTJoints.lua", package.LUA + "V2/Mechanics/carryData.lua"},
        )
        self.assertEqual({n for n in sites.keys() & probe.keys() if probe[n] != sites[n]}, {META, package.ART, a})
        self.assertEqual(
            probe[a],
            sites[a].split(b"require('MapScripts.V2_TESTSurvey')")[0]
            + (
                b"require('MapScripts.V2_TESTSurvey')(nil,nil,nil,require('MapScripts.V2_TESTJoints')("
                b"require('MapScripts.V2_Joints'),require('V2.Mechanics.carryData')),state,10)\n"
            ),
        )
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only(probe)

    def test_redirect_only_on_1916_after_native_engage(self):
        files = package.switch_files("HEAD")
        folder = package.LUA + "MapScripts/"
        self.assertEqual(
            set(files),
            {
                META,
                package.ART,
                package.CONFIG,
                package.FRONT_LEAVES,
                *(folder + "V2_" + part + ".lua" for part in ("Front", "FrontA", "FrontB", "TESTState", "TESTSwitch")),
            },
        )
        expected = (
            "<ModConfigs><ModConfig><AdditionalInstancesXMLFiles><Entry>V2_FrontLeaves.xml</Entry>"
            "</AdditionalInstancesXMLFiles></ModConfig></ModConfigs>"
        )
        self.assertEqual(ET.canonicalize(files[package.CONFIG], strip_text=True), expected)
        self.assertEqual(files[package.FRONT_LEAVES], Path("mod", package.FRONT_LEAVES).read_bytes())
        for side in "AB":
            entry = folder + f"V2_Front{side}.lua"
            body = Path("mod", entry).read_bytes() + b"\nrequire('MapScripts.V2_TESTState')\n"
            self.assertEqual(
                files[entry], body + (b"require('MapScripts.V2_TESTSwitch')('explicit')\n" if side == "A" else b"")
            )
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST switch")
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only({"hidden.lua": b"return PGServer.Switch_Instance"})

    def test_omitted_remaps_are_a_separate_seal(self):
        explicit = package.switch_files("HEAD")
        omitted = package.switch_files("HEAD", omit=True)
        folder = package.LUA + "MapScripts/"
        helper = folder + "V2_TESTDefault.lua"
        entry = folder + "V2_FrontA.lua"
        self.assertEqual(omitted.keys() - explicit.keys(), {helper})
        self.assertEqual(omitted[helper], Path("tools/lua/V2_TESTDefault.lua").read_bytes())
        self.assertEqual({k for k in explicit if explicit[k] != omitted[k]}, {META, package.ART, entry})
        expected = explicit[entry].replace(b"('explicit')", b"(require('MapScripts.V2_TESTDefault'))")
        self.assertEqual(omitted[entry], expected)
        self.assertEqual(ET.fromstring(omitted[META]).findtext("ModInfo/Name"), "V2_TEST omit")
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.manifest(omitted, "HEAD", "docs/TRIAL.md")

    def test_empty_return_keeps_clock_pair_and_isolates_the_one_request(self):
        clock = package.finish_files("HEAD", winner="clock", scale=40)
        with daily_workspace(), patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"):
            out = package.WORK / "TEST"
            out.mkdir()
            seen = []
            package.revisit_archive("HEAD", out, seen.append)
            files = package.readback(out / "V2_TEST")
            self.assertEqual(seen, [out / "V2_TEST"])
        folder = package.LUA + "MapScripts/"
        for tag in "AB":
            entry = folder + f"V2_Front{tag}.lua"
            self.assertEqual(
                files[entry],
                clock[entry]
                + f"require('MapScripts.V2_TESTEmpty')(require('MapScripts.V2_TESTWork'),'{tag}')\n".encode(),
            )
        self.assertEqual(files[package.FRONT_AGE], clock[package.FRONT_AGE])
        self.assertEqual(
            files.keys() - clock.keys(),
            {"Data/XML/V2_TESTRevisit.xml", *(folder + f"V2_TEST{name}.lua" for name in ("Revisit", "Empty", "Work"))},
        )
        self.assertEqual(
            [key for key, body in files.items() if b"Set_Native_Recreate(false)" in body],
            [folder + "V2_TESTRevisit.lua"],
        )
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only(files)

    def test_carry_keeps_stock_offer_and_adds_one_campaign_receiver(self):
        offer = package.finish_files("HEAD", winner="offer", scale=11)
        with daily_workspace(), patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"):
            out = package.WORK / "TEST"
            out.mkdir()
            seen = []
            package.carry_archive("HEAD", out, seen.append)
            self.assertEqual(seen, [out / "V2_TEST"])
            files = package.readback(seen[0])
        folder = package.LUA + "MapScripts/"
        entry = folder + "V2_FrontA.lua"
        self.assertEqual({k for k in offer if offer[k] != files[k]}, {META, package.ART, package.CONFIG, entry})
        self.assertIn(b"'offer',11,require('MapScripts.V2_TESTCarry')", files[entry])
        group = ET.fromstring(files[package.CONFIG]).find("ModConfig/AdditionalInstancesXMLFiles")
        self.assertEqual([e.text for e in group], ["V2_FrontLeaves.xml", "V2_TESTReturn.xml"])
        (leaf,) = ET.fromstring(files["Data/XML/V2_TESTReturn.xml"])
        self.assertEqual(leaf.attrib, {"Name": "CAMPAIGN_STRATEGIC_ALLIES_01", "Modify": ""})
        self.assertEqual(leaf.findtext("LuaMapScriptName"), r"lua\MapScripts\V2_TESTReturn.lua")
        self.assertIn(folder + "V2_TESTReturn.lua", files)
        self.assertIn(package.LUA + "V2/Mechanics/carry.lua", files)
        for part in ("Advance", "Return"):
            self.assertIn(package.LUA + f"V2/Mechanics/V2_Carry_{part}.lua", files)
        self.assertNotIn(folder + "V2_TESTClaims.lua", files)
        self.assertNotIn(folder + "V2_TESTSalvage.lua", files)
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST carry")
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only(files)

    def test_roster_captures_both_point_lists_without_recreation(self):
        with daily_workspace(), patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"):
            out = package.WORK / "TEST"
            out.mkdir()
            seen = []
            package.roster_archive("HEAD", out, seen.append)
            files = package.readback(seen[0])
        folder = package.LUA + "MapScripts/"
        entry = files[folder + "V2_FrontA.lua"]
        self.assertIn(b"'offer',11,require('MapScripts.V2_TESTCarry')", entry)
        self.assertIn(b"nil,nil,require('MapScripts.V2_TESTLinks')", entry)
        self.assertIn(b"require('MapScripts.V2_TESTClaims')", files[folder + "V2_TESTCarry.lua"])
        self.assertIn(b"Get_Terrain_Region_Bits_At_Location", files[folder + "V2_TESTClaims.lua"])
        self.assertNotIn(b"V2_TESTClaims", files[folder + "V2_FrontB.lua"])
        self.assertNotIn(folder + "V2_TESTPlace.lua", files)
        self.assertNotIn(folder + "V2_TESTWound.lua", files)
        data = files[package.LUA + "V2/Mechanics/carryData.lua"]
        self.assertIn(b"roster = true,", data)
        self.assertIn(b"limit = 192,", data)
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST c2")
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only(files)

    def test_recreate_keeps_hold_field_and_has_no_placement(self):
        with daily_workspace(), patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"):
            out = package.WORK / "TEST"
            out.mkdir()
            seen = []
            package.recreate_archive("HEAD", out, seen.append)
            files = package.readback(seen[0])
        clock = package.finish_files("HEAD", winner="clock", scale=11)
        folder = package.LUA + "MapScripts/"
        a = folder + "V2_FrontA.lua"
        self.assertEqual({k for k in clock if clock[k] != files[k]}, {META, package.ART, package.CONFIG, a})
        self.assertIn(b"'hold',11,require('MapScripts.V2_TESTCarry')", files[a])
        self.assertIn(b"state=state,deploy=require('MapScripts.V2_TESTDeploy')", files[a])
        data = files[package.LUA + "V2/Mechanics/carryData.lua"]
        for setting in (b"held = true", b"restart = true", b"controlHP = 401.5", b"connected = false"):
            self.assertIn(setting, data)
        self.assertIn(folder + "V2_TESTReturn.lua", files)
        for action in (b"Set_Native_Recreate", b"Request_Create_Structure", b"V2_TESTAdvance"):
            self.assertFalse(any(action in blob for key, blob in files.items() if key.endswith(".lua")))
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only(files)

    def test_advance_has_no_second_date_binding_or_player_path(self):
        with patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"):
            files = package.advance_files("HEAD")
        (opening,) = ET.fromstring(files[package.FRONT_LEAVES])
        self.assertEqual(opening.get("Name"), package.FRONT_FAMILY + "_1916")
        self.assertEqual(opening.findtext("LuaMapScriptName"), r"lua\MapScripts\V2_FrontA.lua")
        group = ET.fromstring(files[package.CONFIG]).find("ModConfig/AdditionalInstancesXMLFiles")
        self.assertEqual([item.text for item in group], ["V2_FrontLeaves.xml", "V2_TESTAdvance.xml", "V2_Advance.xml"])
        (second,) = ET.fromstring(files["Data/XML/V2_Advance.xml"])
        self.assertEqual(second.findtext("LuaMapScriptName"), r"lua\MapScripts\V2_FrontB.lua")
        scripts = package.LUA + "MapScripts/"
        self.assertIn(b"V2_TESTSweep", files[scripts + "V2_FrontA.lua"])
        self.assertTrue(
            files[scripts + "V2_FrontB.lua"].endswith(
                b"require('MapScripts.V2_TESTPlace')(require('MapScripts.V2_TESTWork'))\n"
            )
        )
        self.assertEqual(
            [name for name, text in files.items() if b"Request_Create_Structure" in text],
            [scripts + "V2_TESTPlace.lua"],
        )
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only({"test.lua": b"return PGServer.Request_Create_Structure"})

    def test_landing_uses_c3_family_but_distinct_guide(self):
        with (
            daily_workspace() as (rev, _),
            patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"),
            patch("tools.maps.mapformat.advance.baked", return_value={}),
        ):
            out = package.WORK / "TEST"
            out.mkdir()
            received = []
            name, _ = package.advance_archive(rev, out, received.append, mode="landing")
            self.assertEqual(name.name, f"V2-TEST-c3-{rev[:12]}.zip")
            self.assertEqual((out / "INSTALL.md").read_bytes(), package.git("show", rev + ":docs/tests/landing.md"))
            self.assertEqual(package.readback(received[0]), package.landing_files(rev))

    def assert_setup_win(self, third, replay, entry, request, added):
        with ZipFile(package.WORK / added) as archive:
            self.assertEqual(archive.read("INSTALL.md"), Path("docs/tests/setup-win.md").read_bytes())
        scripts = package.LUA + "MapScripts/"
        self.assertEqual(
            third.keys() - replay.keys(), {entry, "Data/XML/V2_Ornes.xml", request, scripts + "V2_TESTVictory.lua"}
        )
        self.assertEqual(replay.keys() - third.keys(), {scripts + "V2_TESTOffer.lua"})
        self.assertIn(b"require('MapScripts.V2_TESTVictory')", third[scripts + "V2_FrontA.lua"])
        self.assertIn(b"require('MapScripts.V2_TESTLinks'),'setup')", third[scripts + "V2_FrontA.lua"])

    def test_march_only_shortens_the_stock_opening(self):
        with (
            daily_workspace() as (rev, version),
            patch("tools.maps.mapformat.advance.baked", return_value={}) as baked,
            patch.object(package, "front_stock"),
            patch.object(package, "_campaign_entry") as campaign,
            patch.object(march.os, "umask"),
            patch.object(game_data, "check_xml"),
            patch.object(game_data, "check_lua"),
            patch.object(march, "replay") as replay,
        ):
            name, digest = march.build()
            self.assertEqual(name.name, f"V2-TEST-campaign-march-{rev[:12]}.zip")
            version.assert_called_once_with("docs/tests/march.md")
            campaign.assert_called_once_with("CAMPAIGN_STRATEGIC_ALLIES_01")
            self.assertEqual([c.args[0].name for c in baked.call_args_list], ["network"])
            archive = package.WORK / name
            self.assertEqual(package.digest(archive.read_bytes()), digest)
            root = archive.parent / "V2_TEST"
            replay.assert_called_once_with(root, package.WORK / "game/ModTools/src")
            with ZipFile(archive) as z:
                self.assertEqual(z.read("INSTALL.md"), Path(march.GUIDE).read_bytes())
                self.assertEqual(z.read("REVISION.txt"), (rev + "\n").encode())
                self.assertEqual({p.partition("/")[0] for p in z.namelist() if "/" in p}, {"V2_TEST"})
            files = package.readback(root)
            self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST campaign-march")
            strategy, opening, late = ET.fromstring(files[march.CAMPAIGN])
            self.assertEqual(late.get("Name"), "FAR_20X25_MAP_02_000_ALLIED_1918")
            self.assertEqual(late.findtext("LuaMapScriptName"), r"lua\MapScripts\V2_MarchOrders.lua")
            self.assertEqual((strategy.get("Name"), opening.get("Name")), (march.ALLIES, march.HOME))
            self.assertEqual(strategy.findtext("LuaMapScriptName"), r"lua\MapScripts\V2_MarchLaunch.lua")
            self.assertEqual(opening.findtext("LuaMapScriptName"), r"lua\MapScripts\V2_TESTMarch.lua")
            self.assertIn(b"V2_MarchOrders.lua", files[pilot.FIELDS])
            self.assertNotIn(b"V2_TEST", files[pilot.FIELDS])
            self.assertEqual({Path(n).name for n in files if n.endswith(".lua") and "V2_TEST" in n}, set(march.SETUP))
            self.assertIn(b"V2_REVERSE_PARAPET", files["Data/XML/V2_Reverse.xml"])
            self.assertNotIn("Data/XML/V2_HeldGround.xml", files)
            self.assertIn("Turn it: 1 Supply", files[CSV].decode("utf-16"))
            self.assertNotIn("Held Ground Forward Position", files[CSV].decode("utf-16"))
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(files)
            game_data.check_xml.assert_called_once()
            game_data.check_lua.assert_called_once()

    def test_march_june_import_only_no_opening_helper(self):
        with daily_workspace() as (rev, _), patch("tools.maps.mapformat.advance.baked", return_value={}):
            root = package.WORK / "sealed"
            files = march.payload(rev, june=True)
            package.stage(root, files)
            game_data.check_xml(root, None)
            scripts = [elem.findtext("LuaMapScriptName") for elem in ET.fromstring(files[march.CAMPAIGN])]
            self.assertEqual(
                scripts, [rf"lua\MapScripts\V2_{s}.lua" for s in ("TEST_June", "MarchOrders", "MarchOrders")]
            )
            helpers = {n for n in files if n.endswith(".lua") and "V2_TEST" in n}
            self.assertEqual(helpers, {march.SCRIPTS + n for n in march.JUNE} | {march.READER})
            self.assertEqual(march._player_code(files, rev)[march.SETTLEMENT], files[march.READER])
            for key in march.SETTLEMENT, march.READER:
                with self.assertRaises(ValueError):
                    march._player_code(files | {key: files[key] + b" --changed"}, rev)
                with self.assertRaises(ValueError):
                    march._player_code({k: v for k, v in files.items() if k != key}, rev)
            march.replay(root)

    def test_march_replay_and_exact_player_ports(self):
        with daily_workspace() as (rev, _), patch("tools.maps.mapformat.advance.baked", return_value={}):
            root = package.WORK / "sealed"
            files = march.payload(rev)
            package.stage(root, files)
            game_data.check_xml(root, None)
            march.replay(root)
            players = {k: v for k, v in files.items() if k.endswith(".lua") and "V2_TEST" not in k}
            march.check_player(players)
            for name, ports in march.PORTS.items():
                path = march.SCRIPTS + name + ".lua"
                for line in ports:
                    for bad in (players[path].replace(line, b""), players[path] + line + b"\n"):
                        with self.subTest(port=line), self.assertRaises(ValueError):
                            march.check_player(players | {path: bad})
            for bad in (
                b"V2_TESTMarch",
                b"Remove_Structure",
                b"Force_Team_Win",
                b"HardChoice_AI_Surrender",
                b"GiveTacticalSupply",
            ):
                with self.subTest(command=bad), self.assertRaisesRegex(ValueError, "TEST content"):
                    march.check_player(players | {"injected.lua": bad})

    def test_pilot_seals_the_replayed_tree_and_guide(self):
        with (
            daily_workspace() as (rev, version),
            patch("tools.maps.mapformat.advance.baked", return_value={}),
            patch.object(package, "front_stock"),
            patch.object(package, "_campaign_entry"),
            patch.object(pilot.os, "umask"),
            patch.object(game_data, "check_xml"),
            patch.object(game_data, "check_lua"),
            patch.object(pilot, "replay") as replay,
        ):
            name, digest = pilot.build()
            version.assert_called_once_with("docs/tests/first-return.md")
            archive = package.WORK / name
            self.assertEqual(archive.name, f"V2-return-{rev[:12]}.zip")
            self.assertEqual(package.digest(archive.read_bytes()), digest)
            root = archive.parent / "V2_Return"
            replay.assert_called_once_with(root, package.WORK / "game/ModTools/src")
            with ZipFile(archive) as z:
                members = {k: z.read(k) for k in z.namelist()}
                self.assertEqual(len(members), len(z.namelist()))
            sums = members.pop("SHA256SUMS")
            self.assertEqual(
                sums, "".join(f"{package.digest(data)}  {key}\n" for key, data in sorted(members.items())).encode()
            )
            self.assertEqual(members.pop("REVISION.txt"), (rev + "\n").encode())
            self.assertEqual(members.pop("INSTALL.md"), Path(pilot.GUIDE).read_bytes())
            self.assertEqual(members, {"V2_Return/" + key: value for key, value in package.readback(root).items()})

    def test_pilot_replays_both_extracted_entries_without_any_test_binding(self):
        with (
            daily_workspace() as (rev, _),
            patch("tools.maps.mapformat.advance.baked", return_value={}) as bake,
        ):
            files = pilot.payload(rev)
            self.assertEqual([c.args[0].name for c in bake.call_args_list], ["flank", "network"])
            root = package.WORK / "private"
            package.stage(root, files)
            game_data.check_xml(root, None)
            game_data.check_lua(root, None, None)
            self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2 | Return to Ornes")
            self.assertNotIn(package.FRONT_AGE, files)
            self.assertEqual({Path(n).stem for n in files if "/MapScripts/" in n}, set(pilot.ENTRIES))
            self.assertNotIn(b"V2_Front", files[pilot.FIELDS])
            for leaf in ("V2_Advance", "V2_Ornes"):
                self.assertIn(b"V2_FirstField.lua", files["Data/XML/" + leaf + ".xml"])
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(files)
            for command in (b"V2_TESTFoo", b"Force_Team_Win", b"Set_Native_Recreate"):
                with self.assertRaisesRegex(ValueError, "TEST content"):
                    package.reject_shortcuts({"pilot.lua": command})
            pilot.replay(root)

    def test_verdun_uses_german_campaign_and_only_two_southern_fields(self):
        with (
            daily_workspace() as (rev, _),
            patch.object(package, "_campaign_entry", side_effect=lambda name: name),
            patch("tools.maps.mapformat.advance.baked", return_value={}) as bake,
        ):
            out = package.WORK / "TEST"
            out.mkdir()
            received = []
            name, _ = package.verdun_archive(rev, out, received.append)
            self.assertEqual(name.name, f"V2-TEST-verdun-{rev[:12]}.zip")
            self.assertEqual([call.args[0].name for call in bake.call_args_list], ["flank", "network"])
            for call in bake.call_args_list:
                self.assertEqual(set(call.kwargs["south"]), {"A", "B"})
            files = package.readback(received[0])
        folder = package.LUA + "MapScripts/"
        self.assertNotIn(folder + "V2_FrontA.lua", files)
        self.assertNotIn(package.FRONT_LEAVES, files)
        self.assertNotIn(Path(package.FRONT_LEAVES).name.encode(), files[package.CONFIG])
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST verdun")
        instance = ET.fromstring(files["Data/XML/V2_TESTAdvance.xml"]).find("Instance")
        self.assertEqual(instance.get("Name"), "CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01")
        data = files[package.LUA + "V2/Mechanics/carryData.lua"]
        self.assertEqual(data.count(b"region = 19,"), 2)
        self.assertIn(b"verdun = true,", data)
        self.assertIn(b"controlHP = 317.5,", data)
        self.assertIn(b"require('MapScripts.V2_TESTLine'),true)", files[folder + "V2_FrontC.lua"])
        self.assertIn(b"Set_Native_Recreate(false, 19, 3, 'GERMAN')", files[folder + "V2_TESTCrossing.lua"])
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only(files)

    def test_occupation_seals_the_reverse_order_on_the_receiving_field_only(self):
        with (
            daily_workspace() as (rev, _),
            patch.object(package, "_campaign_entry", side_effect=lambda name: name),
            patch("tools.maps.mapformat.advance.baked", return_value={}),
        ):
            out = package.WORK / "OCCUPATION"
            out.mkdir()
            received = []
            archive, _ = package.occupation_archive(rev, out, received.append)
            self.assertEqual(archive.name, f"V2-TEST-occupation-{rev[:12]}.zip")
            files = package.readback(received[0])
            control = package.verdun_files(rev)
            held = package.WORK / "JULY"
            held.mkdir()
            saved, _ = package.holdline_archive(rev, held, received.append)
            self.assertEqual(saved.name, f"V2-TEST-holdline-{rev[:12]}.zip")
            hold = package.readback(received[1])
        folder = package.LUA + "MapScripts/"
        core = package.LUA + "V2/"
        data = core + "Mechanics/"
        card = "Data/XML/V2_Reverse.xml"
        extras = {folder + f"V2_TEST{key}.lua" for key in ("Occupation", "Companies", "Pivot", "Rampart")}
        extras.update({folder + "V2_Craters.lua", core + "Turn.lua", card, CSV})
        extras.update(data + key + ".lua" for key in ("parapet", "parapetData", "craters", "cratersData"))
        self.assertEqual(files.keys(), control.keys() | extras)
        original = "mod/" + data + "reverseData.lua"
        self.assertEqual(files[data + "parapetData.lua"], package.snapshot(rev, [original])[original])
        key = data + "carryData.lua"
        self.assertIn(b"verdun = true, occupation = true,", files[key])
        self.assertEqual(files.keys(), hold.keys())
        self.assertEqual({k for k in files if files[k] != hold[k]}, {key, META, package.ART})
        self.assertEqual(hold[key], files[key].replace(b"occupation = true,", b"occupation = true, remember = true,"))
        self.assertEqual(ET.fromstring(hold[META]).findtext("ModInfo/Name"), "V2_TEST holdline")
        self.assertEqual(files[folder + "V2_FrontC.lua"], control[folder + "V2_FrontC.lua"])
        entry = files[folder + "V2_FrontB.lua"]
        self.assertLess(entry.index(b"V2_TESTOccupation"), entry.index(b"V2_TESTLanding"))
        self.assertTrue(entry.endswith(b"V2_TESTLine'),order)\norder.bind()\n"))
        self.assertEqual(ET.fromstring(files[card])[0].get("Name"), "V2_REVERSE_PARAPET")
        self.assertIn(b"V2_Reverse.xml", files[package.CONFIG])
        labels = {row[0]: row[3] for row in rows(files)[1:]}
        self.assertEqual(labels["TEXT_V2_REVERSE_ENEMY"], "Face the enemy: 1 Supply")
        self.assertEqual(labels["TEXT_V2_REVERSE_OURS"], "Keep facing our lines: free")
        self.assertIn("Wait for the engineers", labels["TEXT_V2_REVERSE_CONFIRM"])
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only(files)

    def test_network_is_bound_to_the_baked_field_and_never_grants_supply(self):
        with (
            daily_workspace() as (rev, _),
            patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"),
            patch("tools.maps.mapformat.advance.baked", return_value={}) as bake,
        ):
            out = package.WORK / "TEST"
            out.mkdir()
            received = []
            name, _ = package.advance_archive(rev, out, received.append, mode="network")
            bake.assert_called_once_with(
                package.WORK / "network",
                package.git("show", rev + ":maps/bezonvaux/network.json"),
                package.git("show", rev + ":maps/bezonvaux/salient.json"),
                package.WORK / "game/ModTools/src",
            )
            self.assertEqual(name.name, f"V2-TEST-c3-{rev[:12]}.zip")
            files = package.readback(received[0])
            control = package.landing_files(rev)
            folder = package.WORK / "REVISIT"
            folder.mkdir()
            archive, _ = package.advance_archive(rev, folder, received.append, mode="recovery")
            self.assertEqual(archive.name, f"V2-TEST-recovery-{rev[:12]}.zip")
            replay = package.landing_files(rev, network=True, recovery=True)
            self.assertEqual(package.readback(received[-1]), replay)
            self.assertEqual(
                replay.keys() - files.keys(),
                {package.LUA + f"MapScripts/V2_TEST{part}.lua" for part in ("Recovery", "Watch")},
            )
            self.assertIn(b"recovery = true,", replay[package.LUA + "V2/Mechanics/carryData.lua"])
            self.assertEqual(ET.fromstring(replay[META]).findtext("ModInfo/Name"), "V2_TEST recovery")
            july = package.WORK / "ORNES"
            july.mkdir()
            added, _ = package.advance_archive(rev, july, received.append, mode="ornes")
            self.assertEqual(added.name, f"V2-TEST-ornes-{rev[:12]}.zip")
            bake.assert_called_with(
                package.WORK / "flank",
                package.git("show", rev + ":maps/ornes/battle.json"),
                package.git("show", rev + ":maps/ornes/advance.json"),
                package.WORK / "game/ModTools/src",
            )
            third = package.readback(received[-1])
            self.assertEqual(third[META], replay[META])
            entry = package.LUA + "MapScripts/V2_FrontC.lua"
            request = package.LUA + "MapScripts/V2_TESTCrossing.lua"
            self.assert_setup_win(third, replay, entry, request, added)
            self.assertIn(b"Set_Native_Recreate(false, 32, 3)", third[request])
            instance = ET.fromstring(third["Data/XML/V2_Ornes.xml"]).find("Instance")
            self.assertEqual(instance.get("Name"), "V2_THIONVILLE_EXT_SLICE3_ALLIED_1916")
            self.assertEqual(instance.findtext("LuaMapScriptName"), r"lua\MapScripts\V2_FrontC.lua")
            self.assertIn(b"('ORNES')", third[entry])
            self.assertIn(b"V2_TESTLine", third[entry])
            self.assertIn(b"ornes = true,", third[package.LUA + "V2/Mechanics/carryData.lua"])
            self.assertIn(b"ornes = false,", replay[package.LUA + "V2/Mechanics/carryData.lua"])
            self.assertEqual(third[package.CONFIG].count(b">V2_Ornes.xml<"), 1)
        folder = package.LUA + "MapScripts/"
        self.assertEqual(
            files.keys() - control.keys(),
            {folder + f"V2_TEST{part}.lua" for part in ("Wound", "Place", "Line", "Deploy")},
        )
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST network")
        data = files[package.LUA + "V2/Mechanics/carryData.lua"]
        for item in (b"roster = true", b"controlHP = 401.5", b"shift = 22400", b"nextY = -9980", b"northY = 12420"):
            self.assertIn(item, data)
        self.assertIn(b"require('MapScripts.V2_TESTWound')", files[folder + "V2_FrontA.lua"])
        self.assertIn(b"require('MapScripts.V2_TESTLine')", files[folder + "V2_FrontB.lua"])
        self.assertFalse(any(b"GiveTacticalSupply" in data for data in files.values()))
        self.assertEqual([k for k, v in files.items() if b"Set_Object_Health" in v], [folder + "V2_TESTWound.lua"])
        self.assertEqual([k for k, v in files.items() if b"Get_Trench_Links" in v], [folder + "V2_TESTLinks.lua"])

    def test_about_preserves_the_ornes_save_identity_and_only_turns_on_bezonvaux(self):
        with (
            daily_workspace() as (rev, _),
            patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"),
            patch("tools.maps.mapformat.advance.baked", return_value={}),
        ):

            def kit(mode):
                out = package.WORK / mode.upper()
                out.mkdir()
                received = []
                archive, _ = package.advance_archive(rev, out, received.append, mode=mode)
                self.assertEqual(archive.name, f"V2-TEST-{mode}-{rev[:12]}.zip")
                return package.readback(received[0])

            control, turn = kit("ornes"), kit("about")
            self.assertEqual(turn[META], control[META])
            folder = package.LUA + "MapScripts/"
            for side in "AC":
                entry = folder + f"V2_Front{side}.lua"
                self.assertEqual(turn[entry], control[entry])
            b = turn[folder + "V2_FrontB.lua"]
            self.assertLess(b.index(b"V2_TESTBreach"), b.index(b"V2_TESTLine"))
            self.assertIn(b"V2_TESTLine'),order)", b)
            self.assertTrue(b.rstrip().endswith(b"bind()"))
            data = package.LUA + "V2/Mechanics/carryData.lua"
            self.assertEqual(turn[data].replace(b" turning = true,", b""), control[data])
            self.assertIn(b"turning = true,", turn[data])
            self.assertIn("TEXT_V2_ABOUT_", turn[CSV].decode("utf-16"))
            with self.assertRaises(ValueError):
                package._about(rev, turn)

    def test_held_ground_ports_are_not_general_player_permissions(self):
        for name in (b"Add_Work_Veto_Circle", b"Clear_Work_Veto_Circles", b"Get_Region_State"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                package.player_only({"check.lua": b"return api." + name})

    def test_landing_read_only(self):
        with patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"):
            files = package.landing_files("HEAD")
            original = package.advance_files("HEAD")
        folder = package.LUA + "MapScripts/"
        self.assertEqual(original.keys() - files.keys(), {folder + "V2_TESTPlace.lua"})
        self.assertEqual(
            files.keys() - original.keys(),
            {folder + f"V2_TEST{name}.lua" for name in ("Links", "Landing", "Claims", "Paint")},
        )
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST landing")
        self.assertIn(b"roster = true,", files[package.LUA + "V2/Mechanics/carryData.lua"])
        self.assertIn(b"V2_TESTSweep'),nil,require('MapScripts.V2_TESTLinks')", files[folder + "V2_FrontA.lua"])
        self.assertIn(b"V2_TESTLanding')(require('MapScripts.V2_TESTWork'))", files[folder + "V2_FrontB.lua"])
        for name, blob in files.items():
            if name.endswith(".lua"):
                self.assertEqual(b"Check_Structure_Placement" in blob, name == folder + "V2_TESTLanding.lua")
                for method in (b"Request_Create_Structure", b"Set_Object_Health", b"GiveTacticalSupply"):
                    self.assertNotIn(method, blob)
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only({"check.lua": b"return api.Check_Structure_Placement"})

    def test_defender_allowance_only_on_the_second_field(self):
        with patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"):
            control = package.advance_files("HEAD", damage=True)
            files = package.entrench_files("HEAD")
        scripts = package.LUA + "MapScripts/"
        rules = package.LUA + "V2/Mechanics/entrench"
        grant = scripts + "V2_TESTEntrench.lua"
        entry = scripts + "V2_FrontB.lua"
        self.assertEqual(files.keys() - control.keys(), {grant, rules + ".lua", rules + "Data.lua"})
        self.assertEqual({k for k in control if control[k] != files[k]}, {entry, META, package.ART})
        self.assertEqual([k for k, data in files.items() if b"GiveTacticalSupply" in data], [grant])
        self.assertEqual(files[entry].replace(b",nil,require('MapScripts.V2_TESTEntrench')", b""), control[entry])
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST deepfront")
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only({"grant.lua": b"return Misc.GiveTacticalSupply"})

    def test_linked_line_is_scoped_to_the_two_live_fields(self):
        with patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"):
            for opts in ({}, {"damage": True, "restart": True}):
                with self.assertRaises(ValueError):
                    package.advance_files("HEAD", connected=True, **opts)
            plain = package.advance_files("HEAD", damage=True)
            files = package.advance_files("HEAD", damage=True, connected=True)
        control = package.LUA + "V2/Mechanics/carryData.lua"
        scripts = package.LUA + "MapScripts/"
        reader = scripts + "V2_TESTLinks.lua"
        self.assertEqual(files.keys() - plain.keys(), {reader})
        self.assertEqual(files[reader], Path("tools/lua/V2_TESTLinks.lua").read_bytes())
        self.assertEqual([k for k, body in files.items() if b"Get_Trench_Links" in body], [reader])
        self.assertIn(b"Set_Native_Recreate(false, 32, 2)", files[scripts + "V2_TESTAdvance.lua"])
        self.assertEqual(files[control], plain[control].replace(b"connected = false,", b"connected = true,"))
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST c5")
        for leaf in ("A", "B"):
            name = scripts + f"V2_Front{leaf}.lua"
            reader_arg = b",require('MapScripts.V2_TESTLinks')"
            # A nests the reader inside Finish(Carry(...)); B calls Place directly.
            tail = b"))\n" if leaf == "A" else b")\n"
            self.assertTrue(files[name].endswith(reader_arg + tail), files[name][-200:])
            self.assertEqual(files[name].replace(reader_arg, b""), plain[name])

    def test_restart_needs_damage_and_changes_only_handoff_timing_and_identity(self):
        with patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"):
            with self.assertRaises(ValueError):
                package.advance_files("HEAD", restart=True)
            damaged = package.advance_files("HEAD", damage=True)
            resumed = package.advance_files("HEAD", damage=True, restart=True)
        control = package.LUA + "V2/Mechanics/carryData.lua"
        self.assertEqual(resumed.keys(), damaged.keys())
        self.assertEqual({k for k in resumed if resumed[k] != damaged[k]}, {META, package.ART, control})
        self.assertEqual(ET.fromstring(resumed[META]).findtext("ModInfo/Name"), "V2_TEST c6")
        self.assertEqual(resumed[control], damaged[control].replace(b"restart = false,", b"restart = true,"))

    def test_wound_is_limited_to_one_advance_control(self):
        with patch.object(package, "_allied_instance", return_value="CAMPAIGN_STRATEGIC_ALLIES_01"):
            clean = package.advance_files("HEAD")
            damaged = package.advance_files("HEAD", damage=True)
        folder = package.LUA + "MapScripts/"
        wound = folder + "V2_TESTWound.lua"
        deploy = folder + "V2_TESTDeploy.lua"
        control = package.LUA + "V2/Mechanics/carryData.lua"
        self.assertEqual(damaged.keys() - clean.keys(), {wound, deploy})
        self.assertEqual(damaged[deploy], Path("tools/lua/V2_TESTDeploy.lua").read_bytes())
        self.assertEqual([k for k, v in damaged.items() if b"Set_Object_Health" in v], [wound])
        self.assertEqual(damaged[wound], Path("tools/lua/V2_TESTWound.lua").read_bytes())
        self.assertEqual(ET.fromstring(damaged[META]).findtext("ModInfo/Name"), "V2_TEST c4")
        self.assertIn(b"controlHP = 401.5,", damaged[control])
        for letter in "AB":
            key = folder + f"V2_Front{letter}.lua"
            fragment = b",require('MapScripts.V2_TESTWound')"
            if letter == "B":
                fragment += b",require('MapScripts.V2_TESTDeploy')"
            self.assertEqual(damaged[key].count(fragment), 1)
            self.assertEqual(damaged[key].replace(fragment, b""), clean[key])
        self.assertEqual(
            {k for k in clean if clean[k] != damaged[k]},
            {META, package.ART, control, folder + "V2_FrontA.lua", folder + "V2_FrontB.lua"},
        )
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only({"probe.lua": b"return link.Set_Object_Health"})

    def test_salvage_only_in_private_leaf(self):
        offer = package.finish_files("HEAD", winner="offer", scale=11)
        files = package.salvage_files("HEAD")
        folder = package.LUA + "MapScripts/"
        a = folder + "V2_FrontA.lua"
        self.assertEqual({name for name in offer if offer[name] != files[name]}, {META, package.ART, a})
        self.assertIn(b"'offer',11,require('MapScripts.V2_TESTSalvage')", files[a])
        self.assertIn(b"(require('MapScripts.V2_TESTOffer'),require('MapScripts.V2_TESTWork'))", files[a])
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST salvage")
        self.assertEqual(len(files) - len(offer), len(package.CORE_MODULES) + 5)
        self.assertIn(folder + "V2_TESTSettlement.lua", files)
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only({"probe.lua": files[folder + "V2_TESTSalvage.lua"]})

    def test_offset_only_on_first_winter_alias(self):
        files = package.offset_files("HEAD")
        folder = package.LUA + "MapScripts/"
        (leaf,) = ET.fromstring(files[package.FRONT_LEAVES])
        self.assertEqual(leaf.attrib, {"Name": "FAR_MAP_I_NORMAL_SIDE_A", "Modify": ""})
        (script,) = leaf
        self.assertEqual((script.tag, script.text), ("LuaMapScriptName", r"lua\MapScripts\V2_FrontA.lua"))
        self.assertEqual(ET.fromstring(files[META]).findtext("ModInfo/Name"), "V2_TEST offset")
        self.assertEqual(
            [node.text for node in ET.fromstring(files[package.CONFIG]).findall("ModConfig/*/Entry")],
            ["V2_FrontLeaves.xml"],
        )
        helpers = ["V2_TEST" + name for name in ("State", "Finish", "Offset", "Work", "Settlement")]
        self.assertEqual(
            set(files),
            {
                META,
                package.ART,
                package.CONFIG,
                package.FRONT_LEAVES,
                *(folder + name + ".lua" for name in [*helpers, "V2_FrontA", "V2_Front"]),
                *(
                    package.LUA + "V2/" + module + ".lua"
                    for module in (*package.CORE_MODULES, "Mechanics/offset", "Mechanics/offsetData")
                ),
            },
        )
        for name in helpers:
            self.assertEqual(files[folder + name + ".lua"], Path(f"tools/lua/{name}.lua").read_bytes())
        self.assertIn(b"'offset',11,require('MapScripts.V2_TESTOffset')", files[folder + "V2_FrontA.lua"])
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only({"writer.lua": b"return PGServer.Set_Object_Y"})

    def test_sweep_only_adds_offer_to_december(self):
        hold = package.offset_files("HEAD")
        sweep = package.offset_files("HEAD", sweep=True)
        folder = package.LUA + "MapScripts/"
        offer, entry = (folder + name + ".lua" for name in ("V2_TESTOffer", "V2_FrontA"))
        self.assertEqual(sweep.pop(offer), Path(package.TEST_OFFER).read_bytes())
        self.assertEqual(set(hold), set(sweep))
        self.assertEqual({key for key in hold if hold[key] != sweep[key]}, {META, package.ART, entry})
        self.assertEqual(ET.fromstring(sweep[META]).findtext("ModInfo/Name"), "V2_TEST sweep")
        self.assertTrue(
            sweep[entry].endswith(
                b"require('MapScripts.V2_TESTFinish')('sweep',11,require('MapScripts.V2_TESTOffset')("
                b"require('MapScripts.V2_TESTWork'),require('MapScripts.V2_TESTOffer')))\n"
            )
        )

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
            ("ordinary.lua", Path("tools/lua/V2_TESTRoute.lua").read_bytes()),
            ("ordinary.lua", Path("tools/lua/V2_TESTArrival.lua").read_bytes()),
            ("ordinary.lua", Path("tools/lua/V2_TESTCompanies.lua").read_bytes()),
            ("ordinary.lua", Path("tools/lua/V2_TESTApproach.lua").read_bytes()),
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
    def test_campaign_layer_reopens_exact_bytes_before_and_after_seal(self):
        source = self.work / "field.tga"
        source.write_bytes(b"image")
        field = package.CampaignLayer(source, package.digest(b"image"))
        key = "V2/Data/Art/fixture.tga"
        members = self.members | {key: field}
        for change in ("none", "before", "during", "link"):
            out = self.work / change
            out.mkdir()
            source.write_bytes(b"image")
            if change == "none":
                result = package.archive_check(members, out, "a.zip", self.assertTrue)
                self.assertEqual(package.original(result, stem="A"), self.files)
                continue
            if change == "before":
                source.write_bytes(b"drift")
            if change == "link":
                (self.work / "second-name").hardlink_to(source)
            with self.subTest(change=change), self.assertRaises(ValueError):
                package.archive_check(members, out, "a.zip", lambda _: source.write_bytes(b"drift"))
            self.assertFalse((out / "a.zip").exists())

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


class ReliefTest(unittest.TestCase):
    def setUp(self):
        self.files = package.relief_files("HEAD", b"tile")

    def test_single_tactical_leaf(self):
        package.verify_relief(self.files, "HEAD")
        paths = [name for name in self.files if name.endswith(".lua")]
        self.assertEqual(len(paths), 9)
        self.assertEqual(len(self.files), 13)
        self.assertNotIn(CSV, self.files)
        for key in self.files:
            with self.subTest(missing=key), self.assertRaises(ValueError):
                package.verify_relief({k: v for k, v in self.files.items() if k != key}, "HEAD")
        for key in paths:
            self.reject(key, self.files[key] + b"\n-- different source\n")

    def reject(self, key, data):
        with self.subTest(key=key), self.assertRaises(ValueError):
            package.verify_relief(self.files | {key: data}, "HEAD")

    def test_no_other_bindings(self):
        for key in (package.FRONT_AGE, package.FRONT_LEAVES, FIELDS, "Data/XML/V2_Depot.xml"):
            self.reject(key, b"<extra/>")
        for key, old, new in (
            (package.CONFIG, b"</Entry>", b"</Entry><Entry>V2_FrontLeaves.xml</Entry>"),
            (package.RELIEF_XML, b"_1916", b"_1918"),
            (package.RELIEF_XML, b"V2_Handover.lua", b"V2_FrontA.lua"),
            (package.RELIEF_XML, b"</Instance>", b"<MapFileName>other.ted</MapFileName></Instance>"),
            (META, b"GENERAL", b"SKIRMISH"),
            (META, b"0</VersionHigh>", b"1</VersionHigh>"),
            (META, b"12</VersionLow>", b"11</VersionLow>"),
        ):
            self.assertIn(old, self.files[key])
            self.reject(key, self.files[key].replace(old, new))

    def test_campaign_seals_only_the_assignment(self):
        with (
            daily_workspace() as (rev, version),
            patch.object(daily, "pair") as fields,
            patch.object(daily, "validate_relief") as validate,
            patch.object(daily.game, "install") as install,
        ):
            daily.build(relief=True)
            version.assert_called_once_with("docs/RELIEF.md")
            fields.assert_not_called()
            install.assert_not_called()
            (archive,) = package.WORK.glob("relief-*/V2-relief-*.zip")
            validate.assert_called_once_with(archive.parent / "V2", rev)
            pin = archive.relative_to(package.WORK), package.digest(archive.read_bytes())
            files = package.original(pin)
            tile = files["TheGreatWar_Mod.jpg"]
            with Image.open(BytesIO(tile)) as frame:
                self.assertEqual((frame.format, frame.size, frame.mode), ("JPEG", (600, 429), "RGB"))
                frame.load()
            self.assertEqual(files, self.files | {"TheGreatWar_Mod.jpg": tile})
            with ZipFile(archive) as bundle:
                self.assertEqual(bundle.read("INSTALL.md"), Path("docs/RELIEF.md").read_bytes())
                self.assertEqual(bundle.read("REVISION.txt"), (rev + "\n").encode())

    def test_replay_uses_extracted_tree(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(package, "front_stock") as stock,
            patch.object(daily, "subprocess") as run,
        ):
            folder = Path(tmp) / "V2"
            stage(folder, self.files)
            daily.validate_relief(folder, "HEAD")
            stock.assert_called_once_with(package.WORK / "game/ModTools/src")
            run.run.assert_called_once()
            self.assertEqual(
                run.run.call_args.args[0][1:],
                [
                    "tools/lua/handover.lua",
                    str(folder / package.LUA) + "/",
                    str(package.WORK / "game/ModTools/src/lua") + "/",
                ],
            )
            self.assertEqual(run.run.call_args.kwargs, {"cwd": package.ROOT, "check": True})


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


class BombersStockTest(unittest.TestCase):
    def _write_stock(self, root: Path, extra_weapon: str = "") -> None:
        files = {
            "xml/Objects/Units/Allies/Unit_AIR_British_HandleyPage_00.xml": "Bomber_Anti_Structure_Attack_Ability",
            "xml/Objects/Units/CentralPowers/Unit_AIR_German_GothaGIV_00.xml": (
                "German_Bomber_Anti_Structure_Attack_Ability"
            ),
        }
        for rel, ability in files.items():
            path = root / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(
                f"<ObjectTypeList><ObjectTypeClass Name='{ability}'><WeaponAbilityComponent>"
                f"<TypeOfDamage>Damage_Explosive</TypeOfDamage>"
                f"<AoEDamage>200 + SourceAttribute.GenericEffectValue1</AoEDamage>"
                f"{extra_weapon}</WeaponAbilityComponent></ObjectTypeClass></ObjectTypeList>",
                encoding="utf-8",
            )

    def test_bombers_stock_passes_on_unset_spread_and_rejects_drift(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write_stock(root)
            package.bombers_stock(root)
            self._write_stock(root, "<VolleySpreadRandomOffset>900</VolleySpreadRandomOffset>")
            with self.assertRaises(ValueError):
                package.bombers_stock(root)

    def test_bombers_archive_seals_isolated_override(self):
        with daily_workspace() as (rev, _):
            seen: dict[str, bytes] = {}
            out = package.WORK / "TEST"
            out.mkdir()

            def validate(root: Path) -> None:
                seen.update(package.readback(root))

            rel, digest_hex = package.bombers_archive(rev, out, validate)
            self.assertTrue((package.WORK / rel).is_file())
            self.assertEqual(len(digest_hex), 64)
            self.assertEqual(
                [e.text for e in ET.fromstring(seen[package.CONFIG]).findall("ModConfig/*/Entry")],
                ["V2_Bombers.xml"],
            )
            self.assertIn("Data/XML/V2_Bombers.xml", seen)


class SpecialistAudioTest(unittest.TestCase):
    def test_specialist_audio_xml_uses_append_modify_and_exact_mappings(self):
        root = ET.fromstring(Path("mod", player_front.SPECIALIST_AUDIO).read_bytes())
        self.assertEqual(root.tag, "ObjectTypeList")
        specialist_tags = {
            "COMPANY_Infantry_American_Raider": "ARD",
            "COMPANY_Infantry_British_Flamethrower": "BFT",
            "COMPANY_Infantry_British_Raider": "RAI",
            "COMPANY_Infantry_Canadian_Raider": "CRA",
            "COMPANY_Infantry_French_Flamethrower": "FFT",
            "COMPANY_Infantry_French_Raider": "FRD",
            "COMPANY_Infantry_German_Grenadier": "GGR",
            "COMPANY_Infantry_German_Stormtrooper": "STM",
            "COMPANY_Infantry_Indian_Raider": "INR",
        }
        expected = {
            name: [
                ("Command_Stop", f"TEXT_SFX_{tag}_CONTROL_STOP"),
                ("Company_Formation_Skirmish", f"TEXT_SFX_{tag}_CONTROL_SKIRMISH"),
                ("Company_Formation_Column", f"TEXT_SFX_{tag}_CONTROL_COLUMN"),
            ]
            for name, tag in specialist_tags.items()
        }
        expected["COMPANY_Infantry_Indian"] = [
            ("Company_Formation_Skirmish", "TEXT_SFX_INI_SKIRMISH"),
            ("Company_Formation_Column", "TEXT_SFX_INI_COLUMN"),
            ("Company_Formation_Skirmish_Tier_3", "TEXT_SFX_IUI_SKIRMISH"),
            ("Company_Formation_Column_Tier_3", "TEXT_SFX_IUI_COLUMN"),
        ]
        expected["COMPANY_Tank_British_Whippet"] = [
            ("Command_Select", "TEXT_SFX_WHP_SELECT"),
            ("Command_Move", "TEXT_SFX_WHP_MOVE"),
            ("Command_Attack", "TEXT_SFX_WHP_ATTACK"),
            ("Command_Move_In_Group", "TEXT_SFX_WHP_MOVE"),
            ("Command_Attack_In_Group", "TEXT_SFX_WHP_ATTACK"),
            ("Company_Reinforcement_Placed_2D", "TEXT_SFX_WHP_REINFORCEMENTS"),
        ]
        seen = {}
        for node in root:
            self.assertEqual(node.tag, "ObjectTypeClass")
            self.assertEqual(node.attrib.get("Modify"), "")
            name = node.attrib["Name"]
            self.assertNotIn(name, seen)
            (sfx_map,) = node.findall("AudioComponent/SFXMap")
            self.assertEqual(sfx_map.attrib, {"append": ""})
            entries = [(e.findtext("key"), e.findtext("value")) for e in sfx_map.findall("entry")]
            seen[name] = entries
            self.assertEqual(entries, expected[name])
        self.assertEqual(set(seen), set(expected))

    @staticmethod
    def _bellicourt_fixture():
        bellicourt = {k: b"pin-" + k.encode() for k in bellicourt_grid_test.BASE_FILES}
        bellicourt[package.CONFIG] = (
            b"<ModConfigs><ModConfig><AdditionalInstancesXMLFiles>"
            b"<Entry>V2_Fields.xml</Entry>"
            b"</AdditionalInstancesXMLFiles></ModConfig></ModConfigs>"
        )
        bellicourt[package.FIELDS] = (
            b"<Instances><Instance Name='V2_BELLICOURT_00'>"
            b"<LuaMapScriptName>lua\\MapScripts\\V2_BELLICOURT_00.lua</LuaMapScriptName>"
            b"</Instance></Instances>"
        )
        bellicourt[package.META] = (
            b"<GreatWarMods><ModInfo>"
            b"<Name>The Great War V2</Name>"
            b"<Description>PRIVATE SMOKE ONLY. Bellicourt.</Description>"
            b"<Author>V2 project</Author>"
            b"<VersionHigh>0</VersionHigh>"
            b"<VersionLow>4</VersionLow>"
            b"<ModTypeText>TEXT_MOD_MANAGER_MOD_TYPE_SKIRMISH</ModTypeText>"
            b"</ModInfo></GreatWarMods>"
        )
        bellicourt[package.CSV] = "TEXT ID,English\r\n".encode("utf-16")
        bellicourt[package.ART] = b"\xff\xd8\xff\xd9"
        return bellicourt

    def test_bellicourt_grid_test_payload_closed_allowlist(self):
        with daily_workspace() as (rev, _):
            bellicourt = self._bellicourt_fixture()
            files = bellicourt_grid_test.payload(rev, bellicourt)
            self.assertEqual(tuple(sorted(files)), bellicourt_grid_test.EXPECTED_FILES)
            self.assertEqual(
                [
                    e.text
                    for e in ET.fromstring(files[package.CONFIG]).findall(
                        "ModConfig/AdditionalObjectStateXMLFiles/Entry"
                    )
                ],
                ["V2_HeldGroundState.xml"],
            )
            self.assertEqual(
                ET.fromstring(files[package.FIELDS]).findtext("Instance[@Name='V2_BELLICOURT_00']/LuaMapScriptName"),
                r"lua\MapScripts\V2_TESTBellicourtGrid.lua",
            )
            meta = ET.fromstring(files[package.META]).find("ModInfo")
            self.assertEqual(meta.findtext("Name"), "V2_TEST hg-grid")
            self.assertEqual(meta.findtext("VersionLow"), "1")
            self.assertEqual(meta.findtext("ModTypeText"), package.GENERAL)
            self.assertTrue((meta.findtext("Description") or "").startswith("TEST ONLY. "))
            bellicourt_grid_test._verify_unchanged_bellicourt(files, bellicourt)

    def test_scars_look_test_payload_and_xml_validation(self):
        silent_pers = (
            b"<AI_Personalities>"
            b"<AIPersonalityTypeClass name='Balanced'>"
            b"<LuaFilename>lua\\AI\\V2_TESTSilent.lua</LuaFilename>"
            b"<AvailableInSkirmish>True</AvailableInSkirmish>"
            b"</AIPersonalityTypeClass>"
            b"<AIPersonalityTypeClass name='BalancedStrategic'>"
            b"<LuaFilename>lua\\AI\\TGWStrategicAI.lua</LuaFilename>"
            b"<AvailableInSkirmish>False</AvailableInSkirmish>"
            b"</AIPersonalityTypeClass>"
            b"</AI_Personalities>"
        )
        with (
            daily_workspace() as (rev, _),
            tempfile.TemporaryDirectory() as tmp,
            patch.object(package, "_personalities", return_value=silent_pers) as pers_mock,
        ):
            bellicourt = self._bellicourt_fixture()
            files = scars_look_test.payload(rev, bellicourt)
            pers_mock.assert_called_once_with(silent=True)
            self.assertEqual(tuple(sorted(files)), scars_look_test.EXPECTED_FILES)
            bellicourt_grid_test.verify_unchanged_base(files, bellicourt, scars_look_test.EXPECTED_FILES)
            cfg = ET.fromstring(files[package.CONFIG])
            self.assertEqual(
                [e.text for e in cfg.findall("ModConfig/AdditionalSurfaceFXXMLFiles/Entry")],
                ["V2_TESTScarsSurfaceFX.xml"],
            )
            self.assertEqual(
                [e.text for e in cfg.findall("ModConfig/AdditionalGameObjectXMLFiles/Entry")],
                ["V2_TESTScarsEffects.xml", "V2_TESTScarsObjects.xml", "V2_TankArmorSupport.xml"],
            )
            self.assertIsNone(cfg.find("ModConfig/AdditionalEffectClassesXMLFiles"))
            self.assertEqual(
                ET.fromstring(files[package.FIELDS]).findtext("Instance[@Name='V2_BELLICOURT_00']/LuaMapScriptName"),
                r"lua\MapScripts\V2_TESTScarsLook.lua",
            )
            pers = ET.fromstring(files[player_front.TACTICAL_AI_XML])
            self.assertEqual(
                pers.findtext("AIPersonalityTypeClass[@name='Balanced']/LuaFilename"),
                r"lua\AI\V2_BestAI_Tactical.lua",
            )
            self.assertEqual(
                pers.findtext("AIPersonalityTypeClass[@name='BalancedStrategic']/LuaFilename"),
                r"lua\AI\TGWStrategicAI.lua",
            )
            self.assertEqual(files[player_front.TANK_ARMOR_SUPPORT], stock_fixes.tank_armor_support_xml())
            self.assertFalse(any("Strategic" in k or "ModSettings" in k or "ott_" in k.lower() for k in files))
            meta = ET.fromstring(files[package.META]).find("ModInfo")
            self.assertEqual(meta.findtext("Name"), "V2_TEST scars-look")
            self.assertEqual(meta.findtext("VersionLow"), "1")
            self.assertEqual(meta.findtext("ModTypeText"), package.GENERAL)
            self.assertEqual(ET.fromstring(files[scars_look_test.EFFECTS_XML]).tag, "ObjectTypeList")
            # Zero Decoration objects or redundant ModelComponent in the generated XMLs.
            objs_root = ET.fromstring(files[scars_look_test.OBJECTS_XML])
            self.assertTrue(all(n.get("Classification") == "Attachment" for n in objs_root))
            self.assertIsNone(objs_root.find(".//ModelComponent"))
            root = Path(tmp) / "V2"
            stage(root, files)
            game_data.check_xml(root, None)
            scars_look_test.rehearse_tactical_ai(root, None)
            # Negative dependency rehearsal: removing V2/Core.lua must fail hard, never silently fall back.
            (root / (package.LUA + "V2/Core.lua")).unlink()
            with self.assertRaises(subprocess.CalledProcessError):
                scars_look_test.rehearse_tactical_ai(root, None)


class TankArmorSupportTest(unittest.TestCase):
    _ARMOR_GEN = "Armor_Support_Bonus_Aura_Radius_From_Tech_Effect_Generator"
    _WEATHER_GEN = "Universal_Weather_Sight_Reduction_Effect_Generator"

    @staticmethod
    def _weapon_arc_tuple(entry: ET.Element) -> tuple:
        fields = (
            "AbilityType",
            "FireArcDegrees",
            "Offset/X",
            "Offset/Y",
            "Color/R",
            "Color/G",
            "Color/B",
            "Color/A",
            "Texture",
            "DrawInnerOutline",
            "AlphaBlendedLines",
        )
        return tuple((entry.findtext(path) or "").strip() for path in fields)

    def test_tank_armor_support_xml_uses_additive_modify_and_exact_omissions(self):
        root = ET.fromstring(stock_fixes.tank_armor_support_xml())
        self.assertEqual(root.tag, "ObjectTypeList")
        both = [self._ARMOR_GEN, self._WEATHER_GEN]
        expected = {
            "Unit_VEH_Tank_American_FT_00": (
                False,
                both,
                (
                    "Tank_FrenchFT_Attack_Ability",
                    "360",
                    "I_FIRINGARC_FADEIN",
                    "American_Tank_Morale_Bonus_Effect_Generator",
                ),
            ),
            "Unit_VEH_Tank_American_FT_01": (
                False,
                both,
                (
                    "Tank_FrenchFT_Attack_Ability",
                    "360",
                    "I_FIRINGARC_FADEIN",
                    "American_Tank_Morale_Bonus_Effect_Generator",
                ),
            ),
            "Unit_VEH_Tank_British_MkI_00": (
                False,
                None,
                (
                    "Tank_British_MkI_Cannon_Attack_Ability",
                    "270",
                    "I_FiringArc_FadedEdges",
                    "British_Tank_Morale_Bonus_Effect_Generator",
                ),
            ),
            "Unit_VEH_Tank_British_MkI_01": (
                False,
                None,
                (
                    "Tank_British_MkI_Cannon_Attack_Ability",
                    "270",
                    "I_FiringArc_FadedEdges",
                    "British_Tank_Morale_Bonus_Effect_Generator",
                ),
            ),
            "Unit_VEH_Tank_French_Heavy_00": (
                False,
                None,
                (
                    "Tank_French_Heavy_Tank_Cannon_Attack_Ability",
                    "360",
                    "I_FiringArc_FadedEdges",
                    "French_Tank_Morale_Bonus_Effect_Generator",
                ),
            ),
            "Unit_VEH_Tank_German_Captured_MkIV_01": (
                True,
                both,
                (
                    "Tank_British_MkIV_Cannon_Attack_Ability",
                    "270",
                    "I_FiringArc_FadedEdges",
                    "German_Tank_Morale_Bonus_Effect_Generator",
                ),
            ),
            "Unit_VEH_Tank_German_FlakpanzerA7V_00": (True, [self._ARMOR_GEN], None),
            "Unit_VEH_Tank_French_FT_00": (False, None, None),
            "Unit_VEH_Tank_French_FT_01": (False, None, None),
        }
        ft_tanks = {
            "Unit_VEH_Tank_French_FT_00",
            "Unit_VEH_Tank_French_FT_01",
            "Unit_VEH_Tank_American_FT_00",
            "Unit_VEH_Tank_American_FT_01",
        }
        seen = set()
        for node in root:
            self.assertEqual(node.tag, "ObjectTypeClass")
            self.assertEqual(node.attrib.get("Modify"), "")
            name = node.attrib["Name"]
            self.assertNotIn(name, seen)
            seen.add(name)
            want_aoe, want_gens, want_ring = expected[name]
            self.assertIsNone(node.find("DamageableComponent"))
            dbv = node.find("AttributeDirectoryComponent/DynamicBaseValues")
            if want_aoe:
                self.assertEqual(dbv.attrib, {"append": ""})
                self.assertEqual(
                    [(e.findtext("Key"), e.findtext("Value/OverrideValue")) for e in dbv.findall("Entry")],
                    [("AreaOfEffectValue1", "0")],
                )
            else:
                self.assertIsNone(dbv)
            sgs = node.find("EffectSystemComponent/StartingGeneratorSet")
            if want_gens is not None:
                self.assertEqual(sgs.attrib, {"append": ""})
                self.assertEqual([e.text for e in sgs.findall("Entry")], want_gens)
            else:
                self.assertIsNone(sgs)
            sfx = node.findtext("SurfaceFXComponent/SurfaceFXName")
            self.assertEqual(sfx, "SurfaceFX_Tank_Track_Generic_SM" if name in ft_tanks else None, name)
            arcs = node.find("SelectComponent/SelectedAbilityFiringArcs")
            if want_ring is not None:
                weapon, deg, tex, morale = want_ring
                self.assertEqual(arcs.attrib, {"network": "client", "overwrite": ""})
                entries = arcs.findall("Entry")
                self.assertEqual(len(entries), 2)
                self.assertEqual(
                    self._weapon_arc_tuple(entries[0]),
                    (weapon, deg, "0", "0", "1.0", "0.6", "0.0", "1.0", tex, "false", "true"),
                )
                self.assertEqual(entries[1].findtext("EffectType"), morale)
            else:
                self.assertIsNone(arcs)
        self.assertEqual(seen, set(expected))

    @staticmethod
    def _resolve_tank_generators(objects: dict[str, ET.Element], mod_root: ET.Element) -> dict[str, list[str]]:
        def resolve_base(name: str) -> list[str]:
            node = objects[name]
            var = node.attrib.get("Variant", "")
            base = resolve_base(var) if var in objects else []
            sgs = node.find("EffectSystemComponent/StartingGeneratorSet")
            if sgs is None:
                return list(base)
            own = [(e.text or "").strip() for e in sgs]
            return list(base) + own if "append" in sgs.attrib else own

        resolved = {name: resolve_base(name) for name in objects if name.startswith("Unit_VEH_Tank_")}
        for mod in mod_root.findall("ObjectTypeClass"):
            name = mod.attrib["Name"]
            sgs = mod.find("EffectSystemComponent/StartingGeneratorSet")
            if name in resolved and sgs is not None:
                own = [(e.text or "").strip() for e in sgs]
                resolved[name] = resolved[name] + own if "append" in sgs.attrib else own
        return resolved

    def test_tank_armor_support_resolved_inheritance_has_exact_single_entries(self):
        mod_root = ET.fromstring(stock_fixes.tank_armor_support_xml())
        full_set = f"<Entry>{self._ARMOR_GEN}</Entry><Entry>{self._WEATHER_GEN}</Entry>"
        synthetic = {
            "Base_Unit": ET.fromstring('<ObjectTypeClass Name="Base_Unit"/>'),
            "Unit_VEH_Tank_French_FT_00": ET.fromstring(
                f'<ObjectTypeClass Name="Unit_VEH_Tank_French_FT_00" Variant="Base_Unit">'
                f"<EffectSystemComponent><StartingGeneratorSet>{full_set}</StartingGeneratorSet>"
                f"</EffectSystemComponent><SurfaceFXComponent>"
                f"<SurfaceFXName>SurfaceFX_Tank_Track_Generic</SurfaceFXName>"
                f"</SurfaceFXComponent></ObjectTypeClass>"
            ),
            "Unit_VEH_Tank_French_FT_01": ET.fromstring(
                f'<ObjectTypeClass Name="Unit_VEH_Tank_French_FT_01" Variant="Base_Unit">'
                f"<EffectSystemComponent><StartingGeneratorSet>{full_set}</StartingGeneratorSet>"
                f"</EffectSystemComponent><SurfaceFXComponent>"
                f"<SurfaceFXName>SurfaceFX_Tank_Track_Generic</SurfaceFXName>"
                f"</SurfaceFXComponent></ObjectTypeClass>"
            ),
            "Unit_VEH_Tank_American_FT_00": ET.fromstring(
                '<ObjectTypeClass Name="Unit_VEH_Tank_American_FT_00" Variant="Unit_VEH_Tank_French_FT_00">'
                '<EffectSystemComponent><StartingGeneratorSet overwrite=""/>'
                "</EffectSystemComponent></ObjectTypeClass>"
            ),
            "Unit_VEH_Tank_American_FT_01": ET.fromstring(
                '<ObjectTypeClass Name="Unit_VEH_Tank_American_FT_01" Variant="Unit_VEH_Tank_French_FT_01">'
                '<EffectSystemComponent><StartingGeneratorSet overwrite=""/>'
                "</EffectSystemComponent></ObjectTypeClass>"
            ),
            "Unit_VEH_Tank_German_Captured_MkIV_01": ET.fromstring(
                '<ObjectTypeClass Name="Unit_VEH_Tank_German_Captured_MkIV_01" Variant="Base_Unit">'
                "<EffectSystemComponent><StartingGeneratorSet/></EffectSystemComponent>"
                "<SurfaceFXComponent><SurfaceFXName>SurfaceFX_Tank_Track_Generic</SurfaceFXName>"
                "</SurfaceFXComponent></ObjectTypeClass>"
            ),
            "Unit_VEH_Tank_German_FlakpanzerA7V_00": ET.fromstring(
                f'<ObjectTypeClass Name="Unit_VEH_Tank_German_FlakpanzerA7V_00" Variant="Base_Unit">'
                f"<EffectSystemComponent><StartingGeneratorSet><Entry>{self._WEATHER_GEN}</Entry>"
                f"</StartingGeneratorSet></EffectSystemComponent>"
                f"<SurfaceFXComponent><SurfaceFXName>SurfaceFX_Tank_Track_Generic</SurfaceFXName>"
                f"</SurfaceFXComponent></ObjectTypeClass>"
            ),
        }
        for name, gens in self._resolve_tank_generators(synthetic, mod_root).items():
            self.assertEqual(gens.count(self._ARMOR_GEN), 1, name)
            self.assertEqual(gens.count(self._WEATHER_GEN), 1, name)
        self._assert_tank_tracks(synthetic, mod_root)
        stock_units = package.WORK / "game/ModTools/src/xml/Objects/Units"
        if stock_units.is_dir():
            stock_objs: dict[str, ET.Element] = {}
            for xml_path in stock_units.rglob("*.xml"):
                if "Base_Unit" not in xml_path.name and "Unit_VEH_Tank_" not in xml_path.name:
                    continue
                for obj in ET.parse(xml_path).getroot().findall("ObjectTypeClass"):
                    obj_name = obj.attrib.get("Name", "")
                    if obj_name == "Base_Unit" or obj_name.startswith("Unit_VEH_Tank_"):
                        stock_objs[obj_name] = obj
            resolved = self._resolve_tank_generators(stock_objs, mod_root)
            self.assertEqual(len(resolved), 17)
            for name, gens in resolved.items():
                self.assertEqual(gens.count(self._ARMOR_GEN), 1, name)
                self.assertEqual(gens.count(self._WEATHER_GEN), 1, name)
            self._assert_stock_tank_weapon_arcs(stock_objs, mod_root)
            self._assert_tank_tracks(stock_objs, mod_root)

    def _assert_tank_tracks(self, stock_objs: dict[str, ET.Element], mod_root: ET.Element):
        def base_track(name: str) -> str:
            node = stock_objs[name]
            sfx = node.findtext("SurfaceFXComponent/SurfaceFXName")
            if sfx is not None:
                return sfx.strip()
            var = node.attrib.get("Variant", "")
            return base_track(var) if var in stock_objs else ""

        resolved = {name: base_track(name) for name in stock_objs if name.startswith("Unit_VEH_Tank_")}
        for mod in mod_root.findall("ObjectTypeClass"):
            name = mod.attrib["Name"]
            sfx = mod.findtext("SurfaceFXComponent/SurfaceFXName")
            if name in resolved and sfx is not None:
                resolved[name] = sfx.strip()
        ft_tanks = {
            "Unit_VEH_Tank_French_FT_00",
            "Unit_VEH_Tank_French_FT_01",
            "Unit_VEH_Tank_American_FT_00",
            "Unit_VEH_Tank_American_FT_01",
        }
        for name, track in resolved.items():
            want = "SurfaceFX_Tank_Track_Generic_SM" if name in ft_tanks else "SurfaceFX_Tank_Track_Generic"
            self.assertEqual(track, want, name)

    def _assert_stock_tank_weapon_arcs(self, stock_objs: dict[str, ET.Element], mod_root: ET.Element):
        def stock_weapon_arc(name: str) -> ET.Element:
            node = stock_objs[name]
            arcs = node.find("SelectComponent/SelectedAbilityFiringArcs")
            if arcs is not None:
                return arcs.findall("Entry")[0]
            return stock_weapon_arc(node.attrib["Variant"])

        for mod in mod_root.findall("ObjectTypeClass"):
            arcs = mod.find("SelectComponent/SelectedAbilityFiringArcs")
            if arcs is not None:
                name = mod.attrib["Name"]
                self.assertEqual(
                    self._weapon_arc_tuple(arcs.findall("Entry")[0]),
                    self._weapon_arc_tuple(stock_weapon_arc(name)),
                    name,
                )


class UnitOmissionsTest(unittest.TestCase):
    _AMMO_AURA = "Ammo_Dump_Ability_Cost_Reduction_Aura_Effect_Generator"
    _SPURS = tuple(f"Trench_Spur_AmmoDump_German{s}" for s in ("", "_01", "_02", "_03", "_04", "_05"))
    _AA_ALLIES = (
        "Turret_AntiAir_British_Brush_Proxy",
        "Turret_AntiAir_American_Brush_Proxy",
        "Turret_AntiAir_French_Brush_Proxy",
    )
    _MORTARS_ALLIES = tuple(
        f"Turret_Mortar_Concrete_{n}"
        for n in ("Allies", "American", "Australian", "Belgian", "Canadian", "French", "Indian")
    )

    _GERMAN_GUN = "Turret_Mortar_Concrete_German"
    _BRUSH = "Turret_Mortar_Concrete_German_Brush_Proxy"
    _HEALTH = "DamageableComponent/MaxHealth/OverrideValue"

    def test_concrete_mortar_matches_allies_without_changing_price_or_spur(self):
        guns = (self._MORTARS_ALLIES[0], self._GERMAN_GUN, self._BRUSH)
        # Variant inheritance precedes Modify: the brush starts with the German gun's original value.
        health = dict.fromkeys(guns, "300")
        health[guns[0]] = "600"
        proto = package.WORK / "game/ModTools/src/xml/Objects/Prototype_Test"
        if proto.is_dir():
            for side, gun in zip(("Allies", "German"), guns[:2], strict=True):
                spur = f"Trench_Spur_Mortar_Concrete_{side}"
                records = {o.get("Name"): o for o in ET.parse(proto / f"{spur}.xml").findall("ObjectTypeClass")}
                self.assertEqual(records[gun].findtext(self._HEALTH), health[gun])
                self.assertEqual(records[spur].findtext(self._HEALTH), "2000")
                self.assertEqual(records[spur].findtext("StructureConstructionComponent/InitialPrice"), "50")
                if side == "German":
                    self.assertEqual(records[self._BRUSH].get("Variant"), gun)
                    self.assertIsNone(records[self._BRUSH].find(self._HEALTH))
        root = ET.fromstring(stock_fixes.unit_omissions_xml())
        for obj in root:
            name = obj.get("Name")
            self.assertFalse(name.startswith("Trench_Spur_Mortar"))
            if name in guns:
                allowed = {"SelectComponent"}
                if name != guns[0]:
                    allowed.add("DamageableComponent")
                    health[name] = obj.findtext(self._HEALTH)
                self.assertCountEqual([c.tag for c in obj], allowed)
        self.assertEqual(health, dict.fromkeys(guns, "600"))

    def test_health_is_not_a_general_unit_override(self):
        for fault in ("other", "price", "duplicate", "value", "attribute"):
            root = ET.fromstring(stock_fixes.unit_omissions_xml())
            gun = root.find(f"ObjectTypeClass[@Name='{self._GERMAN_GUN}']")
            if fault == "other":
                gun.set("Name", self._MORTARS_ALLIES[0])
            elif fault == "price":
                ET.SubElement(gun.find("DamageableComponent"), "InitialPrice").text = "0"
            elif fault == "duplicate":
                gun.append(gun.find("DamageableComponent"))
            elif fault == "value":
                gun.find(self._HEALTH).text = "601"
            else:
                gun.find(self._HEALTH).set("append", "")
            with self.subTest(fault=fault), self.assertRaises(ValueError):
                list(game_data.references(gun, "omissions"))

    @staticmethod
    def _arc_keys(arcs: ET.Element | None) -> list[tuple[str, str]]:
        if arcs is None:
            return []
        return [
            ("EffectType", (e.findtext("EffectType") or "").strip())
            if e.find("EffectType") is not None
            else ("AbilityType", (e.findtext("AbilityType") or "").strip())
            for e in arcs.findall("Entry")
        ]

    def test_unit_omissions_xml_uses_additive_modify_and_exact_fixes(self):
        root = ET.fromstring(stock_fixes.unit_omissions_xml())
        self.assertEqual(root.tag, "ObjectTypeList")
        self.assertEqual(root.findall("EffectGeneratorTypeClass"), [])
        self.assertEqual(root.findall("EffectTypeClass"), [])
        objs = {n.attrib["Name"]: n for n in root.findall("ObjectTypeClass")}
        for node in objs.values():
            self.assertEqual(node.attrib.get("Modify"), "")
            if node.get("Name") in (self._GERMAN_GUN, self._BRUSH):
                self.assertEqual(node.findtext(self._HEALTH), "600")
            else:
                self.assertIsNone(node.find("DamageableComponent"))
        mortar_want = [
            ("AbilityType", "Mortar_Concrete_Attack_Ability"),
            ("AbilityType", "Mortar_Min_Range_Dummy_Attack_Ability"),
        ]
        expected_arcs = {
            "Structure_AmmoDump_British_Brush_Proxy": [("EffectType", self._AMMO_AURA)],
            "Structure_AmmoDump_German": [("EffectType", self._AMMO_AURA)],
            "Structure_AmmoDump_German_Brush_Proxy": [("EffectType", self._AMMO_AURA)],
            **{name: [("EffectType", self._AMMO_AURA)] for name in self._SPURS},
            **{name: [("AbilityType", "AA_Turret_Attack_Ability")] for name in self._AA_ALLIES},
            "Turret_AntiAir_German_Brush_Proxy": [("AbilityType", "German_AA_Nest_Attack_Ability")],
            **{
                name: mortar_want
                for name in (
                    *self._MORTARS_ALLIES,
                    "Turret_Mortar_Concrete_German",
                    "Turret_Mortar_Concrete_German_Brush_Proxy",
                )
            },
        }
        expected_props = {
            "COMPANY_Aircraft_German": ["AirPatrolCompany"],
            "COMPANY_Infantry_German_Elite": ["Veteran"],
            "COMPANY_Infantry_Jaeger_Elite": ["Veteran"],
        }
        corpses = {f"Corpse_INF_Jaeger_Elite_{i}": f"Death_Jaeger_INF{i}.ALO" for i in ("00", "01", "02")}
        self.assertEqual(set(objs), set(expected_arcs) | set(expected_props) | set(corpses))
        for spur in self._SPURS:
            self.assertEqual(
                objs[spur].findtext("EncyclopediaComponent/CompanyReferenceType"),
                "Structure_AmmoDump_German_Brush_Proxy",
                spur,
            )
        for name, want in expected_arcs.items():
            arcs = objs[name].find("SelectComponent/SelectedAbilityFiringArcs")
            self.assertEqual(arcs.attrib, {"network": "client", "overwrite": ""})
            self.assertEqual(self._arc_keys(arcs), want, name)
        for name, want in expected_props.items():
            props = objs[name].find("ObjectStateComponent/DefaultProperties")
            self.assertEqual(props.attrib, {"append": ""})
            self.assertEqual([e.text for e in props.findall("Entry")], want, name)
        for name, asset in corpses.items():
            self.assertEqual(objs[name].findtext("ActorAnimationComponent/AssetName"), asset, name)

    @classmethod
    def _resolve_variant_before_modify(
        cls, stock_objs: dict[str, ET.Element], mod_root: ET.Element
    ) -> dict[str, tuple[list[tuple[str, str]], str]]:
        # Engine resolves Variant= inheritance before applying Modify="" patches.
        def base_state(name: str) -> tuple[list[tuple[str, str]], str]:
            node = stock_objs[name]
            var = node.attrib.get("Variant", "")
            base_arcs, base_ref = base_state(var) if var in stock_objs else ([], "")
            arcs = node.find("SelectComponent/SelectedAbilityFiringArcs")
            ref = node.findtext("EncyclopediaComponent/CompanyReferenceType")
            return (
                cls._arc_keys(arcs) if arcs is not None else base_arcs,
                ref.strip() if ref is not None else base_ref,
            )

        resolved = {name: base_state(name) for name in stock_objs}
        for mod in mod_root.findall("ObjectTypeClass"):
            name = mod.attrib["Name"]
            if name not in resolved:
                continue
            cur_arcs, cur_ref = resolved[name]
            arcs = mod.find("SelectComponent/SelectedAbilityFiringArcs")
            ref = mod.findtext("EncyclopediaComponent/CompanyReferenceType")
            resolved[name] = (
                cls._arc_keys(arcs) if arcs is not None else cur_arcs,
                ref.strip() if ref is not None else cur_ref,
            )
        return resolved

    def test_unit_omissions_variant_before_modify_covers_all_derived_targets(self):
        mod_root = ET.fromstring(stock_fixes.unit_omissions_xml())
        synthetic = {
            "Trench_Spur_AmmoDump_German": ET.fromstring(
                '<ObjectTypeClass Name="Trench_Spur_AmmoDump_German">'
                "<EncyclopediaComponent>"
                "<CompanyReferenceType>Turret_AntiAir_German_Brush_Proxy</CompanyReferenceType>"
                "</EncyclopediaComponent>"
                '<SelectComponent><SelectedAbilityFiringArcs network="client">'
                "<Entry><EffectType>German_Tank_Morale_Bonus_Effect_Generator</EffectType></Entry>"
                "</SelectedAbilityFiringArcs></SelectComponent>"
                "</ObjectTypeClass>"
            ),
            **{
                f"Trench_Spur_AmmoDump_German_0{i}": ET.fromstring(
                    f'<ObjectTypeClass Name="Trench_Spur_AmmoDump_German_0{i}" Variant="Trench_Spur_AmmoDump_German"/>'
                )
                for i in range(1, 6)
            },
            "Turret_AntiAir_British_Brush_Proxy": ET.fromstring(
                '<ObjectTypeClass Name="Turret_AntiAir_British_Brush_Proxy">'
                '<SelectComponent><SelectedAbilityFiringArcs network="client">'
                "<Entry><AbilityType>German_Machinegun_Nest_Attack_Ability</AbilityType></Entry>"
                "</SelectedAbilityFiringArcs></SelectComponent>"
                "</ObjectTypeClass>"
            ),
            "Turret_AntiAir_American_Brush_Proxy": ET.fromstring(
                '<ObjectTypeClass Name="Turret_AntiAir_American_Brush_Proxy" '
                'Variant="Turret_AntiAir_British_Brush_Proxy"/>'
            ),
            "Turret_AntiAir_French_Brush_Proxy": ET.fromstring(
                '<ObjectTypeClass Name="Turret_AntiAir_French_Brush_Proxy" '
                'Variant="Turret_AntiAir_British_Brush_Proxy"/>'
            ),
            "Turret_Mortar_Concrete_Allies": ET.fromstring(
                '<ObjectTypeClass Name="Turret_Mortar_Concrete_Allies">'
                '<SelectComponent><SelectedAbilityFiringArcs network="client">'
                "<Entry><AbilityType>Mortar_British_Heavy_Attack_Ability</AbilityType></Entry>"
                "</SelectedAbilityFiringArcs></SelectComponent>"
                "</ObjectTypeClass>"
            ),
            **{
                name: ET.fromstring(f'<ObjectTypeClass Name="{name}" Variant="Turret_Mortar_Concrete_Allies"/>')
                for name in self._MORTARS_ALLIES[1:]
            },
        }
        mortar_want = [
            ("AbilityType", "Mortar_Concrete_Attack_Ability"),
            ("AbilityType", "Mortar_Min_Range_Dummy_Attack_Ability"),
        ]
        datasets = [synthetic]
        stock_proto = package.WORK / "game/ModTools/src/xml/Objects/Prototype_Test"
        if stock_proto.is_dir():
            datasets.append(
                {
                    obj.attrib["Name"]: obj
                    for xml_path in stock_proto.rglob("*.xml")
                    for obj in ET.parse(xml_path).getroot().findall("ObjectTypeClass")
                    if obj.attrib.get("Name")
                }
            )
        for dataset in datasets:
            resolved = self._resolve_variant_before_modify(dataset, mod_root)
            for spur in self._SPURS:
                self.assertEqual(
                    resolved[spur],
                    ([("EffectType", self._AMMO_AURA)], "Structure_AmmoDump_German_Brush_Proxy"),
                    spur,
                )
            for aa in self._AA_ALLIES:
                self.assertEqual(resolved[aa][0], [("AbilityType", "AA_Turret_Attack_Ability")], aa)
            for mortar in self._MORTARS_ALLIES:
                self.assertEqual(resolved[mortar][0], mortar_want, mortar)

    def test_generated_stock_fixes_pass_game_data_check_xml(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            xml_dir = root / "Data/XML"
            xml_dir.mkdir(parents=True)
            (xml_dir / "V2_TankArmorSupport.xml").write_bytes(stock_fixes.tank_armor_support_xml())
            (xml_dir / "V2_UnitOmissions.xml").write_bytes(stock_fixes.unit_omissions_xml())
            self.assertGreater(game_data.check_xml(root, None), 0)
            stock = package.WORK / "game/ModTools/src"
            if stock.is_dir():
                self.assertGreater(game_data.check_xml(root, stock), 0)
