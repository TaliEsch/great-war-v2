"""Opt-in packaging of verified presentation media (Tiers 2-5) into a sealed ZIP.

Zero change to ordinary builds unless an explicit private media directory is
selected. Every binary file is verified against the reviewed SHIP_MANIFEST.csv
stored in the pinned git revision (exact safe relative path, exact byte size,
exact SHA-256, no symlinks, no undeclared extra files).
"""

from __future__ import annotations

import csv
import hashlib
import io
import re
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import march, pilot
from tools.twwf import package as pkg
from tools.twwf.validation import require

CREDITS = "CREDITS.md"
MANIFEST_CSV = "tools/twwf/data/SHIP_MANIFEST.csv"
TEXT_TSV = "mod/Data/Text/V2_Presentation.tsv"
INTRO_XML = "Data/XML/V2_Intro.xml"
MUSIC_XML = "Data/XML/V2_Music.xml"
LOADING_XML = "Data/XML/V2_LoadingScreens.xml"

ALLOWED_PREFIXES = (
    "Data/Art/Textures/",
    "Data/Audio/Music/",
)
SAFE_SEGMENT = re.compile(r"^[A-Za-z0-9._-]+$")
HEX_SHA256 = re.compile(r"^[0-9a-f]{64}$")

STRATEGIC_SEATS = (
    (
        march.ALLIES,
        "V2_Load_Allies_1916.jpg",
        "TEXT_V2_CAMPAIGN_LOAD_DESC_ALLIES_1916",
    ),
    (
        pilot.GERMAN,
        "V2_Load_Central_1916.jpg",
        "TEXT_V2_CAMPAIGN_LOAD_DESC_CENTRAL_1916",
    ),
)

MODCONFIG_BINDINGS = (
    ("AdditionalGameObjectXMLFiles", INTRO_XML),
    ("AdditionalMusicEventXMLFiles", MUSIC_XML),
    ("AdditionalGameConstantsXMLFiles", LOADING_XML),
)

STOCK_STRATEGIC_LEAD = (
    "Faiths_And_Hopes.wav",
    "Grand_Battle_Plan.wav",
    "Awaiting_Word_From_Command.wav",
    "A_Plan_For_Requisition.wav",
)
STOCK_PRE_BATTLE = (
    "The_Brave_Men.wav",
    "Playing_Their_Part.wav",
    "Shovels_And_Sandbags.wav",
    "Dugouts.wav",
    "Time_The_Fuses.wav",
    "Company_Assignments.wav",
    "Through_Mud_And_Water.wav",
    "Bunkered_Down.wav",
    "Sentry_Duty.wav",
    "Forced_March.wav",
    "Battalion_Formation.wav",
)
STOCK_BATTLE = (
    "Flame_Lit_Skies.wav",
    "The_Sound_Of_Shells.wav",
    "Bombs_And_Bayonettes.wav",
    "Thundering_Guns.wav",
    "Storm_Of_Steel.wav",
    "No_Mans_Land.wav",
    "On_The_Firing_Line.wav",
)
MUSIC_PLAYLISTS: tuple[tuple[str, tuple[str, ...]], ...] = (
    ("Music_Main_Menu", ("V2_Menu_Desperation.wav",)),
    (
        "Music_Strategic_Map_Theme",
        (*STOCK_STRATEGIC_LEAD, *STOCK_PRE_BATTLE, "V2_Strat_Katabasis_I.wav", "V2_Menu_Desperation.wav"),
    ),
    ("Music_Tactical_Pre_Battle_Theme", (*STOCK_PRE_BATTLE, "V2_PreBattle_Prepare_for_War.wav")),
    ("Music_Faction_01_Pre_Battle", (*STOCK_PRE_BATTLE, "V2_PreBattle_Prepare_for_War.wav")),
    ("Music_Faction_02_Pre_Battle", (*STOCK_PRE_BATTLE, "V2_PreBattle_Prepare_for_War.wav")),
    ("Music_Faction_01_Battle", (*STOCK_BATTLE, "V2_Battle_Juggernaut.wav", "V2_Battle_The_Cold_Battle.wav")),
    ("Music_Faction_02_Battle", (*STOCK_BATTLE, "V2_Battle_The_Cold_Battle.wav", "V2_Battle_Juggernaut.wav")),
)


