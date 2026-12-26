"""Offline unit tests for opt-in presentation media packaging (Tiers 2-5)."""

from __future__ import annotations

import hashlib
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest import mock

from tools.twwf import game_data, march, pilot, presentation
from tools.twwf import package as pkg

SAMPLE_MARCH_XML = b"""<?xml version="1.0" encoding="utf-8"?>
<Instances>
  <Instance Name="CAMPAIGN_STRATEGIC_ALLIES_01" Modify="">
    <LuaMapScriptName>lua\\MapScripts\\V2_Bread.lua</LuaMapScriptName>
  </Instance>
  <Instance Name="CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01" Modify="">
    <LuaMapScriptName>lua\\MapScripts\\V2_MarchLaunch.lua</LuaMapScriptName>
  </Instance>
</Instances>
"""

SAMPLE_CONFIG_XML = b"""<?xml version="1.0" encoding="utf-8"?>
<ModConfigs>
  <ModConfig>
    <AdditionalInstancesXMLFiles>
      <Entry>V2_March.xml</Entry>
    </AdditionalInstancesXMLFiles>
    <AdditionalGameObjectXMLFiles>
      <Entry>V2_Bread.xml</Entry>
    </AdditionalGameObjectXMLFiles>
  </ModConfig>
</ModConfigs>
"""


def _make_manifest(items: dict[str, bytes]) -> bytes:
    lines = ["mod_path,bytes,sha256"]
    for mod_path, blob in sorted(items.items()):
        lines.append(f"{mod_path},{len(blob)},{hashlib.sha256(blob).hexdigest()}")
    return ("\n".join(lines) + "\n").encode("utf-8")


def _stage_media(root: Path, items: dict[str, bytes]) -> None:
    for mod_path, blob in items.items():
        dst = root / mod_path
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(blob)


