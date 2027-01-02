"""Tests for player_front binary SOB packaging boundary and unused skirmish passability removal."""

import os
import tempfile
import unittest
from contextlib import ExitStack, contextmanager
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from tools import daily
from tools.maps.mapformat import sob, sob_pack
from tools.maps.tests.test_sob_pack import _synthetic_sob
from tools.twwf import game_data, heavy_return_test, held_ground_test, package, player_front
from tools.twwf.tests import test_package


def _skirmish_kit(stem, ctrl_xml, shared_xml):
    fields_xml = (
        "<Instances>"
        f'<Instance Name="{stem}" Variant="Base_SimpleRTS_Skirmish_Instance">'
        f"<MapFileName>{stem}.ted</MapFileName>"
        f"<ServerObjectFileName>{stem}_ALLIED_CTRL.sob</ServerObjectFileName>"
        f"<ArtServerObjectFileName>{stem}_SHARED.sob</ArtServerObjectFileName>"
        f"<PassabilityFilePrefix>{stem}_SHARED</PassabilityFilePrefix>"
        f"<PreviewLoadingTextureName>{stem}.tga</PreviewLoadingTextureName>"
        "</Instance>"
        "</Instances>"
    ).encode()
    return {
        package.META: (
            b"<GreatWarMods><ModInfo><VersionHigh>0</VersionHigh><VersionLow>4</VersionLow>"
            b"<Description/><ModTypeText>field</ModTypeText></ModInfo></GreatWarMods>"
        ),
        package.ART: b"solo",
        package.CSV: package.english_table({f"TEXT_{stem}": f"V2 | {stem}"}),
        package.FIELDS: fields_xml,
        package.CONFIG: (
            b"<ModConfigs><ModConfig><AdditionalInstancesXMLFiles>"
            b"<Entry>V2_Fields.xml</Entry></AdditionalInstancesXMLFiles></ModConfig></ModConfigs>"
        ),
        f"Data/Art/Maps/{stem}.ted": f"ted:{stem}".encode(),
        f"Data/Art/Textures/SRGB/{stem}.tga": f"tga:{stem}".encode(),
        f"Data/Art/Maps/ServerObjects/{stem}_ALLIED_CTRL.sob": ctrl_xml,
        f"Data/Art/Maps/ServerObjects/{stem}_SHARED.sob": shared_xml,
        f"Data/Art/Maps/Passability/{stem}_SHARED.cpd": f"shared-cpd:{stem}".encode(),
        f"Data/Art/Maps/Passability/{stem}_SHARED.gpd": f"shared-gpd:{stem}".encode(),
        f"Data/Art/Maps/Passability/{stem}_ALLIED_CTRL.cpd": f"unused-cpd:{stem}".encode(),
        f"Data/Art/Maps/Passability/{stem}_ALLIED_CTRL.gpd": f"unused-gpd:{stem}".encode(),
    }


def _write_private(path, data):
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    os.chmod(path.parent, 0o700)
    path.write_bytes(data)
    os.chmod(path, 0o600)


def _sector_layers(folder, leaf, ctrl_xml, shared_xml):
    art = {
        f"Data/Art/Maps/{leaf}.ted": b"sector-ted",
        f"Data/Art/Textures/SRGB/{leaf}.tga": b"sector-tga",
        f"Data/Art/Maps/ServerObjects/{leaf}_CTRL.sob": ctrl_xml,
        f"Data/Art/Maps/ServerObjects/{leaf}_SHARED.sob": shared_xml,
        f"Data/Art/Maps/Passability/{leaf}_SHARED.cpd": b"sector-cpd",
        f"Data/Art/Maps/Passability/{leaf}_SHARED.gpd": b"sector-gpd",
    }
    for key, data in art.items():
        _write_private(folder / Path(key).name, data)
    return art | {f"{package.LUA}TrenchTemplates/{leaf}_TMP_SOUTH_000.lua": b"return {}\n"}


def _pilot_layers(stem, ctrl_xml, shared_xml):
    return {
        f"Data/Art/Maps/{stem}.ted": f"pilot-ted:{stem}".encode(),
        f"Data/Art/Maps/ServerObjects/{stem}_CTRL.sob": ctrl_xml,
        f"Data/Art/Maps/ServerObjects/{stem}_SHARED.sob": shared_xml,
    }