def build_music_xml() -> bytes:
    """Assemble V2_Music.xml preserving all stock playlists, gap delays, and shuffle settings."""
    root = ET.Element("MusicEvents")
    for event_name, tracks in MUSIC_PLAYLISTS:
        event = ET.SubElement(root, "MusicEvent", {"Name": event_name, "Modify": ""})
        playlist = ET.SubElement(event, "PlayList", {"overwrite": ""})
        for track in tracks:
            ET.SubElement(playlist, "list_entry").text = track
    return pkg.xml_bytes(root)


def _validate_mod_path(mod_path: str) -> tuple[str, ...]:
    """Validate that a manifest mod path is safe, relative, and under an allowed media prefix."""
    require(mod_path.startswith(ALLOWED_PREFIXES), f"disallowed media path: {mod_path!r}")
    require("\\" not in mod_path and not mod_path.startswith("/"), f"unsafe path syntax: {mod_path!r}")
    parts = tuple(mod_path.split("/"))
    for part in parts:
        require(
            part not in ("", ".", "..") and bool(SAFE_SEGMENT.fullmatch(part)),
            f"unsafe path segment in {mod_path!r}",
        )
    return parts


def parse_ship_manifest(raw: bytes) -> dict[str, tuple[int, str]]:
    """Parse SHIP_MANIFEST.csv from revision bytes into {mod_path: (bytes, sha256)}."""
    reader = csv.reader(io.StringIO(raw.decode("utf-8")))
    header = next(reader, None)
    require(header == ["mod_path", "bytes", "sha256"], f"unexpected manifest header: {header!r}")
    entries: dict[str, tuple[int, str]] = {}
    seen_lower: set[str] = set()
    for row in reader:
        require(len(row) == len(header), f"malformed manifest row: {row!r}")
        mod_path, size_text, digest = row
        _validate_mod_path(mod_path)
        size = int(size_text)
        require(size > 0, f"non-positive size for {mod_path}")
        require(bool(HEX_SHA256.fullmatch(digest)), f"invalid sha256 for {mod_path}")
        key_lower = mod_path.casefold()
        require(key_lower not in seen_lower, f"duplicate manifest path: {mod_path}")
        seen_lower.add(key_lower)
        entries[mod_path] = (size, digest)
    require(bool(entries), "empty SHIP_MANIFEST.csv")
    return entries


def _require_no_symlinks(root: Path, parts: tuple[str, ...]) -> Path:
    """Walk from root through each component, rejecting any symlink."""
    require(root.exists() and root.is_dir() and not root.is_symlink(), f"invalid media_dir: {root}")
    cur = root
    for part in parts:
        cur = cur / part
        require(not cur.is_symlink(), f"symlink rejected inside media_dir: {cur}")
    require(cur.is_file(), f"missing media file: {cur}")
    return cur


def _scan_actual_data_files(media_dir: Path) -> set[str]:
    """Return every relative POSIX file path under media_dir/Data, rejecting symlinks."""
    data_root = media_dir / "Data"
    require(data_root.exists() and data_root.is_dir() and not data_root.is_symlink(), "missing media_dir/Data")
    found: set[str] = set()
    stack = [data_root]
    while stack:
        folder = stack.pop()
        for child in folder.iterdir():
            require(not child.is_symlink(), f"symlink rejected in media_dir: {child}")
            if child.is_dir():
                stack.append(child)
            else:
                require(child.is_file(), f"non-regular entry in media_dir: {child}")
                found.add(child.relative_to(media_dir).as_posix())
    return found