class PresentationTests(unittest.TestCase):
    """Verify opt-in media staging, single-Modify XML composition, and negative controls."""

    def test_noop_when_media_dir_is_none(self) -> None:
        """Ordinary builds remain byte-identical when media_dir is omitted."""
        files = {march.CAMPAIGN: SAMPLE_MARCH_XML, pkg.CONFIG: SAMPLE_CONFIG_XML}
        before = files.copy()
        presentation.attach("deadbeef", files, None)
        self.assertEqual(files, before)

    def test_compose_march_xml_keeps_single_modify_per_seat(self) -> None:
        """Strategic load fields compose into existing single Modify elements."""
        updated = presentation.compose_march_xml(SAMPLE_MARCH_XML)
        root = ET.fromstring(updated)
        for seat in (march.ALLIES, pilot.GERMAN):
            nodes = root.findall(f"Instance[@Name='{seat}']")
            self.assertEqual(len(nodes), 1)
            self.assertIn("Modify", nodes[0].attrib)
            self.assertIsNone(nodes[0].find("IntroMovieName"))
            self.assertTrue(nodes[0].findtext("BattleLoadStrategicImageName"))
            self.assertEqual(nodes[0].findtext("BattleLoadStrategicDateTextID"), "TEXT_V2_CAMPAIGN_LOAD_DATE_1916")

    def test_load_verified_media_accepts_exact_match(self) -> None:
        """Exact safe paths, byte sizes, and SHA-256 digests load cleanly."""
        payload = {
            "Data/Audio/Music/V2_Menu_Desperation.wav": b"wav-bytes",
            "Data/Art/Textures/V2_Load_Allies_1916.jpg": b"jpg-bytes",
        }
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            _stage_media(root, payload)
            loaded = presentation.load_verified_media(root, _make_manifest(payload))
            self.assertEqual(loaded, payload)

    def test_rejects_hash_mismatch_size_mismatch_extras_and_symlinks(self) -> None:
        """Reject tampered hashes, wrong sizes, undeclared extra files, and symlinks."""
        payload = {"Data/Audio/Music/V2_Menu_Desperation.wav": b"wav-bytes"}
        manifest = _make_manifest(payload)

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            _stage_media(root, {"Data/Audio/Music/V2_Menu_Desperation.wav": b"tampered!"})
            with self.assertRaises(ValueError):
                presentation.load_verified_media(root, manifest)

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            _stage_media(root, {"Data/Audio/Music/V2_Menu_Desperation.wav": b"short"})
            with self.assertRaises(ValueError):
                presentation.load_verified_media(root, manifest)

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            _stage_media(
                root,
                {
                    "Data/Audio/Music/V2_Menu_Desperation.wav": b"wav-bytes",
                    "Data/Audio/Music/undeclared.wav": b"extra",
                },
            )
            with self.assertRaises(ValueError):
                presentation.load_verified_media(root, manifest)

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            real = root / "real.wav"
            real.write_bytes(b"wav-bytes")
            link = root / "Data/Audio/Music/V2_Menu_Desperation.wav"
            link.parent.mkdir(parents=True)
            link.symlink_to(real)
            with self.assertRaises(ValueError):
                presentation.load_verified_media(root, manifest)

    def test_rejects_unsafe_manifest_paths(self) -> None:
        """Reject path traversal and paths outside allowed media prefixes."""
        digest = hashlib.sha256(b"x").hexdigest()
        for bad in (
            f"mod_path,bytes,sha256\nData/Art/Textures/../escape.jpg,1,{digest}\n",
            f"mod_path,bytes,sha256\nData/Art/Movies/V2_Campaign_Intro.mp4,1,{digest}\n",
            f"mod_path,bytes,sha256\nData/XML/V2_Bad.xml,1,{digest}\n",
            f"mod_path,bytes,sha256\n/Data/Art/Textures/abs.jpg,1,{digest}\n",
        ):
            with self.assertRaises(ValueError):
                presentation.parse_ship_manifest(bad.encode("utf-8"))

    def test_attach_end_to_end_with_mocked_snapshot(self) -> None:
        """End-to-end attach updates V2_March.xml, ModConfig.xml, V2.csv, CREDITS.md, and media."""
        media = {"Data/Audio/Music/V2_Menu_Desperation.wav": b"wav-bytes"}
        repo_blobs = {
            presentation.MANIFEST_CSV: _make_manifest(media),
            presentation.CREDITS: b"# Credits\n",
            presentation.TEXT_TSV: b"TEXT_V2_LOAD_HINT_01\tDeep Front\n",
            "mod/" + presentation.INTRO_XML: b"<ObjectTypeList/>",
            "mod/" + presentation.LOADING_XML: b"<GameConstants/>",
        }
        files = {
            march.CAMPAIGN: SAMPLE_MARCH_XML,
            pkg.CONFIG: SAMPLE_CONFIG_XML,
            pkg.CSV: pkg.english_table({"TEXT_EXISTING": "Existing"}),
        }
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            _stage_media(root, media)
            with mock.patch.object(pkg, "snapshot", return_value=repo_blobs):
                presentation.attach("rev123", files, root)
        self.assertIn("CREDITS.md", files)
        self.assertIn("Data/Audio/Music/V2_Menu_Desperation.wav", files)
        self.assertIn(presentation.MUSIC_XML, files)
        music_root = ET.fromstring(files[presentation.MUSIC_XML])
        self.assertIsNotNone(music_root.find("MusicEvent[@Name='Music_Main_Menu']"))
        cfg = ET.fromstring(files[pkg.CONFIG])
        objs = [e.text for e in cfg.findall("ModConfig/AdditionalGameObjectXMLFiles/Entry")]
        self.assertEqual(objs, ["V2_Bread.xml", "V2_Intro.xml"])
        self.assertEqual(len(cfg.findall("ModConfig/AdditionalMusicEventXMLFiles")), 1)
        rows = {r[0]: r[3] for r in pkg.rows(files)[1:]}
        self.assertEqual(rows["TEXT_V2_LOAD_HINT_01"], "Deep Front")
        with tempfile.TemporaryDirectory() as ext_tmp:
            ext_root = Path(ext_tmp) / "extracted"
            pkg.stage(ext_root, files)
            presentation.validate_extracted(ext_root, repo_blobs[presentation.MANIFEST_CSV])

    def test_loading_screens_preserve_all_stock_entries_and_skip_quotes(self) -> None:
        """V2_LoadingScreens.xml must keep all 16 active stock tips first and leave InspirationalQuoteImages intact."""
        root = ET.parse(Path("mod/Data/XML/V2_LoadingScreens.xml")).getroot()
        self.assertIsNone(root.find(".//InspirationalQuoteImages"))
        entries = [
            ((e.findtext("TextID") or "").strip(), (e.findtext("ImageName") or "").strip())
            for e in root.findall(".//LoadingScreenHintTextIDs/Entry")
        ]
        stock_tips = [
            ("TEXT_LOADING_SCREEN_HINT_00", "LoadScreen_Strategic_00.tga"),
            *((f"TEXT_LOADING_SCREEN_HINT_{i:02d}", f"LoadScreen_Strategic_{i:02d}.jpg") for i in range(1, 16)),
        ]
        self.assertEqual(entries[: len(stock_tips)], stock_tips)
        self.assertEqual(len(entries), len(stock_tips) + 10)
        # Cross-check against live stock GameConstants.xml when present in local workspace
        stock_gc = Path("work/game/ModTools/src/xml/GameConstants.xml")
        if stock_gc.is_file():
            sroot = ET.parse(stock_gc).getroot()
            live_stock = [
                ((e.findtext("TextID") or "").strip(), (e.findtext("ImageName") or "").strip())
                for e in sroot.findall(".//LoadingScreenHintTextIDs/Entry")
            ]
            self.assertEqual(entries[: len(live_stock)], live_stock)

    def test_music_xml_preserves_all_stock_playlists_and_timing(self) -> None:
        """Generated V2_Music.xml keeps every stock track, gap, and shuffle except Main Menu."""
        music_bytes = presentation.build_music_xml()
        root = ET.fromstring(music_bytes)
        events = {ev.attrib["Name"]: ev for ev in root.findall("MusicEvent")}

        stock_strat = list(presentation.STOCK_STRATEGIC_LEAD + presentation.STOCK_PRE_BATTLE)
        stock_pre = list(presentation.STOCK_PRE_BATTLE)
        stock_battle = list(presentation.STOCK_BATTLE)
        self.assertEqual((len(stock_strat), len(stock_pre), len(stock_battle)), (15, 11, 7))
        expected_prefixes = {
            "Music_Strategic_Map_Theme": stock_strat,
            "Music_Tactical_Pre_Battle_Theme": stock_pre,
            "Music_Faction_01_Pre_Battle": stock_pre,
            "Music_Faction_02_Pre_Battle": stock_pre,
            "Music_Faction_01_Battle": stock_battle,
            "Music_Faction_02_Battle": stock_battle,
        }
        for name, base_tracks in expected_prefixes.items():
            ev = events[name]
            tracks = [(e.text or "").strip() for e in ev.findall("PlayList/list_entry")]
            self.assertEqual(tracks[: len(base_tracks)], base_tracks, f"missing stock track(s) in {name}")
            self.assertGreater(len(tracks), len(base_tracks), f"no V2 track appended to {name}")
            for untouched in ("GapDelayMinSeconds", "GapDelayMaxSeconds", "RandomizePlayList"):
                self.assertIsNone(ev.find(untouched), f"{name} must preserve stock {untouched}")

        menu_tracks = [(e.text or "").strip() for e in events["Music_Main_Menu"].findall("PlayList/list_entry")]
        self.assertEqual(menu_tracks, ["V2_Menu_Desperation.wav"])

        with tempfile.TemporaryDirectory() as tmp:
            mod_root = Path(tmp)
            xml_dst = mod_root / presentation.MUSIC_XML
            xml_dst.parent.mkdir(parents=True)
            xml_dst.write_bytes(music_bytes)
            game_data.check_xml(mod_root, None)

        stock_music = Path("work/game/ModTools/src/xml/Audio/MusicEvents.xml")
        if stock_music.is_file():
            sroot = ET.parse(stock_music).getroot()
            for sev in sroot.findall(".//MusicEvent"):
                name = sev.attrib.get("Name", "")
                if name in expected_prefixes:
                    live_base = [(e.text or "").strip() for e in sev.findall(".//PlayList/list_entry")]
                    got = [(e.text or "").strip() for e in events[name].findall("PlayList/list_entry")]
                    self.assertEqual(got[: len(live_base)], live_base)


if __name__ == "__main__":
    unittest.main()
