"""Offline unit tests for opt-in presentation media packaging (Tiers 2-5)."""

from __future__ import annotations

import hashlib
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest import mock

from PIL import Image

from tools import daily
from tools.twwf import build_assets, game_data, march, pilot, player_front, player_mod_settings, presentation
from tools.twwf import package as pkg
from tools.twwf.tests import test_package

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


MINIMAL_CONFIG_XML = b"""<?xml version="1.0" encoding="utf-8"?>
<ModConfigs>
  <ModConfig>
    <AdditionalInstancesXMLFiles>
      <Entry>V2_March.xml</Entry>
    </AdditionalInstancesXMLFiles>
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


def _sample_repo_blobs(media: dict[str, bytes]) -> dict[str, bytes]:
    return {
        presentation.MANIFEST_CSV: _make_manifest(media),
        presentation.CREDITS: b"# Credits\n",
        presentation.TEXT_TSV: b"TEXT_V2_LOAD_HINT_01\tDeep Front\n",
        "mod/" + presentation.INTRO_XML: b"<ObjectTypeList/>",
        "mod/" + presentation.LOADING_XML: b"<GameConstants/>",
    }


def _sample_files(
    *,
    config: bytes = SAMPLE_CONFIG_XML,
    texts: dict[str, str] | None = None,
    extra: dict[str, bytes] | None = None,
) -> dict[str, bytes]:
    result = {
        march.CAMPAIGN: SAMPLE_MARCH_XML,
        pkg.CONFIG: config,
        pkg.CSV: pkg.english_table(texts or {"TEXT_EXISTING": "Existing"}),
    }
    if extra:
        result.update(extra)
    return result


def _attach_with_snapshot(
    files: dict[str, bytes],
    media: dict[str, bytes],
    repo_blobs: dict[str, bytes],
    rev: str = "rev123",
) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        _stage_media(root, media)
        with mock.patch.object(pkg, "snapshot", return_value=repo_blobs):
            presentation.attach(rev, files, root)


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
        repo_blobs = _sample_repo_blobs(media)
        files = _sample_files()
        _attach_with_snapshot(files, media, repo_blobs)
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

    def test_attach_rejects_basename_collision_and_leaves_files_unmutated_on_error(self) -> None:
        """Case-insensitive basename collisions and late XML/CSV errors leave files untouched."""
        media = {"Data/Audio/Music/V2_Menu_Desperation.wav": b"wav-bytes"}
        repo_blobs = _sample_repo_blobs(media)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            _stage_media(root, media)

            colliding = _sample_files(extra={"Data/Other/v2_menu_desperation.WAV": b"other"})
            before_col = colliding.copy()
            with mock.patch.object(pkg, "snapshot", return_value=repo_blobs), self.assertRaises(ValueError):
                presentation.attach("rev123", colliding, root)
            self.assertEqual(colliding, before_col)

            dup_text = _sample_files(texts={"TEXT_V2_LOAD_HINT_01": "Already Present"})
            before_dup = dup_text.copy()
            with mock.patch.object(pkg, "snapshot", return_value=repo_blobs), self.assertRaises(ValueError):
                presentation.attach("rev123", dup_text, root)
            self.assertEqual(dup_text, before_dup)

    def test_validate_extracted_requires_presentation_xmls_and_modconfig_bindings(self) -> None:
        """validate_extracted must reject missing presentation XMLs or missing ModConfig entries."""
        media = {"Data/Audio/Music/V2_Menu_Desperation.wav": b"wav-bytes"}
        repo_blobs = _sample_repo_blobs(media)
        manifest = repo_blobs[presentation.MANIFEST_CSV]
        files = _sample_files()
        _attach_with_snapshot(files, media, repo_blobs)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            ext_root = root / "extracted"
            pkg.stage(ext_root, files)
            presentation.validate_extracted(ext_root, manifest)

            (ext_root / presentation.INTRO_XML).unlink()
            with self.assertRaises(ValueError):
                presentation.validate_extracted(ext_root, manifest)

            unbound_root = root / "extracted_unbound"
            pkg.stage(unbound_root, {**files, pkg.CONFIG: SAMPLE_CONFIG_XML})
            with self.assertRaises(ValueError):
                presentation.validate_extracted(unbound_root, manifest)

            # Duplicate ModConfig group fails single-group verification.
            dup_cfg = ET.fromstring(files[pkg.CONFIG])
            mod_cfg = dup_cfg.find("ModConfig")
            assert mod_cfg is not None
            extra_grp = ET.SubElement(mod_cfg, "AdditionalMusicEventXMLFiles")
            ET.SubElement(extra_grp, "Entry").text = "V2_Music.xml"
            dup_root = root / "extracted_dup_group"
            pkg.stage(dup_root, {**files, pkg.CONFIG: pkg.xml_bytes(dup_cfg)})
            with self.assertRaises(ValueError):
                presentation.validate_extracted(dup_root, manifest)

            # Symlinked V2_March.xml or ModConfig.xml fails _require_no_symlinks verification.
            for rel in (march.CAMPAIGN, pkg.CONFIG):
                sym_root = root / f"extracted_sym_{Path(rel).stem}"
                pkg.stage(sym_root, files)
                target = sym_root / rel
                real_copy = root / f"real_{Path(rel).name}"
                real_copy.write_bytes(target.read_bytes())
                target.unlink()
                target.symlink_to(real_copy)
                with self.assertRaises(ValueError):
                    presentation.validate_extracted(sym_root, manifest)

    def test_real_committed_files_attach_and_check_xml(self) -> None:
        """Real committed SHIP_MANIFEST.csv, XMLs, TSV, and CREDITS.md attach and pass game_data.check_xml."""
        ship_raw = Path(presentation.MANIFEST_CSV).read_bytes()
        self.assertNotIn(b"\r\n", ship_raw, "SHIP_MANIFEST.csv must use LF line endings")
        ship_entries = presentation.parse_ship_manifest(ship_raw)

        intro_bytes = Path("mod/" + presentation.INTRO_XML).read_bytes()
        loading_bytes = Path("mod/" + presentation.LOADING_XML).read_bytes()
        music_bytes = presentation.build_music_xml()

        referenced_names = {img for _, img, _ in presentation.STRATEGIC_SEATS}
        for elem in ET.fromstring(intro_bytes).findall(".//GUIImageName"):
            referenced_names.add((elem.text or "").strip())
        for elem in ET.fromstring(loading_bytes).findall(".//LoadingScreenHintTextIDs/Entry/ImageName"):
            name = (elem.text or "").strip()
            if name.startswith("V2_"):
                referenced_names.add(name)
        for elem in ET.fromstring(music_bytes).findall(".//PlayList/list_entry"):
            name = (elem.text or "").strip()
            if name.startswith("V2_"):
                referenced_names.add(name)
        ship_names = {Path(p).name for p in ship_entries}
        self.assertEqual(referenced_names, ship_names)

        # Attach real committed XMLs/TSV/CREDITS with synthetic payloads for the exact 19 real paths.
        synth_media = {p: f"payload:{p}".encode() for p in sorted(ship_entries)}
        synth_manifest = _make_manifest(synth_media)
        repo_blobs = {
            presentation.MANIFEST_CSV: synth_manifest,
            presentation.CREDITS: Path(presentation.CREDITS).read_bytes(),
            presentation.TEXT_TSV: Path(presentation.TEXT_TSV).read_bytes(),
            "mod/" + presentation.INTRO_XML: intro_bytes,
            "mod/" + presentation.LOADING_XML: loading_bytes,
        }
        files = {
            march.CAMPAIGN: SAMPLE_MARCH_XML,
            pkg.CONFIG: MINIMAL_CONFIG_XML,
            pkg.CSV: pkg.english_table({"TEXT_EXISTING": "Existing"}),
            "Data/luaversions/current/lua/MapScripts/V2_Bread.lua": b"-- stub\n",
            "Data/luaversions/current/lua/MapScripts/V2_MarchLaunch.lua": b"-- stub\n",
        }
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            _stage_media(root, synth_media)
            with mock.patch.object(pkg, "snapshot", return_value=repo_blobs):
                presentation.attach("rev-real", files, root)
            ext_root = root / "extracted"
            pkg.stage(ext_root, files)
            presentation.validate_extracted(ext_root, synth_manifest)
            game_data.check_xml(ext_root, None)
            stock_src = Path("work/game/ModTools/src")
            if (stock_src / "xml/GameConstants.xml").is_file():
                game_data.check_xml(ext_root, stock_src)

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

    def test_daily_cli_routes_presentation_media_opt_in(self) -> None:
        """tools.daily forwards --presentation-media only on --integrated and defaults to None."""
        media_path = Path("/abs/private/media")
        with mock.patch.object(player_front, "build") as build_mock:
            daily.main(["--integrated"])
            self.assertIsNone(build_mock.call_args.kwargs["media_dir"])
            daily.main(["--integrated", "--presentation-media", str(media_path)])
            self.assertEqual(build_mock.call_args.kwargs["media_dir"], media_path)

        for bad_argv in (
            ["--presentation-media", str(media_path)],
            ["--trial", "--presentation-media", str(media_path)],
            ["--relief", "--presentation-media", str(media_path)],
        ):
            with self.assertRaises(SystemExit) as exc:
                daily.main(bad_argv)
            self.assertEqual(exc.exception.code, 2)

    def test_presentation_tsv_tone_and_length_bounds(self) -> None:
        """Committed V2_Presentation.tsv fits fallback_labels bounds and keeps approved tone."""
        labels = pkg.fallback_labels(Path(presentation.TEXT_TSV).read_bytes())
        for key in ("TEXT_V2_CAMPAIGN_LOAD_DESC_CENTRAL_1916", "TEXT_V2_INTRO_F2_1916_DESC"):
            self.assertIn("The French are hard pressed at Verdun", labels[key])
            self.assertNotIn("bleeding", labels[key].lower())

    def test_player_front_assemble_and_validate_with_presentation_media(self) -> None:
        """player_front.assemble and player_front.validate compose and verify Tiers 2-5 media."""
        ship_entries = presentation.parse_ship_manifest(Path(presentation.MANIFEST_CSV).read_bytes())
        synth_media = {p: f"media:{p}".encode() for p in sorted(ship_entries)}
        synth_manifest = _make_manifest(synth_media)
        real_snapshot = pkg.snapshot

        def _snap_with_synth_manifest(rev, paths):
            result = real_snapshot(rev, paths)
            if presentation.MANIFEST_CSV in result:
                result[presentation.MANIFEST_CSV] = synth_manifest
            return result

        helper = test_package.CombinedTrialTest()
        helper.setUp()
        self.addCleanup(helper.tearDown)
        with (
            tempfile.TemporaryDirectory() as tmp,
            test_package.daily_workspace() as (rev, _),
            mock.patch.object(pkg, "ORDER_REVISION", "HEAD"),
            mock.patch.object(pkg, "_personalities", return_value=helper._FRONT_PERS),
            mock.patch("tools.maps.mapformat.advance.baked", return_value={}),
            mock.patch("tools.maps.mapformat.defence.baked", return_value={}),
            mock.patch.object(pkg, "snapshot", side_effect=_snap_with_synth_manifest),
        ):
            media_root = Path(tmp) / "media"
            _stage_media(media_root, synth_media)
            plain = player_front.assemble(rev, helper.pair, helper.order, b"front")
            for legal_name in player_front.LEGAL_FILES:
                self.assertIn(legal_name, plain)
            self.assertNotIn(presentation.INTRO_XML, plain)

            with_media = player_front.assemble(rev, helper.pair, helper.order, b"front", media_dir=media_root)
            for legal_name in player_front.LEGAL_FILES:
                self.assertIn(legal_name, with_media)
            for mod_path in synth_media:
                self.assertIn(mod_path, with_media)
            march_root = ET.fromstring(with_media[march.CAMPAIGN])
            for seat, img_name, _ in presentation.STRATEGIC_SEATS:
                (inst,) = march_root.findall(f"Instance[@Name='{seat}']")
                self.assertTrue(inst.findtext("LuaMapScriptName"))
                self.assertEqual(
                    inst.findtext("LuaVictoryConditionsScriptName"),
                    player_mod_settings.STRAT_RELAY_SCRIPT,
                )
                self.assertEqual(inst.findtext("BattleLoadStrategicImageName"), img_name)
                self.assertIsNone(inst.find("IntroMovieName"))
            rows = {r[0]: r[3] for r in pkg.rows(with_media)[1:]}
            self.assertIn("TEXT_V2_CREDITS_HEADER", rows)
            self.assertIn("TEXT_V2_INTRO_F1_1916_TITLE", rows)
            self.assertIn("The French are hard pressed at Verdun", rows["TEXT_V2_INTRO_F2_1916_DESC"])

            ext_root = Path(tmp) / "extracted"
            pkg.stage(ext_root, with_media)
            with (
                mock.patch.object(game_data, "check_lua"),
                mock.patch.object(player_front, "replay"),
            ):
                pair_checked: list[Path] = []
                player_front.validate(ext_root, helper.pair, None, pair_checked.append, manifest_raw=synth_manifest)
                self.assertEqual(len(pair_checked), 1)

                # Tampering a staged media file fails player_front.validate when manifest_raw is set,
                # while manifest_raw=None skips presentation verification.
                first_media = sorted(synth_media)[0]
                (ext_root / first_media).write_bytes(b"corrupted-after-stage")
                with self.assertRaises(ValueError):
                    player_front.validate(ext_root, helper.pair, None, lambda _root: None, manifest_raw=synth_manifest)
                player_front.validate(ext_root, helper.pair, None, lambda _root: None, manifest_raw=None)

    def test_player_front_build_checks_credits_and_wires_manifest_raw(self) -> None:
        """player_front.build requires clean CREDITS.md and forwards manifest_raw into validate."""
        manifest_bytes = b"mod_path,bytes,sha256\nData/Audio/Music/V2_Menu_Desperation.wav,1," + b"a" * 64 + b"\n"
        media_dir = Path("/abs/private/media")

        with tempfile.TemporaryDirectory() as tmp:
            work_dir = Path(tmp) / "work"
            work_dir.mkdir(mode=0o700)
            captured_seal_callbacks: list[object] = []

            def _fake_seal(_bundle, _out, _name, validator, _prefix):
                captured_seal_callbacks.append(validator)
                return Path(tmp) / "out.zip"

            with (
                mock.patch.object(pkg, "ROOT", Path.cwd()),
                mock.patch.object(pkg, "WORK", work_dir),
                mock.patch.object(pkg, "revision", return_value="abc123def456") as rev_mock,
                mock.patch.object(player_front, "checked_stock", return_value=Path("/stock")),
                mock.patch.object(pkg, "original", side_effect=[{"pair": b"1"}, {"order": b"2"}]),
                mock.patch.object(player_front, "assemble", return_value={"f": b"x"}) as asm_mock,
                mock.patch.object(pkg, "snapshot", return_value={presentation.MANIFEST_CSV: manifest_bytes}),
                mock.patch.object(pkg, "payload", return_value={"f": b"x"}),
                mock.patch.object(pkg, "_manifest", return_value={"f": b"x"}),
                mock.patch.object(pkg, "_seal", side_effect=_fake_seal),
                mock.patch.object(player_front, "validate") as val_mock,
            ):
                player_front.build(b"art", lambda _r: None, media_dir=media_dir)
                rev_mock.assert_called_once_with(
                    player_front.GUIDE,
                    extra=tuple(sorted(player_front.LEGAL_FILES.values())),
                )
                self.assertEqual(asm_mock.call_args.kwargs["media_dir"], media_dir)
                captured_seal_callbacks[0](Path("/extracted"))
                self.assertEqual(val_mock.call_args.kwargs["manifest_raw"], manifest_bytes)

            # Uncommitted CREDITS.md is rejected by pkg.revision when extra=(presentation.CREDITS,).
            def _dirty_credits(*args):
                if args[0] == "status":
                    return b" M CREDITS.md\n" if presentation.CREDITS in args else b""
                if args[0] == "rev-parse":
                    return b"abc123def456\n"
                return b""

            with mock.patch.object(pkg, "WORK", work_dir), mock.patch.object(pkg, "git", side_effect=_dirty_credits):
                self.assertEqual(pkg.revision(player_front.GUIDE), "abc123def456")
                with self.assertRaises(ValueError):
                    pkg.revision(player_front.GUIDE, extra=(presentation.CREDITS,))


class BuildAssetsTests(unittest.TestCase):
    """Offline tests for MEDIA_MANIFEST.csv SHA-256 verification and asset building."""

    def test_specs_match_media_and_ship_manifests(self) -> None:
        """Every build_assets input/output matches committed MEDIA_MANIFEST.csv and SHIP_MANIFEST.csv."""
        media_pins = build_assets.load_media_manifest()
        spec_raws = {spec[1] for spec in build_assets.MUSIC_SPECS} | {spec[1] for spec in build_assets.IMAGE_SPECS}
        self.assertEqual(spec_raws, set(media_pins))

        ship_entries = presentation.parse_ship_manifest(Path(presentation.MANIFEST_CSV).read_bytes())
        spec_outs = {spec[0].removeprefix("out/") for spec in build_assets.MUSIC_SPECS} | {
            spec[0].removeprefix("out/") for spec in build_assets.IMAGE_SPECS
        }
        self.assertEqual(spec_outs, set(ship_entries))

    def test_build_images_verifies_sha256_and_renders_exact_dimensions(self) -> None:
        """build_images verifies raw SHA-256 first, crops/grades cleanly, and rejects tampered inputs."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            pins: dict[str, str] = {}
            for _, raw_rel, *_ in build_assets.IMAGE_SPECS:
                if raw_rel in pins:
                    continue
                src = root / raw_rel
                src.parent.mkdir(parents=True, exist_ok=True)
                Image.new("RGB", (64, 48), color=(120, 110, 100)).save(src, "JPEG", quality=85)
                pins[raw_rel] = build_assets.sha256(src)

            build_assets.build_images(root, manifest=pins)
            for out_rel, _, width, height, *_ in build_assets.IMAGE_SPECS:
                dst = root / out_rel
                self.assertTrue(dst.is_file(), f"missing built image {out_rel}")
                with Image.open(dst) as rendered:
                    self.assertEqual(rendered.size, (width, height))

            # Tampering one raw source fails SHA-256 verification before Pillow opens it.
            first_raw = build_assets.IMAGE_SPECS[0][1]
            (root / first_raw).write_bytes(b"corrupted")
            with self.assertRaises(ValueError):
                build_assets.build_images(root, manifest=pins)

    def test_build_music_verifies_sha256_before_ffmpeg(self) -> None:
        """build_music rejects tampered raw audio before invoking ffmpeg and pins single-core flags."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            pins: dict[str, str] = {}
            for _, raw_rel, *_ in build_assets.MUSIC_SPECS:
                src = root / raw_rel
                src.parent.mkdir(parents=True, exist_ok=True)
                src.write_bytes(f"mp3:{raw_rel}".encode())
                pins[raw_rel] = build_assets.sha256(src)

            with mock.patch.object(build_assets.subprocess, "run") as run_mock:
                build_assets.build_music(root, cpu=0, manifest=pins)
                self.assertEqual(run_mock.call_count, len(build_assets.MUSIC_SPECS))
                first_cmd = run_mock.call_args_list[0].args[0]
                self.assertEqual(first_cmd[:6], ["taskset", "-c", "0", "nice", "-n", "19"])

            # Tampered raw audio must raise BEFORE subprocess.run is called.
            bad_pins = {**pins, build_assets.MUSIC_SPECS[0][1]: "0" * 64}
            with mock.patch.object(build_assets.subprocess, "run") as run_mock, self.assertRaises(ValueError):
                build_assets.build_music(root, cpu=0, manifest=bad_pins)
            run_mock.assert_not_called()

    def test_write_output_manifest_writes_lf_and_parses(self) -> None:
        """write_output_manifest emits LF-only CSV parseable by presentation.parse_ship_manifest."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            wav = root / "out/Data/Audio/Music/V2_Menu_Desperation.wav"
            jpg = root / "out/Data/Art/Textures/V2_Load_Allies_1916.jpg"
            wav.parent.mkdir(parents=True, exist_ok=True)
            jpg.parent.mkdir(parents=True, exist_ok=True)
            wav.write_bytes(b"wav-data")
            jpg.write_bytes(b"jpg-data-123")

            ship_csv = build_assets.write_output_manifest(root)
            raw = ship_csv.read_bytes()
            self.assertNotIn(b"\r\n", raw)
            parsed = presentation.parse_ship_manifest(raw)
            self.assertEqual(
                parsed,
                {
                    "Data/Art/Textures/V2_Load_Allies_1916.jpg": (12, build_assets.sha256(jpg)),
                    "Data/Audio/Music/V2_Menu_Desperation.wav": (8, build_assets.sha256(wav)),
                },
            )

    def test_cli_requires_explicit_media_dir(self) -> None:
        """build_assets CLI requires explicit --media-dir with no hardcoded personal path."""
        self.assertFalse(hasattr(build_assets, "DEFAULT_MEDIA_DIR"))
        with self.assertRaises(SystemExit) as exc:
            build_assets.main([])
        self.assertEqual(exc.exception.code, 2)


if __name__ == "__main__":
    unittest.main()