def load_verified_media(media_dir: Path, manifest_raw: bytes) -> dict[str, bytes]:
    """Load and SHA-256-verify every declared binary from a physical media_dir with zero extras."""
    require(media_dir.is_absolute(), "media_dir must be an absolute path")
    manifest = parse_ship_manifest(manifest_raw)
    actual = _scan_actual_data_files(media_dir)
    expected = set(manifest)
    extra = sorted(actual - expected)
    missing = sorted(expected - actual)
    require(actual == expected, f"media_dir mismatch: extra={extra}, missing={missing}")
    loaded: dict[str, bytes] = {}
    for mod_path, (expected_size, expected_sha) in sorted(manifest.items()):
        parts = _validate_mod_path(mod_path)
        file_path = _require_no_symlinks(media_dir, parts)
        blob = file_path.read_bytes()
        require(len(blob) == expected_size, f"size mismatch for {mod_path}: {len(blob)} != {expected_size}")
        actual_sha = hashlib.sha256(blob).hexdigest()
        require(actual_sha == expected_sha, f"sha256 mismatch for {mod_path}: {actual_sha} != {expected_sha}")
        loaded[mod_path] = blob
    return loaded


def compose_march_xml(march_xml: bytes) -> bytes:
    """Inject strategic load fields into existing single Modify elements in V2_March.xml."""
    root = ET.fromstring(march_xml)
    for seat_name, load_image, desc_id in STRATEGIC_SEATS:
        matches = root.findall(f"Instance[@Name='{seat_name}']")
        require(len(matches) == 1, f"expected one Modify Instance for {seat_name}, found {len(matches)}")
        inst = matches[0]
        require("Modify" in inst.attrib, f"{seat_name} must carry Modify=''")
        fields = (
            ("BattleLoadStrategicTitleTextID", "TEXT_V2_CAMPAIGN_LOAD_TITLE_1916", {"network": "client"}),
            ("BattleLoadStrategicDescriptionTextID", desc_id, {"network": "client"}),
            ("BattleLoadStrategicDateTextID", "TEXT_V2_CAMPAIGN_LOAD_DATE_1916", {"network": "client"}),
            ("BattleLoadStrategicImageName", load_image, {"network": "client"}),
        )
        for tag, value, attrib in fields:
            require(inst.find(tag) is None, f"duplicate {tag} on {seat_name}")
            ET.SubElement(inst, tag, attrib).text = value
    return pkg.xml_bytes(root)


def register_modconfig(config_xml: bytes) -> bytes:
    """Register presentation XML files in ModConfig.xml without creating duplicate groups."""
    root = ET.fromstring(config_xml)
    mod_cfg = root.find("ModConfig")
    require(mod_cfg is not None, "missing ModConfig root child")
    for group_tag, xml_path in MODCONFIG_BINDINGS:
        groups = mod_cfg.findall(group_tag)
        require(len(groups) <= 1, f"duplicate ModConfig group {group_tag}")
        group = groups[0] if groups else ET.SubElement(mod_cfg, group_tag)
        entry_name = Path(xml_path).name
        existing = {(e.text or "").strip().casefold() for e in group.findall("Entry")}
        require(entry_name.casefold() not in existing, f"duplicate ModConfig entry {entry_name}")
        ET.SubElement(group, "Entry").text = entry_name
    return pkg.xml_bytes(root)


def _merged_text_bytes(files: dict[str, bytes], tsv_bytes: bytes) -> bytes:
    """Compute merged V2.csv bytes with V2_Presentation.tsv entries, rejecting duplicate IDs."""
    existing = pkg.rows(files)
    extra = pkg.rows({pkg.CSV: pkg.english_table(pkg.fallback_labels(tsv_bytes))})
    require(existing[0] == extra[0], "text table header mismatch")
    combined = existing + extra[1:]
    require(len({row[0].casefold() for row in combined}) == len(combined), "duplicate presentation text ID")
    return pkg.encode_rows(combined)