class PlayerFrontPackTest(unittest.TestCase):
    """Verify binary SOB packaging across sectors, pilots, and skirmishes plus unused passability removal."""

    def setUp(self):
        self.ctrl_xml = _synthetic_sob(with_regions=False)
        self.shared_xml = _synthetic_sob(with_regions=True, bit_index=20)
        self.shared_with_village_xml = sob.Objects(Path("SECTOR_SHARED.sob"), self.shared_xml).append_destructibles(
            [{"prop_type": "P_VILLAGE_HOUSE_01", "x": 12.5, "y": -8.25, "z": 3.5, "yaw_deg": 90.0}]
        )
        self.shared_alt_xml = _synthetic_sob(with_regions=True, bit_index=21)
        self.skirmish_sources = [
            _skirmish_kit("V2_WAIST_00", self.ctrl_xml, self.shared_xml),
            _skirmish_kit("V2_BELLICOURT_00", self.ctrl_xml, self.shared_alt_xml),
        ]
        self.pair = package.compose(*self.skirmish_sources, b"skirmish", daily.DESCRIPTION, "6")
        self.order = package.relief_files("HEAD", b"relief")

    def _mock_sector_and_pilots(self, *, on_first_sector=None):
        first_done = False

        def fake_defence(folder, _pins, spec, _size):
            nonlocal first_done
            if first_done:
                return {}
            first_done = True
            layers = _sector_layers(folder, spec["leaf"], self.ctrl_xml, self.shared_with_village_xml)
            if on_first_sector is not None:
                on_first_sector(folder, spec["leaf"])
            return layers

        def fake_advance(folder, _pins, _layout, _src, *, south=None):
            _ = south
            stem = (
                "V2_THIONVILLE_EXT_SLICE2_ALLIED_1916"
                if folder.name == "revised-bezonvaux"
                else "V2_THIONVILLE_EXT_SLICE3_ALLIED_1916"
            )
            return _pilot_layers(stem, self.ctrl_xml, self.shared_alt_xml)

        return fake_defence, fake_advance

    @contextmanager
    def _front_env(self, *, on_first_sector=None, stub_checks=False):
        fake_defence, fake_advance = self._mock_sector_and_pilots(on_first_sector=on_first_sector)
        with ExitStack() as stack:
            rev, _ = stack.enter_context(test_package.daily_workspace())
            stack.enter_context(patch.object(package, "ORDER_REVISION", "HEAD"))
            stack.enter_context(patch("tools.maps.mapformat.defence.baked", side_effect=fake_defence))
            stack.enter_context(patch("tools.maps.mapformat.advance.baked", side_effect=fake_advance))
            if stub_checks:
                stack.enter_context(patch.object(game_data, "check_xml"))
                stack.enter_context(patch.object(game_data, "check_lua"))
                stack.enter_context(patch.object(player_front, "replay"))
            yield rev

    def test_assemble_packs_sectors_pilots_and_skirmishes_and_drops_unused_passability(self):
        sector_info = {}

        def record_sector(folder, leaf):
            sector_info["folder"] = folder
            sector_info["leaf"] = leaf

        with self._front_env(on_first_sector=record_sector) as rev:
            files = player_front.assemble(rev, self.pair, self.order, b"front")

            leaf = sector_info["leaf"]
            folder = sector_info["folder"]
            # Original text SOBs on disk remain completely untouched.
            self.assertEqual((folder / f"{leaf}_CTRL.sob").read_bytes(), self.ctrl_xml)
            self.assertEqual((folder / f"{leaf}_SHARED.sob").read_bytes(), self.shared_with_village_xml)
            # Non-SOB sector art stays pinned as CampaignLayer; SOBs are compact binary bytes in memory.
            self.assertIsInstance(files[f"Data/Art/Maps/{leaf}.ted"], package.CampaignLayer)
            self.assertIsInstance(files[f"Data/Art/Textures/SRGB/{leaf}.tga"], package.CampaignLayer)
            self.assertIsInstance(files[f"Data/Art/Maps/Passability/{leaf}_SHARED.cpd"], package.CampaignLayer)
            self.assertIsInstance(files[f"Data/Art/Maps/Passability/{leaf}_SHARED.gpd"], package.CampaignLayer)

            expected_texts = {
                f"Data/Art/Maps/ServerObjects/{leaf}_CTRL.sob": (self.ctrl_xml, sob_pack.CHUNK_REGION_GRID32),
                f"Data/Art/Maps/ServerObjects/{leaf}_SHARED.sob": (
                    self.shared_with_village_xml,
                    sob_pack.CHUNK_REGION_GRID64,
                ),
                "Data/Art/Maps/ServerObjects/V2_THIONVILLE_EXT_SLICE2_ALLIED_1916_CTRL.sob": (
                    self.ctrl_xml,
                    sob_pack.CHUNK_REGION_GRID32,
                ),
                "Data/Art/Maps/ServerObjects/V2_THIONVILLE_EXT_SLICE2_ALLIED_1916_SHARED.sob": (
                    self.shared_alt_xml,
                    sob_pack.CHUNK_REGION_GRID64,
                ),
                "Data/Art/Maps/ServerObjects/V2_THIONVILLE_EXT_SLICE3_ALLIED_1916_CTRL.sob": (
                    self.ctrl_xml,
                    sob_pack.CHUNK_REGION_GRID32,
                ),
                "Data/Art/Maps/ServerObjects/V2_THIONVILLE_EXT_SLICE3_ALLIED_1916_SHARED.sob": (
                    self.shared_alt_xml,
                    sob_pack.CHUNK_REGION_GRID64,
                ),
                "Data/Art/Maps/ServerObjects/V2_WAIST_00_ALLIED_CTRL.sob": (
                    self.ctrl_xml,
                    sob_pack.CHUNK_REGION_GRID32,
                ),
                "Data/Art/Maps/ServerObjects/V2_WAIST_00_SHARED.sob": (
                    self.shared_xml,
                    sob_pack.CHUNK_REGION_GRID64,
                ),
                "Data/Art/Maps/ServerObjects/V2_BELLICOURT_00_ALLIED_CTRL.sob": (
                    self.ctrl_xml,
                    sob_pack.CHUNK_REGION_GRID32,
                ),
                "Data/Art/Maps/ServerObjects/V2_BELLICOURT_00_SHARED.sob": (
                    self.shared_alt_xml,
                    sob_pack.CHUNK_REGION_GRID64,
                ),
            }
            sob_keys = {k for k in files if k.lower().endswith(".sob")}
            self.assertEqual(sob_keys, expected_texts.keys())
            for key, (raw_xml, grid_id) in expected_texts.items():
                packed = files[key]
                self.assertIsInstance(packed, bytes)
                self.assertTrue(sob_pack.is_binary(packed))
                proof = sob_pack.verify_sob(raw_xml, packed)
                self.assertEqual(proof["grid_chunk_id"], grid_id)
                self.assertEqual(packed, sob_pack.pack_sob(raw_xml, verify=False))
            sector_doc = sob_pack.parse_binary_sob(
                Path(f"{leaf}_SHARED.sob"), files[f"Data/Art/Maps/ServerObjects/{leaf}_SHARED.sob"]
            )
            self.assertEqual(sector_doc["counts"]["P_VILLAGE_HOUSE_01"], 1)

            # All four unused skirmish _ALLIED_CTRL.{cpd,gpd} files are dropped; _SHARED.{cpd,gpd} stay.
            for unused in player_front.UNUSED_SKIRMISH_PASSABILITY:
                self.assertNotIn(unused, files)
            for stem in player_front.SKIRMISH_STEMS:
                for ext in ("cpd", "gpd"):
                    key = f"Data/Art/Maps/Passability/{stem}_SHARED.{ext}"
                    self.assertEqual(files[key], self.pair[key])

    def test_build_seals_and_validates_binary_sobs_and_skirmish_projection(self):
        pins = {package.PAIR_PIN: self.pair, package.ORDER_PIN: self.order}
        projected = []
        with (
            self._front_env(stub_checks=True),
            patch.object(package, "original", side_effect=pins.__getitem__),
            patch.object(package, "front_stock"),
            patch.object(package, "bombers_stock"),
            patch.object(package, "intel_stock"),
            patch.object(package, "railheads_stock"),
            patch.object(package, "rain_stock"),
            patch.object(package, "check_ai_entry_stock"),
            patch.object(package, "_campaign_entry"),
        ):
            instances = package.WORK / "game/ModTools/src/xml/Instances.xml"
            instances.parent.mkdir(parents=True, exist_ok=True)
            instances.write_bytes(b"<Instances/>")
            art = daily.trial_tile(front=True)
            with patch.object(package, "UPKEEP_INSTANCES", package.digest(instances.read_bytes())):
                rel_path, digest = player_front.build(art, lambda root: projected.append(package.readback(root)))
            archive = package.WORK / rel_path
            self.assertEqual(package.digest(archive.read_bytes()), digest)
            self.assertEqual(projected, [self.pair | {package.ART: art}])
            with ZipFile(archive) as zf:
                names = set(zf.namelist())
                for unused in player_front.UNUSED_SKIRMISH_PASSABILITY:
                    self.assertNotIn("V2/" + unused, names)
                sob_members = [n for n in names if n.startswith("V2/") and n.lower().endswith(".sob")]
                self.assertEqual(len(sob_members), 10)
                for member in sob_members:
                    raw = zf.read(member)
                    self.assertTrue(sob_pack.is_binary(raw))
                    sob_pack.parse_binary_sob(member, raw)

    def test_validate_and_check_player_reject_unpacked_tampered_or_stray_files(self):
        with self._front_env(stub_checks=True) as rev:
            files = player_front.assemble(rev, self.pair, self.order, b"front")
            with tempfile.TemporaryDirectory(dir=package.WORK) as tmp:
                root = Path(tmp).resolve() / "V2"
                package.stage(root, files)
                seen_pairs = []
                player_front.validate(root, self.pair, None, lambda p: seen_pairs.append(package.readback(p)))
                self.assertEqual(seen_pairs, [self.pair | {package.ART: b"front"}])

                # Plain-text SOB sneaking into extracted tree is rejected by check_player and validate.
                pilot_sob = root / "Data/Art/Maps/ServerObjects/V2_THIONVILLE_EXT_SLICE2_ALLIED_1916_CTRL.sob"
                orig_pilot = pilot_sob.read_bytes()
                pilot_sob.write_bytes(self.ctrl_xml)
                with self.assertRaises(ValueError):
                    player_front.check_player(player_front.campaign_files(root, self.pair))
                with self.assertRaises(ValueError):
                    player_front.validate(root, self.pair, None, lambda _: None)

                # Corrupt binary SOB is rejected.
                pilot_sob.write_bytes(orig_pilot[:-1] + bytes([orig_pilot[-1] ^ 0xFF]))
                with self.assertRaises(ValueError):
                    player_front.validate(root, self.pair, None, lambda _: None)
                pilot_sob.write_bytes(orig_pilot)

                # Valid binary SOB that disagrees with the signed skirmish text in pair is rejected.
                skirm_sob = root / "Data/Art/Maps/ServerObjects/V2_WAIST_00_SHARED.sob"
                orig_skirm = skirm_sob.read_bytes()
                skirm_sob.write_bytes(sob_pack.pack_sob(self.shared_alt_xml, verify=False))
                with self.assertRaises(ValueError):
                    player_front.validate(root, self.pair, None, lambda _: None)
                skirm_sob.unlink()
                with self.assertRaises(ValueError):
                    player_front.validate(root, self.pair, None, lambda _: None)
                skirm_sob.write_bytes(orig_skirm)

                # Stray unused skirmish _ALLIED_CTRL.{cpd,gpd} (including case variant) is rejected.
                for stray_rel in (
                    "Data/Art/Maps/Passability/V2_BELLICOURT_00_ALLIED_CTRL.cpd",
                    "Data/Art/Maps/Passability/v2_waist_00_allied_ctrl.GPD",
                ):
                    stray = root / stray_rel
                    stray.write_bytes(b"stray")
                    with self.subTest(stray=stray_rel), self.assertRaises(ValueError):
                        player_front.validate(root, self.pair, None, lambda _: None)
                    stray.unlink()

                # Tampered skirmish _SHARED.cpd flows straight from extraction into validate_pair (not pair).
                shared_cpd = root / "Data/Art/Maps/Passability/V2_WAIST_00_SHARED.cpd"
                orig_cpd = shared_cpd.read_bytes()
                shared_cpd.write_bytes(b"tampered-cpd")
                captured = []
                player_front.validate(root, self.pair, None, lambda p: captured.append(package.readback(p)))
                self.assertEqual(captured[0]["Data/Art/Maps/Passability/V2_WAIST_00_SHARED.cpd"], b"tampered-cpd")
                shared_cpd.write_bytes(orig_cpd)

                # Missing skirmish _SHARED.gpd fails check_player.
                shared_gpd = root / "Data/Art/Maps/Passability/V2_BELLICOURT_00_SHARED.gpd"
                orig_gpd = shared_gpd.read_bytes()
                shared_gpd.unlink()
                with self.assertRaises(ValueError):
                    player_front.validate(root, self.pair, None, lambda _: None)
                shared_gpd.write_bytes(orig_gpd)

    def test_pack_sobs_rejects_prepacked_binary_sector_drift_and_wrong_passability_prefix(self):
        # Pre-packed binary SOB cannot enter _pack_sobs without signed text.
        prepacked = sob_pack.pack_sob(self.ctrl_xml, verify=False)
        with self.assertRaises(ValueError):
            player_front._pack_sobs({"Data/Art/Maps/ServerObjects/V2_SAMPLE_CTRL.sob": prepacked})

        # Sector SOB drifting on disk between defence.baked and _pack_sobs fails reopen.member pin check.
        def tamper_after_bake(folder, leaf):
            (folder / f"{leaf}_CTRL.sob").write_bytes(self.shared_xml)

        with (
            self._front_env(on_first_sector=tamper_after_bake) as rev,
            self.assertRaisesRegex(ValueError, "sample drift"),
        ):
            player_front.assemble(rev, self.pair, self.order, b"front")

        # If V2_Fields.xml points PassabilityFilePrefix to _ALLIED_CTRL, refusing to drop it fails closed.
        bad_pair = dict(self.pair)
        bad_pair[package.FIELDS] = self.pair[package.FIELDS].replace(
            b"<PassabilityFilePrefix>V2_WAIST_00_SHARED</PassabilityFilePrefix>",
            b"<PassabilityFilePrefix>V2_WAIST_00_ALLIED_CTRL</PassabilityFilePrefix>",
            1,
        )
        self.assertNotEqual(bad_pair[package.FIELDS], self.pair[package.FIELDS])
        with self.assertRaises(ValueError):
            player_front._drop_unused_skirmish_passability(bad_pair)

    def test_held_ground_and_heavy_return_inherit_binary_sobs_and_dropped_passability(self):
        for name in ("hg", "hr"):
            with (
                self.subTest(kit=name),
                self._front_env(stub_checks=True) as rev,
                patch.object(held_ground_test, "replay"),
            ):
                bundle = (
                    held_ground_test.payload(rev, self.pair, self.order, b"front")
                    if name == "hg"
                    else heavy_return_test.payload(rev, self.pair, self.order, b"front")
                )
                for unused in player_front.UNUSED_SKIRMISH_PASSABILITY:
                    self.assertNotIn(unused, bundle)
                sob_keys = [k for k in bundle if k.lower().endswith(".sob")]
                self.assertEqual(len(sob_keys), 10)
                for key in sob_keys:
                    self.assertTrue(sob_pack.is_binary(bundle[key]))
                root = package.WORK / f"ext-{name}"
                package.stage(root, bundle)
                if name == "hg":
                    held_ground_test._exercise(root, None, self.pair)
                else:
                    heavy_return_test._verify_extracted(rev, root, None, self.pair, heavy_return_test.HARDECOURT)


if __name__ == "__main__":
    unittest.main()