def attach(rev: str, files: dict[str, bytes], media_dir: Path | None) -> None:
    """Attach verified Tiers 2-5 presentation assets & XML when media_dir is explicitly provided."""
    if media_dir is None:
        return
    repo_inputs = (
        MANIFEST_CSV,
        CREDITS,
        TEXT_TSV,
        "mod/" + INTRO_XML,
        "mod/" + LOADING_XML,
    )
    blobs = pkg.snapshot(rev, repo_inputs)
    media_files = load_verified_media(media_dir, blobs[MANIFEST_CSV])

    xml_files = {
        INTRO_XML: blobs["mod/" + INTRO_XML],
        MUSIC_XML: build_music_xml(),
        LOADING_XML: blobs["mod/" + LOADING_XML],
        CREDITS: blobs[CREDITS],
    }
    all_new = {**xml_files, **media_files}
    existing_paths = {k.casefold() for k in files}
    existing_names = {Path(k).name.casefold() for k in files}
    new_names: set[str] = set()
    for key in all_new:
        require(key.casefold() not in existing_paths, f"presentation collision on {key}")
        name_lower = Path(key).name.casefold()
        require(name_lower not in existing_names, f"presentation basename collision on {key}")
        require(name_lower not in new_names, f"duplicate presentation basename on {key}")
        new_names.add(name_lower)

    updated_march = compose_march_xml(files[march.CAMPAIGN])
    updated_config = register_modconfig(files[pkg.CONFIG])
    updated_csv = _merged_text_bytes(files, blobs[TEXT_TSV])

    files.update(all_new)
    files[march.CAMPAIGN] = updated_march
    files[pkg.CONFIG] = updated_config
    files[pkg.CSV] = updated_csv


def validate_extracted(root: Path, manifest_raw: bytes) -> None:
    """Re-verify extracted ZIP presentation files, XML bindings, V2_March.xml, and CREDITS.md."""
    manifest = parse_ship_manifest(manifest_raw)
    credits_path = root / CREDITS
    require(credits_path.is_file() and not credits_path.is_symlink(), f"missing extracted {CREDITS}")
    cfg_path = _require_no_symlinks(root, tuple(pkg.CONFIG.split("/")))
    mod_cfg = ET.fromstring(cfg_path.read_bytes()).find("ModConfig")
    require(mod_cfg is not None, "missing ModConfig root child in extracted config")
    for group_tag, xml_rel in MODCONFIG_BINDINGS:
        xml_path = _require_no_symlinks(root, tuple(xml_rel.split("/")))
        ET.fromstring(xml_path.read_bytes())
        groups = mod_cfg.findall(group_tag)
        require(len(groups) == 1, f"expected one ModConfig group {group_tag}, found {len(groups)}")
        entries = {(e.text or "").strip().casefold() for e in groups[0].findall("Entry")}
        require(Path(xml_rel).name.casefold() in entries, f"missing ModConfig entry for {xml_rel}")
    march_path = _require_no_symlinks(root, tuple(march.CAMPAIGN.split("/")))
    march_root = ET.fromstring(march_path.read_bytes())
    for seat_name, load_image, _ in STRATEGIC_SEATS:
        matches = march_root.findall(f"Instance[@Name='{seat_name}']")
        require(len(matches) == 1 and "Modify" in matches[0].attrib, f"invalid Modify count for {seat_name}")
        require(
            matches[0].findtext("BattleLoadStrategicImageName") == load_image,
            f"missing BattleLoadStrategicImageName on {seat_name}",
        )
    for mod_path, (expected_size, expected_sha) in sorted(manifest.items()):
        parts = _validate_mod_path(mod_path)
        extracted = _require_no_symlinks(root, parts)
        blob = extracted.read_bytes()
        require(len(blob) == expected_size, f"extracted size mismatch for {mod_path}")
        require(hashlib.sha256(blob).hexdigest() == expected_sha, f"extracted sha256 mismatch for {mod_path}")
