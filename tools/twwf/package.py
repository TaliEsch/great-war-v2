"""Private V2 archive I/O and field composition. Never installs or launches."""

import csv
import hashlib
import json
import os
import re
import stat
import subprocess
import xml.etree.ElementTree as ET
import zipfile
from copy import deepcopy
from dataclasses import dataclass
from importlib import import_module
from io import BytesIO, StringIO
from pathlib import Path

from .validation import label, unique

PRIVATE_MODE = 0o700
FIELD_FILES = 18
CAMPAIGN_LEAF_REFERENCES = 6  # Instance plus five asset names.
ALTERNATE_COUNT = 2
MIN_TEXT_ROWS = 2
TEXT_COLUMNS = 23
VERDUN = 19


ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / "work"
ART = "TheGreatWar_Mod.jpg"
META = "TheGreatWar_Mod.xml"
CSV = "Data/Text/V2.csv"
FIELDS = "Data/XML/V2_Fields.xml"


KITS = {
    "belleau": (
        "V2_WAIST_00",
        "field-belleau-setup-lmy6lvzj/V2-belleau-setup-private-46a7e4db0a81.zip",
        "30f511eafe29ad7d28d0aa979742c05058390c48fd706c1d6c515acd49a8359d",
    ),
    "bellicourt": (
        "V2_BELLICOURT_00",
        "lead-editor/solo-smoke-iv9e1_ip/V2-Bellicourt-private-46a7e4db0a81.zip",
        "868460b4aeb667acf91218879e3df70024cf3d2a893a3e7d33ae3b9b20fdaae2",
    ),
}


def require(ok):
    """Reject a changed kit even under optimized Python."""
    if not ok:
        raise ValueError("unexpected field archive or destination")


def git(*args):
    """Read repository metadata relative to the project root."""
    return subprocess.check_output(["git", *args], cwd=ROOT)


def digest(data):
    """Return an archive or member SHA-256 in manifest format."""
    return hashlib.sha256(data).hexdigest()


def player_only(files):
    """Reject TEST entry names, bindings and completion primitives on every normal path."""
    reject_shortcuts(files, b"v2engine")


def reject_shortcuts(files, *extra):
    """Block test scripts and powers, even in the private observer with its named engine reads."""
    forbidden = (
        *extra,
        b"v2_test",
        b"set_native_recreate",
        b"force_team_win",
        b"force_team_loss",
        b"client_set_victory_scale",
        b"kill_object",
        b"killhq",
        b"request_create_structure",
        b"check_structure_placement",
        b"clear_work_veto_circles",
        b"get_region_state",
        b"add_work_veto_circle",
        b"givetacticalsupply",
        b"set_owner_player",
        b"set_object_health",
        b"set_object_y",
        b"switch_instance",
        b"aieventtest",
        b"hardchoice_ai_surrender_as_",
        b"main_timer_count",
    )
    # Stock campaign surrender event is legitimate ONLY in the Battle Commander diplomacy module.
    diplomacy_allow = "mod/data/luaversions/current/lua/ai/commander/v2_battlecmd_diplomacyrpc.lua"
    for name, data in files.items():
        body = data.replace(b"\0", b"").lower() if name.lower().endswith((".lua", ".xml")) else b""
        is_dipl = name.replace("\\", "/").casefold().endswith(diplomacy_allow) or (
            name.replace("\\", "/").casefold()
            == "data/luaversions/current/lua/ai/commander/v2_battlecmd_diplomacyrpc.lua"
        )
        hits = [tok for tok in forbidden if tok in body and not (is_dipl and tok == b"hardchoice_ai_surrender_as_")]
        if "v2_test" in name.casefold() or hits:
            raise ValueError("TEST content outside private test package: " + name)


@dataclass(frozen=True)
class CampaignLayer:
    """One of the already verified field layers. Recheck the same pin at each read."""

    path: Path
    pin: str

    def read(self):
        """Reopen a regular layer only if it still matches the surveyed bytes."""
        return import_module("tools.maps.mapformat.reopen").member(self.path, self.pin)


def _member(data):
    return data.read() if isinstance(data, CampaignLayer) else data


def _exact(folder, files, *, exclude=None):
    """Compare every extracted byte and the entire inventory without a second front in RAM."""
    paths = {p.relative_to(folder).as_posix(): p for p in folder.rglob("*") if p != exclude and p.is_file()}
    return paths.keys() == files.keys() and all(
        path.resolve() == path and path.read_bytes() == _member(files[name]) for name, path in paths.items()
    )


def archive_check(files, out, basename, validate):
    """Seal a non-TEST archive only; no option here to enable shortcuts."""
    player_only(files)
    return _seal(files, out, basename, validate, "V2")


def _seal(files, out, basename, validate, root):
    """Check a single extracted ZIP before releasing its final filename."""
    safe_names([basename, *files])
    require(Path(basename).name == basename and basename.endswith(".zip"))
    require(WORK in out.parents and out.resolve() == out and out.is_dir() and not any(out.iterdir()))
    # Extract only our exact, verified entries. Execute the extracted scripts, not mod/.
    tmp = out / "UNVERIFIED.part"
    with zipfile.ZipFile(tmp, "x") as z:
        for name, data in sorted(files.items()):
            item = zipfile.ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            item.compress_type = zipfile.ZIP_DEFLATED if name.startswith(root + "/Data/Art/") else zipfile.ZIP_STORED
            item.external_attr = 0o100600 << 16
            z.writestr(item, _member(data))
    with zipfile.ZipFile(tmp) as z:
        if z.namelist() != sorted(files):
            raise ValueError("Unexpected archive layout")
        for name, data in files.items():
            if z.read(name) != _member(data):
                raise ValueError("Archive mismatch: " + name)
            z.extract(name, out)
    subprocess.run(["sha256sum", "-c", "--quiet", "SHA256SUMS"], cwd=out, check=True)
    validate(out / root)
    if not _exact(out, files, exclude=tmp):
        raise ValueError("Extracted snapshot changed")
    archive = out / basename
    tmp.rename(archive)
    with archive.open("rb") as packed:
        pin = (archive.relative_to(WORK), hashlib.file_digest(packed, "sha256").hexdigest())
    print(pin[1], archive.relative_to(ROOT))
    return pin


def payload(files):
    """Put the mod files under the single installable V2 folder."""
    return {"V2/" + k: v for k, v in files.items()}


def checksums(files):
    """List members in stable order for the extracted sha256sum check."""
    return "".join(
        f"{v.pin if isinstance(v, CampaignLayer) else digest(v)}  {k}\n" for k, v in sorted(files.items())
    ).encode("ascii")


def revision(guide, *, extra=()):
    """Require clean build inputs and a user-private ignored output root."""
    info = WORK.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or stat.S_IMODE(info.st_mode) != PRIVATE_MODE:
        raise ValueError("Use a private, real 0700 work directory owned by this user")
    git("check-ignore", "-q", "work/preview-probe")
    if git("status", "--porcelain", "--untracked-files=all", "--", "mod", guide, "tools", "maps", *extra):
        raise ValueError("Commit the payload, guide and tools first")
    return git("rev-parse", "HEAD").decode("ascii").strip()


def snapshot(rev, names):
    """Read only explicitly selected regular git blobs, never a folder or symlink."""
    expected = set(names)
    safe_names(expected)
    require(expected)
    files = {}
    for entry in git("ls-tree", "-rz", rev, "--", *sorted(expected)).split(b"\0")[:-1]:
        info, name = entry.decode("utf-8").split("\t", 1)
        mode, kind, oid = info.split()
        require((mode, kind) == ("100644", "blob") and name in expected)
        expected.remove(name)
        files[name] = git("cat-file", "blob", oid)
    require(not expected)
    return files


def manifest(files, rev, guide):
    """Give every build the same install layout and exact revision record."""
    player_only(files)
    return _manifest(payload(files), rev, guide)


def _manifest(members, rev, guide):
    """Add the same guide, revision record and checksums to either archive class."""
    members["INSTALL.md"] = git("show", rev + ":" + guide)
    members["REVISION.txt"] = (rev + "\n").encode("ascii")
    members["SHA256SUMS"] = checksums(members)
    return members


def original(pin, *, stem=None):
    """Authenticate a private ZIP before decoding its mod, optionally a single field."""
    safe_names([str(pin[0])])
    path = WORK / pin[0]
    if not path.is_relative_to(WORK) or path.resolve() != path or not path.is_file() or path.stat().st_nlink != 1:
        raise ValueError("not a private archive")
    raw = path.read_bytes()
    if digest(raw) != pin[1]:
        raise ValueError("private control changed")
    with zipfile.ZipFile(BytesIO(raw)) as z:
        names = z.namelist()
        require(len(names) == len(set(names)))
        safe_names(names)
        require({n for n in names if not n.startswith("V2/")} == {"INSTALL.md", "REVISION.txt", "SHA256SUMS"})
        parts = {n: z.read(n) for n in names if n != "SHA256SUMS"}
        require(z.read("SHA256SUMS") == checksums(parts))
    files = {n[3:]: v for n, v in parts.items() if n.startswith("V2/")}
    player_only(files)
    if stem:
        root = ET.fromstring(files[FIELDS])
        require(len(files) == FIELD_FILES and len(root) == 1 and root[0].get("Name") == stem)
        require(root[0].findtext("IsMultiplayerMap") == "false" and root[0].findtext("MapFileName") == stem + ".ted")
    return files


def rows(source):
    """Decode the game's UTF-16 CSV without translating record separators."""
    return list(csv.reader(StringIO(source[CSV].decode("utf-16"), newline=""), strict=True))


def compare(files, first, second):
    """Only the manager has a separate identity; all card content must agree."""
    if files.keys() != first.keys() | second.keys():
        raise ValueError("unexpected payload")
    for source in (first, second):
        for k in source.keys() - {META, ART, CSV, FIELDS}:
            if files[k] != source[k]:
                raise ValueError("solo payload mismatch: " + k)

    left, right = rows(first), rows(second)
    if left[0] != right[0] or rows(files) != left + right[1:]:
        raise ValueError("changed assignment or field text")

    def entries(source):
        """Ignore XML formatting, not field content or ordering."""
        return [ET.canonicalize(ET.tostring(i), strip_text=True) for i in ET.fromstring(source[FIELDS])]

    if entries(files) != entries(first) + entries(second):
        raise ValueError("changed field registration")


@dataclass(frozen=True, slots=True)
class CaptionStyle:
    """Font, ink and exclusive width limit for a Mod Manager caption."""

    colour: str = "#fff2d8"
    face: str = "Sans"
    limit: int = 1040


def manager_frame():
    """Create a common private Mod Manager frame without game art."""
    # Archive validation itself does not depend on the rendering stack.
    pil_image = import_module("PIL.Image")
    pil_imagedraw = import_module("PIL.ImageDraw")
    pil_imagefont = import_module("PIL.ImageFont")

    ink, gold = "#172e33", "#e9bc75"
    image = pil_image.new("RGB", (1200, 858), ink)
    pen = pil_imagedraw.Draw(image)

    def caption(x, y, size, text, *args, **kwargs):
        """Fit a label within its reserved column."""
        style = CaptionStyle(*args, **kwargs)
        font = pil_imagefont.truetype(f"DejaVu{style.face}-Bold.ttf", size)
        if pen.textlength(text, font) >= style.limit:
            raise ValueError("manager caption too long")
        pen.text((x, y), text, font=font, fill=style.colour, anchor="lm")

    for y in (76, 782):
        pen.line((80, y, 1120, y), gold, 4)
    caption(80, 138, 34, "THE GREAT WAR   /   V2", gold)
    caption(840, 138, 32, "PRIVATE TEST", gold, limit=280)
    return image, pen, caption


def manager_jpeg(image):
    """Match the sample RGB manager tile dimensions and baseline encoding."""
    pil_image = import_module("PIL.Image")

    raw = BytesIO()
    image.resize((600, 429), pil_image.Resampling.LANCZOS).save(raw, format="JPEG", quality=94)
    return raw.getvalue()


def encode_rows(lines):
    """Encode quoted text rows for the game, preserving the header and CRLF."""
    data = StringIO(newline="")
    csv.writer(data, quoting=csv.QUOTE_ALL).writerows(lines)
    return data.getvalue().encode("utf-16")


LANGUAGES = (
    "ENGLISH",
    "UNITED_KINGDOM",
    "GERMAN",
    "FRENCH",
    "SPANISH",
    "ITALIAN",
    "JAPANESE",
    "KOREAN",
    "CHINESE",
    "RUSSIAN",
    "POLISH",
    "THAI",
    "CZECH",
    "TURKISH",
    "PORTUGUESE",
    "HUNGARIAN",
    "DUTCH_NL",
    "ARABIC",
    "ROMANIAN",
    "CHINESE_TAIWAN",
)


def fallback_labels(source):
    """Parse reviewable UTF-8 text IDs and English labels (no header or embedded tabs)."""
    pairs = (row.split("\t") for row in source.decode("utf-8").splitlines())
    result = unique((label(key), label(value)) for key, value in pairs)
    require(result and all(key.strip() == key for key in result))
    return result


def english_table(strings):
    """Fill the original language slots with the same English fallback."""
    header = ["TEXT ID", "AUDIO TAG", "CHARACTER", *LANGUAGES]
    lines = ([tag, "", "", *([text] * len(LANGUAGES))] for tag, text in strings.items())
    return encode_rows([header, *lines])


def _append_csv_rows(files, extra_csv, *, kind):
    """Append encoded V2.csv rows to files[CSV], rejecting header or key collisions."""
    existing = rows(files)
    extra = rows({CSV: extra_csv})
    if existing[0] != extra[0]:
        raise ValueError(f"{kind} CSV header mismatch")
    combined = existing + extra[1:]
    if len({row[0].casefold() for row in combined}) != len(combined):
        raise ValueError(f"duplicate {kind} text key")
    return encode_rows(combined)


def merge_labels(files, tsv_bytes, *, kind="text"):
    """Append UTF-8 TSV labels to Data/Text/V2.csv bytes, rejecting header or key collisions."""
    return _append_csv_rows(files, english_table(fallback_labels(tsv_bytes)), kind=kind)


def localized_table(source):
    """Parse a headered multi-language UTF-8 TSV and fill unshipped slots with ENGLISH."""
    lines = source.decode("utf-8").splitlines()
    require(len(lines) >= MIN_TEXT_ROWS)
    cols = lines[0].split("\t")
    require(cols[0] == "TEXT ID" and "ENGLISH" in cols[1:] and len(set(cols)) == len(cols))
    lang_idx = {}
    for idx, col in enumerate(cols[1:], start=1):
        require(col in LANGUAGES)
        lang_idx[col] = idx
    header = ["TEXT ID", "AUDIO TAG", "CHARACTER", *LANGUAGES]
    out = [header]
    seen = set()
    for raw in lines[1:]:
        parts = raw.split("\t")
        require(len(parts) == len(cols))
        key = label(parts[0])
        require(key.strip() == key and key.casefold() not in seen)
        seen.add(key.casefold())
        en = label(parts[lang_idx["ENGLISH"]])
        values = [label(parts[lang_idx[lang]]) if lang in lang_idx else en for lang in LANGUAGES]
        out.append([key, "", "", *values])
    return encode_rows(out)


def tsv_keys(source):
    """Return all TEXT ID keys from either a 2-column or headered multi-language UTF-8 TSV."""
    if source.startswith(b"TEXT ID\t"):
        return [row[0] for row in rows({CSV: localized_table(source)})[1:]]
    return list(fallback_labels(source))


def merge_localized_labels(files, tsv_bytes, *, kind="localized text"):
    """Append headered multi-language UTF-8 TSV labels to Data/Text/V2.csv bytes."""
    return _append_csv_rows(files, localized_table(tsv_bytes), kind=kind)


def xml_bytes(root):
    """Format a generated game XML document consistently."""
    ET.indent(root)
    return ET.tostring(root, encoding="utf-8", xml_declaration=True) + b"\n"


def compose(first, second, tile, description, minor):
    """Join two checked registrations under one new manager identity, never overlay mods."""
    files = first | second
    if len({name.casefold() for name in files}) != len(files):
        raise ValueError("case-insensitive file collision")
    fields = ET.fromstring(first[FIELDS])
    fields.extend(ET.fromstring(second[FIELDS]))
    ids = [entry.get("Name").upper() for entry in fields]
    if len(set(ids)) != len(ids):
        raise ValueError("duplicate field")
    lines = rows(first) + rows(second)[1:]
    if len({row[0].upper() for row in lines}) != len(lines):
        raise ValueError("duplicate text key")
    files[CSV] = encode_rows(lines)
    meta = ET.fromstring(first[META])
    meta.find("ModInfo/VersionLow").text = minor
    meta.find("ModInfo/Description").text = description
    for name, root in ((META, meta), (FIELDS, fields)):
        files[name] = xml_bytes(root)
    files[ART] = tile
    compare(files, first, second)
    return files


CONFIG = "Data/XML/ModConfig.xml"
SUPPLY = "Data/XML/V2_Supply.xml"
GENERAL = "TEXT_MOD_MANAGER_MOD_TYPE_GENERAL"


DEPOT = "Data/XML/V2_Depot.xml"
DEPOT_ID = "STRATEGIC_STRUCTURE_Supply_Depot_01"
DEPOT_TEXT = {"TEXT_V2_DEPOT_1": "V2 Depot I (2 turns)"}


SITE = "Data/XML/V2_DepotSite.xml"
SITE_ID = "STRATEGIC_STRUCTURE_Supply_Depot_Staging"
SITE_TEXT = {
    "TEXT_V2_DEPOT_SITE": "V2 Depot Site",
    "TEXT_V2_DEPOT_SITE_DESC": "No supply capacity. Test site only. Do not upgrade.",
}
DEPOT_FACTIONS = ("Faction1_Strategic", "Faction2_Strategic")
DEPOT_TECH = "TECH_NODE_Storage_And_Preservation_1"
WORKS_ID = "STRATEGIC_STRUCTURE_V2_Depot_Site"


def _unlocks(extra=None, *, base=DEPOT_ID):
    """The entire collection being replaced, before or after adding the site."""
    opening = '<FactionBuildableTypesUnlocked overwrite="">' if extra else "<FactionBuildableTypesUnlocked>"
    types = (f"<entry>{extra}</entry>" if extra else "") + f"<entry>{base}</entry>"
    entries = (f"<entry><Faction>{name}</Faction><Types>{types}</Types></entry>" for name in DEPOT_FACTIONS)
    return opening + "".join(entries) + "</FactionBuildableTypesUnlocked>"


def _stock_xml(parent, path, expected):
    """Match one complete stock collection including order, attributes and cardinality."""
    (node,) = parent.findall(path)
    require(ET.canonicalize(ET.tostring(node), strip_text=True) == ET.canonicalize(expected))


def _structure_lists(xml):
    """Check both strategic factions offer the same base structures and upgrades."""
    families = ("Air_Field", "Field_Hospital", "Mechanic_Garage", "Canteen", "SafeHouse", "Supply_Depot")
    structures = [
        f"STRATEGIC_STRUCTURE_{family}_{level:02}"
        for family in families
        for level in range(1, 6 if family == "Supply_Depot" else 4)
    ]
    entries = "".join(f"<entry>{key}</entry>" for key in structures)
    for name in DEPOT_FACTIONS:
        faction = ET.parse(xml / f"Objects/Misc/{name}.xml")
        (record,) = faction.findall(f"ObjectTypeClass[@Name='{name}']")
        require(record.get("Classification") == "Faction" and record.get("Variant") == name.removesuffix("_Strategic"))
        _stock_xml(
            record,
            "FactionComponent/BuildableStrategicStructureObjects",
            f"<BuildableStrategicStructureObjects>{entries}</BuildableStrategicStructureObjects>",
        )
    return structures


def _depot_lists(xml):
    """Check both build lists, the common price reduction and the two original unlocks."""
    structures = _structure_lists(xml)
    effects = ET.parse(xml / "Effects/Research_Effect_Generators.xml")
    (discount,) = effects.findall("EffectTypeClass[@Name='SourcedMaterials_StrategicStructures_Cost_Reduction_Effect']")
    targets = "".join(f"<Entry>{key}</Entry>" for key in structures)
    _stock_xml(
        discount,
        "ComponentTypes",
        '<ComponentTypes><Entry network="server" type="ModifyPlayerObjectPriceEffectComponentTypeClass">'
        f"<ObjectTypes>{targets}</ObjectTypes><IsAdditive>True</IsAdditive>"
        "<ModifierValue>-200</ModifierValue></Entry></ComponentTypes>",
    )
    tech = ET.parse(xml / "Objects/Strategic/Strategic_Tech_Tree_Objects.xml")
    (node,) = tech.findall(f"ObjectTypeClass[@Name='{DEPOT_TECH}']")
    require(node.get("Classification") == "TechTreeNode")
    _stock_xml(node, "TechTreeNodeComponent/FactionBuildableTypesUnlocked", _unlocks())


def depot_stock(src):
    """Pin the derived tier inherited by the site, not its parent or upgrade."""
    objects = ET.parse(src / "xml/Objects/Strategic_Objects/Strategic_Structure_Objects.xml")
    (depot,) = objects.findall(f"ObjectTypeClass[@Name='{DEPOT_ID}']")
    require(depot.get("Variant") == "Base_Strategic_Structure" and depot.get("Classification") == "StrategicStructure")
    _stock_xml(
        depot,
        "EncyclopediaComponent/ObjectNameTextID",
        "<ObjectNameTextID>TEXT_NAME_STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01</ObjectNameTextID>",
    )
    (component,) = depot.findall("StrategicStructureComponent")
    for tag, expected in {
        "Category": "SupplyDepot",
        "Level": "1",
        "RegionSupplyCapModifier": "400",
        "RequiresTechTreeUnlock": "true",
        "TurnsToBuild": "0",
        "UpgradesTo": "STRATEGIC_STRUCTURE_Supply_Depot_02",
        "EnemyEspionageTheftSupplyReduction": "100",
    }.items():
        _stock_xml(component, tag, f"<{tag}>{expected}</{tag}>")
    _stock_xml(
        depot,
        "AttributeDirectoryComponent/DynamicBaseValues",
        "<DynamicBaseValues><Entry><Key>StrategicPrice</Key><Value><OverrideValue>600</OverrideValue>"
        "</Value></Entry></DynamicBaseValues>",
    )
    _depot_lists(src / "xml")


def _depot_request(*, historical):
    """Allow only the retired direct edit or the site and its three registration targets."""
    if historical:
        return (
            f'<ObjectTypeList><ObjectTypeClass Name="{DEPOT_ID}" Modify="">'
            "<EncyclopediaComponent><ObjectNameTextID>TEXT_V2_DEPOT_1</ObjectNameTextID></EncyclopediaComponent>"
            "<StrategicStructureComponent><TurnsToBuild>2</TurnsToBuild></StrategicStructureComponent>"
            "</ObjectTypeClass></ObjectTypeList>"
        )
    return (
        f'<ObjectTypeList><ObjectTypeClass Name="{SITE_ID}" Classification="StrategicStructure" Variant="{DEPOT_ID}">'
        "<EncyclopediaComponent><ObjectNameTextID>TEXT_V2_DEPOT_SITE</ObjectNameTextID>"
        "<ObjectDescriptionTextID>TEXT_V2_DEPOT_SITE_DESC</ObjectDescriptionTextID>"
        "<EncyclopediaDescriptionTextID>TEXT_V2_DEPOT_SITE_DESC</EncyclopediaDescriptionTextID></EncyclopediaComponent>"
        "<StrategicStructureComponent><Level>0</Level><RegionSupplyCapModifier>0</RegionSupplyCapModifier>"
        "<EnemyEspionageTheftSupplyReduction>0</EnemyEspionageTheftSupplyReduction><TurnsToBuild>0</TurnsToBuild>"
        f"<UpgradesTo>{DEPOT_ID}</UpgradesTo></StrategicStructureComponent></ObjectTypeClass>{_depot_access(SITE_ID)}"
        "</ObjectTypeList>"
    )


def _depot_access(extra):
    """Apply the same extra build registration to both factions and their shared unlock."""
    require(extra in (SITE_ID, WORKS_ID))
    factions = "".join(
        f'<ObjectTypeClass Name="{name}" Modify=""><FactionComponent><BuildableStrategicStructureObjects append="">'
        f"<entry>{extra}</entry></BuildableStrategicStructureObjects></FactionComponent></ObjectTypeClass>"
        for name in DEPOT_FACTIONS
    )
    unlocks = _unlocks(extra)
    return (
        f'{factions}<ObjectTypeClass Name="{DEPOT_TECH}" Modify=""><TechTreeNodeComponent>{unlocks}'
        "</TechTreeNodeComponent></ObjectTypeClass>"
    )


def _depot_text(pair, strings):
    """Keep the field table intact and reserve both probes' labels, in every locale."""
    header, *labels = rows({CSV: english_table(strings)})
    require(labels == [[tag, "", "", *([text] * len(LANGUAGES))] for tag, text in strings.items()])
    lines = rows(pair)
    require(len(lines) >= MIN_TEXT_ROWS and lines[0] == header)
    reserved = DEPOT_TEXT | SITE_TEXT
    ids = {key.casefold() for key in reserved}
    values = {text.casefold() for text in reserved.values()}
    for row in lines[1:]:
        require(len(row) == TEXT_COLUMNS and row[0].strip() and row[0].strip().casefold() not in ids)
        ids.add(row[0].strip().casefold())
        require(all(text.strip() and text.strip().casefold() not in values for text in row[3:]))
    return encode_rows([*lines, *labels])


def depot_daily(rev, pair, *, historical=False):
    """Extend only the 0.6 pair. Never combine the site with the historical delay."""
    player_only(pair)
    require({DEPOT.casefold(), SITE.casefold()}.isdisjoint(map(str.casefold, pair)))
    path, strings, minor = (DEPOT, DEPOT_TEXT, "10") if historical else (SITE, SITE_TEXT, "11")
    depot = snapshot(rev, ["mod/" + path])["mod/" + path]
    require(ET.canonicalize(depot, strip_text=True) == ET.canonicalize(_depot_request(historical=historical)))
    links = ET.fromstring(pair[CONFIG])
    group = ET.SubElement(links.find("ModConfig"), "AdditionalGameObjectXMLFiles")
    ET.SubElement(group, "Entry").text = Path(path).name
    meta = ET.fromstring(pair[META])
    (version,) = meta.findall("ModInfo/VersionLow")
    require(version.text == "6")
    version.text = minor
    meta.find("ModInfo/ModTypeText").text = GENERAL
    files = pair | {CONFIG: xml_bytes(links), META: xml_bytes(meta), CSV: _depot_text(pair, strings), path: depot}
    player_only(files)
    return files


def verify_depot(files, pair, sources, rev, *, historical=False):
    """Verify the extracted delta and reconstruct the starting pair from both pinned sources."""
    player_only(files)
    first, second = sources
    description = ET.fromstring(pair[META]).findtext("ModInfo/Description")
    require(pair == compose(first, second, pair[ART], description, "6"))
    require(files == depot_daily(rev, pair, historical=historical))
    name = "V2_Depot.xml" if historical else "V2_DepotSite.xml"
    expected = (
        "<ModConfigs><ModConfig><AdditionalInstancesXMLFiles><Entry>V2_Fields.xml</Entry>"
        f"</AdditionalInstancesXMLFiles><AdditionalGameObjectXMLFiles><Entry>{name}</Entry>"
        "</AdditionalGameObjectXMLFiles></ModConfig></ModConfigs>"
    )
    require(ET.canonicalize(files[CONFIG], strip_text=True) == ET.canonicalize(expected))
    manager = ET.fromstring(files[META]).find("ModInfo")
    require(
        manager.findtext("ModTypeText") == GENERAL
        and manager.findtext("VersionHigh") == "0"
        and manager.findtext("VersionLow") == ("10" if historical else "11")
    )
    fields = files.copy()
    del fields[DEPOT if historical else SITE]
    fields[CONFIG] = first[CONFIG]
    fields[CSV] = encode_rows(rows(files)[: -len(DEPOT_TEXT if historical else SITE_TEXT)])
    compare(fields, first, second)


LUA = "Data/luaversions/current/lua/"
FRONT_AGE = "Data/XML/V2_FrontAge.xml"
FRONT_LEAVES = "Data/XML/V2_FrontLeaves.xml"
FRONT_FAMILY = "FAR_20x25_MAP_02_000_ALLIED"
FRONT_TAGS = {"1916": "A", "1918": "B"}
FRONT_INPUTS = (FRONT_AGE, FRONT_LEAVES, *(LUA + "MapScripts/V2_Front" + suffix + ".lua" for suffix in ("", "A", "B")))


def front_stock(src):
    """Refuse a changed stock family, date table or battle-age calculation baseline."""
    constants = ET.parse(src / "xml/GameConstants.xml")
    (factor,) = constants.findall("GameConstantsClass/BattleAgeBattleCountMultiplier")
    (table,) = constants.findall("GameConstantsClass/BattleAgeToDateVariationStructList")
    require(
        factor.text.strip() == "11"
        and [(int(e.findtext("BattleAge")), int(e.findtext("Year"))) for e in table]
        == [(11, 1914), (36, 1915), (999999, 1917)]
    )
    instances = ET.parse(src / "xml/Instances.xml")
    (base,) = instances.findall(f"Instance[@Name='{FRONT_FAMILY}']")
    (route,) = instances.findall("Instance[@Name='FAR_MAP_I_NORMAL_SIDE_A']")
    require(
        route.get("Variant") == FRONT_FAMILY
        and not len(route)
        and base.findtext("LuaMapScriptName").strip() == r"lua\MapScripts\FAR_20x22_MAP_03.lua"
    )
    entries = base.find("AlternatesByDate")
    require(len(entries) == ALTERNATE_COUNT)
    for alt, start, year in zip(entries, ("1915", "1917"), ("1916", "1918"), strict=True):
        name = FRONT_FAMILY + "_" + year
        (leaf,) = instances.findall(f"Instance[@Name='{name}']")
        require(
            alt.findtext("AlternateInstance").strip() == name
            and alt.findtext("StartYear").strip() == start
            and leaf.get("Variant") == FRONT_FAMILY
            and leaf.find("LuaMapScriptName") is None
            and leaf.findtext("MapFileName").strip() == f"FAR_20x25_MAP_02_{year}.ted"
            and leaf.findtext("IsDateVariation").strip() == "true"
        )


def _register_front(links):
    """Register the scalar and leaf overrides in either Deep Front probe."""
    group = ET.Element("AdditionalGameConstantsXMLFiles")
    ET.SubElement(group, "Entry").text = Path(FRONT_AGE).name
    links.find("ModConfig").insert(0, group)
    ET.SubElement(links.find("ModConfig/AdditionalInstancesXMLFiles"), "Entry").text = Path(FRONT_LEAVES).name


def front_daily(rev, first, second, tile, description):
    """Change only battle age and instrument two leaves of one tactical family."""
    files = compose(first, second, tile, description, "9")
    require(set(map(str.casefold, FRONT_INPUTS)).isdisjoint(map(str.casefold, files)))
    extra = snapshot(rev, ["mod/" + key for key in FRONT_INPUTS])
    files.update({key: extra["mod/" + key] for key in FRONT_INPUTS})
    links = ET.fromstring(files[CONFIG])
    _register_front(links)
    meta = ET.fromstring(files[META])
    meta.find("ModInfo/ModTypeText").text = GENERAL
    for name, root in ((CONFIG, links), (META, meta)):
        files[name] = xml_bytes(root)
    verify_front(files, first, second, rev)
    return files


def _front_controls(files, *, fields, multiplier=40):
    """Match both complete registrations, the multiplier and exact per-leaf script paths."""
    expected = (
        "<ModConfigs><ModConfig><AdditionalGameConstantsXMLFiles><Entry>V2_FrontAge.xml</Entry>"
        "</AdditionalGameConstantsXMLFiles><AdditionalInstancesXMLFiles><Entry>V2_Fields.xml</Entry>"
        "<Entry>V2_FrontLeaves.xml</Entry></AdditionalInstancesXMLFiles></ModConfig></ModConfigs>"
    )
    if not fields:
        expected = expected.replace("<Entry>V2_Fields.xml</Entry>", "")
    change = (
        f"<GameConstants><GameConstantsClass><BattleAgeBattleCountMultiplier>{multiplier}</BattleAgeBattleCountMultiplier>"
        "</GameConstantsClass></GameConstants>"
    )
    leaves = ET.Element("Instances")
    for year, tag in FRONT_TAGS.items():
        leaf = ET.SubElement(leaves, "Instance", Name=FRONT_FAMILY + "_" + year, Modify="")
        ET.SubElement(leaf, "LuaMapScriptName").text = rf"lua\MapScripts\V2_Front{tag}.lua"
    for key, xml in ((CONFIG, expected), (FRONT_AGE, change), (FRONT_LEAVES, ET.tostring(leaves))):
        require(key in files and ET.canonicalize(files[key], strip_text=True) == ET.canonicalize(xml))


def verify_front(files, first, second, rev):
    """Require the isolated count probe, two known script bindings and the intact pair."""
    player_only(files)
    _front_controls(files, fields=True)
    manager = ET.fromstring(files[META]).find("ModInfo")
    require(manager.findtext("ModTypeText") == GENERAL and manager.findtext("VersionLow") == "9")
    lines = rows(files)
    require(len(lines) >= MIN_TEXT_ROWS and all(len(row) == TEXT_COLUMNS for row in lines))
    sources = snapshot(rev, ["mod/" + key for key in FRONT_INPUTS])
    fields = files.copy()
    for key in FRONT_INPUTS:
        require(fields.pop(key, None) == sources["mod/" + key])
    fields[CONFIG] = first[CONFIG]
    compare(fields, first, second)


def stage(folder, files):
    """Write a fresh private mod tree from authenticated members and check the readback."""
    safe_names(files)
    folder.mkdir(mode=0o700)
    for name, data in files.items():
        path = folder / name
        path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        with path.open("xb") as f:
            f.write(_member(data))
    require(_exact(folder, files))


def readback(folder):
    """Read only a newly staged tree, not the source checkout."""
    return {p.relative_to(folder).as_posix(): p.read_bytes() for p in folder.rglob("*") if p.is_file()}


def safe_names(files):
    """Reject path traversal and ambiguous archive member names before writing."""
    for name in files:
        path = Path(name)
        if (
            path.is_absolute()
            or ".." in path.parts
            or str(path) != name
            or "\\" in name
            or not path.parts
            or not name.isascii()
            or not name.isprintable()
        ):
            raise ValueError(f"Unsafe snapshot member: {name!r}")


MEMORY_XML = {"Instances": "V2_Memory.xml", "GameConstants": "V2_Campaigns.xml"}
CORE_MODULES = (
    "Config",
    "Log",
    "Util",
    "Hooks",
    "Store",
    "Core",
)
MEMORY_MODULES = (
    *CORE_MODULES,
    "Mechanics/front_memory",
    "Mechanics/front_memoryData",
)
MEMORY_INPUTS = frozenset(
    {
        META,
        CSV,
        LUA + "MapScripts/V2_Campaign.lua",
        *(LUA + "V2/" + m + ".lua" for m in MEMORY_MODULES),
        *("Data/XML/" + n for n in MEMORY_XML.values()),
    }
)
MEMORY_TEXT = {
    "TEXT_V2_MEMORY": "V2 | Verdun reports",
    "TEXT_V2_MEMORY_DESC": "Observer only. Allies, 1916. Watch for reports after a battle on the Verdun front.",
}


REBUILD_XML = {
    "ObjectState": "V2_RebuildState.xml",
    "GameObject": "V2_Approaches.xml",
    "GameConstants": "V2_RebuildTooltip.xml",
}
REBUILD_TEXT = {
    "TEXT_V2_APPROACHES": "Broken approaches",
    "TEXT_V2_APPROACHES_DESC": (
        "Earthworks lost last turn. Both sides pay more to dig basic firing trenches here this turn."
    ),
    "TEXT_V2_REBUILD_PRICE": "Basic firing trench: +1 Supply",
}


def rebuild_fragment(rev):
    """Read offline XML by registration kind. No mod config, adapter or installable payload."""
    names = {kind: "mod/Data/XML/" + name for kind, name in REBUILD_XML.items()}
    sources = snapshot(rev, names.values())
    return {kind: ET.fromstring(sources[path]) for kind, path in names.items()}


PILOT_REGIONS = {19: "Verdun", 20: "Metz", 32: "Thionville"}
RECEIPT_TEXT = {
    f"TEXT_V2_REPORT_{a}_{b}": f"V2 field report: {source} to {dest}. Works lost last turn. No effect applied."
    for a, source in PILOT_REGIONS.items()
    for b, dest in PILOT_REGIONS.items()
    if (a == VERDUN) != (b == VERDUN)
}


def memory_text(receipt):
    """Include the four directional captions only in the explicitly visible test kit."""
    if not receipt:
        return MEMORY_TEXT
    return (
        MEMORY_TEXT
        | RECEIPT_TEXT
        | {
            "TEXT_V2_MEMORY": "V2 | Verdun receipt",
            "TEXT_V2_MEMORY_DESC": "Allies, 1916. One test dialog after qualifying losses. No gameplay effects.",
        }
    )


def _observer_flags(config, *, enabled, receipt):
    """Match the three literal settings, regardless of formatting, never enable effects."""
    for field, expected in ((b"enabled", enabled), (b"effects", False), (b"receipt", receipt)):
        require(len(re.findall(rb"\b" + field + rb"\b", config)) == 1)
        pattern = rb"\b" + field + rb"\s*=\s*([^,}\s]+)\s*[,}]"
        require(re.findall(pattern, config) == [b"true" if expected else b"false"])


RELIEF_XML = "Data/XML/V2_Handover.xml"
RELIEF_SCRIPTS = frozenset(
    {
        LUA + "MapScripts/V2_Handover.lua",
        *(LUA + "V2/" + module + ".lua" for module in (*CORE_MODULES, "Mechanics/relief", "Mechanics/reliefData")),
    }
)
RELIEF_DESCRIPTION = (
    "PRIVATE TEST. Allies 1916: relieve the HQ garrison in the first attack on Thionville. New games only."
)


def relief_files(rev, tile):
    """Bind only the inherited 1916 Allied tactical leaf, never the age table."""
    files = {k[4:]: v for k, v in snapshot(rev, {"mod/" + name for name in RELIEF_SCRIPTS | {META}}).items()}
    meta = ET.fromstring(files[META])
    for key, value in (("VersionLow", "12"), ("Description", RELIEF_DESCRIPTION), ("ModTypeText", GENERAL)):
        meta.find("ModInfo/" + key).text = value
    config = ET.Element("ModConfigs")
    links = ET.SubElement(ET.SubElement(config, "ModConfig"), "AdditionalInstancesXMLFiles")
    ET.SubElement(links, "Entry").text = Path(RELIEF_XML).name
    instances = ET.Element("Instances")
    leaf = ET.SubElement(instances, "Instance", Name=FRONT_FAMILY + "_1916", Modify="")
    ET.SubElement(leaf, "LuaMapScriptName").text = r"lua\MapScripts\V2_Handover.lua"
    return files | {
        META: xml_bytes(meta),
        CONFIG: xml_bytes(config),
        RELIEF_XML: xml_bytes(instances),
        ART: tile,
    }


def verify_relief(files, rev):
    """Reject any additional campaign registration, script changes or TEST payload."""
    player_only(files)
    require(files.keys() == RELIEF_SCRIPTS | {META, CONFIG, RELIEF_XML, ART})
    expected = {
        CONFIG: "<ModConfigs><ModConfig><AdditionalInstancesXMLFiles><Entry>V2_Handover.xml</Entry>"
        "</AdditionalInstancesXMLFiles></ModConfig></ModConfigs>",
        RELIEF_XML: '<Instances><Instance Name="FAR_20x25_MAP_02_000_ALLIED_1916" Modify="">'
        r"<LuaMapScriptName>lua\MapScripts\V2_Handover.lua</LuaMapScriptName></Instance></Instances>",
        META: "<GreatWarMods><ModInfo><Name>The Great War V2</Name>"
        f"<Description>{RELIEF_DESCRIPTION}</Description><Author>V2 project</Author>"
        "<VersionHigh>0</VersionHigh><VersionLow>12</VersionLow>"
        "<ModTypeText>TEXT_MOD_MANAGER_MOD_TYPE_GENERAL</ModTypeText></ModInfo></GreatWarMods>",
    }
    for key, xml in expected.items():
        require(ET.canonicalize(files[key], strip_text=True) == ET.canonicalize(xml))
    _observer_flags(files[LUA + "V2/Config.lua"], enabled=False, receipt=False)
    blobs = snapshot(rev, {"mod/" + name for name in RELIEF_SCRIPTS})
    require(all(files[name] == blobs["mod/" + name] for name in RELIEF_SCRIPTS))


PAIR_PIN = (
    "daily-0cju9xhq/V2-daily-8c306755d04e.zip",
    "d9114343530231469746a3ecac1dc68692e8dd94f2b020eed6bebcd96a6f5e43",
)
# Day 4.1 supplied the campaign files. Later daily revisions also contain unrelated campaign experiments.
ORDER_REVISION = "d5b5b3fb42e2555140c1b07af8a9d4de0001d31c"
ORDER_PIN = (
    "relief-9igd54yx/V2-relief-d5b5b3fb42e2.zip",
    "e77899ef9af25533622577ad29b78d52d5c59c0e17b9a2633648c433a5aa08a7",
)
TRIAL_SHARED = {CONFIG, META, ART}
TRIAL = "PRIVATE TEST. Allies 1916: Relief at Thionville (new campaign). Skirmish: Belleau (setup only) and Bellicourt."


def combine(fields, order, art):
    """Join only the two played registrations, never overlay gameplay files."""
    require(fields.keys() & order.keys() == TRIAL_SHARED)
    files = fields | order
    require(len(set(map(str.casefold, files))) == len(files))
    links = ET.fromstring(fields[CONFIG])
    group = "ModConfig/AdditionalInstancesXMLFiles"
    links.find(group).extend(ET.fromstring(order[CONFIG]).find(group))
    meta = ET.fromstring(order[META])
    meta.find("ModInfo/VersionLow").text = "13"
    meta.find("ModInfo/Description").text = TRIAL
    return files | {CONFIG: xml_bytes(links), META: xml_bytes(meta), ART: art}


def verify_trial(files, fields, order, art):
    """Require the exact registration, manager identity and two sealed gameplay payloads."""
    player_only(files)
    require(fields.keys() & order.keys() == TRIAL_SHARED)
    require(files.keys() == fields.keys() | order.keys())
    require(len(set(map(str.casefold, files))) == len(files))
    config = (
        "<ModConfigs><ModConfig><AdditionalInstancesXMLFiles><Entry>V2_Fields.xml</Entry>"
        "<Entry>V2_Handover.xml</Entry></AdditionalInstancesXMLFiles></ModConfig></ModConfigs>"
    )
    require(ET.canonicalize(files[CONFIG], strip_text=True) == config)
    metadata = (
        "<GreatWarMods><ModInfo><Name>The Great War V2</Name>"
        f"<Description>{TRIAL}</Description><Author>V2 project</Author>"
        "<VersionHigh>0</VersionHigh><VersionLow>13</VersionLow>"
        f"<ModTypeText>{GENERAL}</ModTypeText></ModInfo></GreatWarMods>"
    )
    require(ET.canonicalize(files[META], strip_text=True) == metadata and files[ART] == art)
    for source in fields, order:
        require(all(files[k] == source[k] for k in source.keys() - TRIAL_SHARED))
    verify_relief(order, ORDER_REVISION)


def memory_observer(rev, tile, *, receipt=False):
    """Assemble one private campaign variant. No flag or command to enable native writes."""
    files = {name[4:]: data for name, data in snapshot(rev, {"mod/" + n for n in MEMORY_INPUTS}).items()}
    config = LUA + "V2/Config.lua"
    _observer_flags(files[config], enabled=False, receipt=False)
    for field in [b"enabled", b"receipt"] if receipt else [b"enabled"]:
        files[config], count = re.subn(rb"\b" + field + rb"\s*=\s*false\b", field + b" = true", files[config])
        require(count == 1)
    meta = ET.fromstring(files[META])
    title = "V2 Verdun Receipt" if receipt else "V2 Verdun Observer"
    for tag, value in {
        "Name": title,
        "VersionLow": "2" if receipt else "1",
        "Description": "Private campaign test. Allies 1916; reports only. Not for balance.",
        "ModTypeText": "TEXT_MOD_MANAGER_MOD_TYPE_CAMPAIGN",
    }.items():
        meta.find("ModInfo/" + tag).text = value
    root = ET.Element("ModConfigs")
    links = ET.SubElement(root, "ModConfig")
    for kind, name in MEMORY_XML.items():
        link = ET.SubElement(links, "Additional" + kind + "XMLFiles")
        ET.SubElement(link, "Entry").text = name
    for name, doc in ((META, meta), (CONFIG, root)):
        files[name] = xml_bytes(doc)
    header = rows(files)[0]
    require(len(header) == TEXT_COLUMNS and header[3] == "ENGLISH")
    files[CSV] = encode_rows([header] + [[key, "", ""] + [value] * 20 for key, value in memory_text(receipt).items()])
    files[ART] = tile
    return files


def verify_memory(files, *, receipt=False):
    """Require exactly the campaign registrations, without regional effects or avatar patches."""
    require(files.keys() == MEMORY_INPUTS | {CONFIG, ART})
    cfg = files[LUA + "V2/Config.lua"]
    _observer_flags(cfg, enabled=True, receipt=receipt)
    require(
        ET.fromstring(files[META]).findtext("ModInfo/Name")
        == ("V2 Verdun Receipt" if receipt else "V2 Verdun Observer")
    )
    for name, text in files.items():
        if name.endswith(".lua"):
            require(b"PGServer" not in text and b"Strategic_Region_Effect" not in text)
    # Pin the entire registration trees. A second script, victory override or map list
    # beside a valid first child can pass selective findtext() checks.
    links = (
        "<ModConfigs><ModConfig><AdditionalInstancesXMLFiles><Entry>V2_Memory.xml</Entry>"
        "</AdditionalInstancesXMLFiles><AdditionalGameConstantsXMLFiles><Entry>V2_Campaigns.xml</Entry>"
        "</AdditionalGameConstantsXMLFiles></ModConfig></ModConfigs>"
    )
    instance = (
        '<Instances><Instance Name="V2_MEMORY_1916" Variant="CAMPAIGN_STRATEGIC_ALLIES_01">'
        "<LocationNameTextID>TEXT_V2_MEMORY</LocationNameTextID>"
        '<LocationDescriptionTextID network="client">TEXT_V2_MEMORY_DESC</LocationDescriptionTextID>'
        '<BattleLoadStrategicTitleTextID network="client">TEXT_V2_MEMORY</BattleLoadStrategicTitleTextID>'
        '<BattleLoadStrategicDescriptionTextID network="client">'
        "TEXT_V2_MEMORY_DESC</BattleLoadStrategicDescriptionTextID>"
        r"<LuaMapScriptName>lua\MapScripts\V2_Campaign.lua</LuaMapScriptName></Instance></Instances>"
    )
    selection = (
        '<GameConstants><GameConstantsClass><ModCampaigns append=""><Entry>'
        "<Faction>Faction1_Strategic</Faction><StrategicMapList>"
        "<Entry>V2_MEMORY_1916</Entry><Entry>V2_MEMORY_1916</Entry>"
        "</StrategicMapList></Entry></ModCampaigns></GameConstantsClass></GameConstants>"
    )
    for key, xml in ((CONFIG, links), ("Data/XML/V2_Memory.xml", instance), ("Data/XML/V2_Campaigns.xml", selection)):
        require(ET.canonicalize(files[key], strip_text=True) == ET.canonicalize(xml))
    require(rows(files)[1:] == [[key, "", ""] + [text] * 20 for key, text in memory_text(receipt).items()])


TEST_COMMAND = "tools/lua/V2_TESTCommand.lua"
TEST_OFFER = "tools/lua/V2_TESTOffer.lua"
TEST_CALLBACKS = {"hq": TEST_COMMAND, "offer": TEST_OFFER}
TEST_SCRIPT = "tools/lua/V2_TESTFinish.lua"
TEST_STATE = "tools/lua/V2_TESTState.lua"
TEST_WALLET = "tools/lua/V2_TESTWallet.lua"
RAIN_GUIDE = "docs/tests/rain.md"
RESERVE_GUIDE = "docs/tests/reserve.md"
INTEL_GUIDE = "docs/tests/intel.md"
CAMPAIGN_GUIDES = {
    "rain": RAIN_GUIDE,
    "reserve": RESERVE_GUIDE,
    "intel": INTEL_GUIDE,
    "turn": "docs/tests/turn.md",
    "trials": "docs/tests/trials.md",
    "siege": "docs/tests/siege.md",
    "sidings": "docs/tests/sidings.md",
    "railheads": "docs/tests/railheads.md",
}
LAYERS_GUIDE = "docs/tests/layers.md"
GROUND_GUIDE = "docs/tests/ground.md"
WALLET_GUIDE = "docs/tests/wallet.md"
TEST_GUIDE = "docs/tests/fast-return.md"
REVISIT_GUIDE = "docs/tests/revisit.md"
LANDING_GUIDE = "docs/tests/landing.md"
HOLDLINE_GUIDE = "docs/tests/holdline.md"
OCCUPATION_GUIDE = "docs/tests/occupation.md"
VERDUN_GUIDE = "docs/tests/verdun.md"
ORNES_GUIDE = "docs/tests/setup-win.md"
RECOVERY_GUIDE = "docs/tests/recovery.md"
ADVANCE_GUIDE = "docs/tests/advance.md"
DAMAGE_GUIDE = "docs/tests/damage.md"
ENTRENCH_GUIDE = "docs/tests/entrench.md"
LINE_GUIDE = "docs/tests/line.md"
HELD_GUIDE = "docs/tests/held-dig.md"
RELOAD_GUIDE = "docs/tests/restart.md"
ROSTER_GUIDE = "docs/tests/roster.md"
CARRY_GUIDE = "docs/tests/carry.md"
COMMISSION_GUIDE = "docs/tests/commission.md"
UPKEEP_GUIDE = "docs/tests/longwy.md"
AMIENS_GUIDE = "docs/tests/amiens.md"
BREAD_GUIDE = "docs/tests/bread.md"
TOKEN_GUIDE = "docs/tests/token.md"
TOKEN_PIN = (
    "integrated-j2wuxfog/V2-integrated-8591ad762981.zip",
    "7907adcdfacc2b82594728f89fcc12b0c5e21b5de3f205397319de0280c2a24f",
)
DRILL_GUIDE = "docs/tests/drill.md"
JOINTS_GUIDE = "docs/tests/joints.md"
SITES_GUIDE = "docs/tests/sites.md"
SWITCH_GUIDE = "docs/tests/switch.md"
OFFSET_GUIDE = "docs/tests/offset.md"
SALVAGE_GUIDE = "docs/tests/salvage.md"
TEST_ROOT = "V2_TEST"


ROUTE_GUIDE = "docs/tests/route.md"
FLANK_GUIDE = "docs/tests/flank.md"
DUTY_GUIDE = "docs/tests/duty.md"
SILENT_GUIDE = "docs/tests/silent.md"
APPROACH_GUIDE = "docs/tests/approach.md"
ENTRY_GUIDE = "docs/tests/ai-entry.md"
ENTRY_XML = "Data/XML/AI/AIDefaultPersonalities.xml"
ENTRY_SOURCES = {
    "xml/AI/AIDefaultPersonalities.xml": "51abe317e57debd8d803ad1cc86eae2ff328da5254e27341342da8deae26e3c8",
    "lua/lua/AI/TGWAI.lua": "63fb9d1d68df3373af90175789824d97e249d836b2de37398680d05c5a4d0a62",
    "lua/lua/AI/TGWStrategicAI.lua": "64bf6a839182f61c579d98163833d54f28d4d47f9e7968fd162505f651eb07cb",
}


def _test_identity(files, name, description, label, subtitle="THIONVILLE    /    FIRST BATTLE ONLY"):
    """Apply a TEST-only manager name and warning to a General archive."""
    meta = ET.fromstring(files[META])
    for tag, value in {
        "Name": "V2_TEST " + name,
        "VersionLow": "1",
        "ModTypeText": GENERAL,
        "Description": "TEST ONLY. " + description,
    }.items():
        meta.find("ModInfo/" + tag).text = value
    files[META] = xml_bytes(meta)
    image, _, caption = manager_frame()
    caption(80, 330, 92, "TEST ONLY", "#e9bc75")
    caption(80, 470, 56, label)
    caption(80, 665, 36, subtitle)
    files[ART] = manager_jpeg(image)


def _entry_bindings(source, *, silent=False):
    """Preserve stock formatting and comments; the silent control changes only Balanced."""
    roles = {"Balanced": ("TGWAI", "Tactical"), "BalancedStrategic": ("TGWStrategicAI", "Strategic")}
    root = ET.fromstring(source)
    require(root.tag == "AI_Personalities" and len(root) == len(roles))
    for name, (stock, role) in roles.items():
        (node,) = root.findall(f"AIPersonalityTypeClass[@name='{name}']/LuaFilename")
        before = rf"lua\AI\{stock}.lua"
        require(node.text == before and source.count(before.encode()) == 1)
        if silent and name == "BalancedStrategic":
            continue
        script = "Silent" if silent else role
        after = rf"lua\AI\V2_TEST{script}.lua"
        node.text = after
        source = source.replace(before.encode(), after.encode())
    require(ET.tostring(root) == ET.tostring(ET.fromstring(source)))
    return source


def check_ai_entry_stock(src=None):
    """Verify both stock AI entry scripts and stock personalities digest against build 17044257."""
    root = WORK / "game/ModTools/src" if src is None else src
    inputs = {key: (root / key).read_bytes() for key in ENTRY_SOURCES}
    require({name: digest(data) for name, data in inputs.items()} == ENTRY_SOURCES)
    return inputs


def build_personalities_xml(tactical: str, strategic: str) -> bytes:
    """Generate clean V2-authored AIDefaultPersonalities.xml without copying stock file bytes."""
    require(bool(tactical) and bool(strategic))
    root = ET.Element("AI_Personalities")
    for name, lua_path, skirmish in (
        ("Balanced", tactical, "True"),
        ("BalancedStrategic", strategic, "False"),
    ):
        node = ET.SubElement(root, "AIPersonalityTypeClass", name=name)
        ET.SubElement(node, "LuaFilename").text = lua_path
        ET.SubElement(node, "AvailableInSkirmish").text = skirmish
        ET.SubElement(node, "IsDeveloper").text = "False"
        ET.SubElement(node, "Personality").text = "Balanced"
    return xml_bytes(root)


def _personalities(*, silent):
    """Pin both commanders and the original bindings before producing either M1 variation."""
    inputs = check_ai_entry_stock()
    return _entry_bindings(inputs["xml/AI/AIDefaultPersonalities.xml"], silent=silent)


MEASURE_GUIDE = "docs/tests/ai-measure.md"
AI_STUDY = ROOT.parent / "gq-ai-consolidate/work/mod/Data"
AI_ENTRY = LUA + "AI/V2_BestAI_Tactical.lua"
AI_STRATEGIC_ENTRY = LUA + "AI/V2_BestAI_Strategic.lua"
AI_LABELS = "Text/V2_BestAI_Difficulty.tsv"
AI_IMPORTS = 16
AI_FAIR = "XML/V2_BestAI_Difficulty.xml"
AI_RECEIPTS = ("bastion", "elastic", "opportunist", "siege", "fallback", "fault")
AI_INPUT = "b384525abc869b76b8950d72ea84db34b7a1414d3b73b0a6a206e79b8c728356"


def _study_files():
    """Closed, byte-pinned experiment, not a scan of the study or a player kit."""
    roles = (
        "battle_intent counterplay_doctrine fair_difficulty fortify_variety "
        "general_personas offensive_doctrine tactical_doctrine"
    )
    strategies = (
        "attack_abort_rules attack_artillery_support attack_combined_arms attack_fix_rally_scouts attack_utils "
        "tactical_utils depth_belt_defense v2_adaptive_assault_v6 v2_counterplay_defense_v8 v2_fortify_variety "
        "v2_persona_attack v2_persona_defense v2_persona_fortify"
    )
    resources = ["AI/V2_BestAI_Tactical"]
    resources.extend("AI/V2_Strategies/" + name for name in strategies.split())
    resources.extend(
        "V2/" + name for name in ("AIHookSafe", "OperationalBridge", "OperationalCodec", "TacticalIntentAdapter")
    )
    resources.extend(f"V2/Mechanics/{name}{suffix}" for name in roles.split() for suffix in ("", "Data"))
    paths = [AI_FAIR, AI_LABELS, *(LUA.removeprefix("Data/") + path + ".lua" for path in resources)]
    files = {}
    for key in paths:
        path = AI_STUDY / key
        require(path.resolve(strict=True) == path and path.is_file() and path.stat().st_nlink == 1)
        files["Data/" + key] = path.read_bytes()
    require(digest(checksums(files)) == AI_INPUT)
    return files


def _ai_edit(data, before, after):
    """Refuse missing or non-unique sites. Never apply edits to the private inputs on disk."""
    require(data.count(before) == 1)
    return data.replace(before, after)


def _perception(files, module):
    """P121 attack and two capture readers, in the reviewed tactical input only."""
    prefix = LUA + "AI/V2_Strategies/"
    files[LUA + "AI/V2_TESTPerception.lua"] = module
    attack = prefix + "attack_utils.lua"
    tactical = prefix + "tactical_utils.lua"
    defense = prefix + "v2_counterplay_defense_v8.lua"
    for path in (attack, tactical):
        files[path] = _ai_edit(
            files[path], b"local U = {}", b"local U = { perception = require('AI.V2_TESTPerception') }"
        )
    files[attack] = _ai_edit(
        files[attack], b"game.Is_Object_In_State(ref, 'InWire')", b"U.perception.enemy_wire(ctx, ref, kind, U)"
    )
    for path in (tactical, defense):
        files[path] = _ai_edit(files[path], b"'CapturePoint'", b"'ScoreTrackCapturePoint'")
    files[tactical] = _ai_edit(
        files[tactical],
        b"    local obj_set = game.Create_ObjectSet()\n"
        b"    game.Collect_Objects_By_Type(obj_set, 'CAPTURE_POINT')\n"
        b"    for _, ref in pairs(game.ObjectSet_As_Table(obj_set)) do\n        add_cp(ref)\n    end",
        b"    U.perception.owned(data, add_cp)",
    )


def _fair_table(data):
    """Do not bring the study's Recruit discounts or Elite reinforcement advantages."""
    root = ET.fromstring(data)
    (constants,) = root.findall("GameConstantsClass")
    for mode in ("ProgressiveCampaign", "Historic", "Skirmish"):
        entries = constants.findall(mode + "DifficultyInfo/Entry")
        require([item.findtext("Key") for item in entries] == ["VeryEasy", "Easy", "Normal", "Hard", "VeryHard"])
        for item in entries:
            for field in item.find("Value"):
                if field.tag.endswith("Multiplier"):
                    field.text = "1.0"
    return xml_bytes(root)


def _late_id(data, strategy):
    """Assign the delivery ID after the underlying callback, including on load."""
    for method, following in (("on_init", "rehydrate"), ("rehydrate", "uninstall")):
        start = data.index(f"function M.{method}(".encode())
        end = data.index(f"function M.{following}(".encode(), start)
        part = data[start:end]
        head = part.index(b"    local gd =")
        call = f"    h.{strategy}.{method}(ctx, h.merged)".encode()
        require(call in part[head:] and b"gd.V2PersonaId = h.chosen_id" in part)
        replacement = (
            part[:head]
            + (
                f"    if h.{strategy}.{method}(ctx, h.merged) == false then return false end\n"
                "    local gd = ctx.data()\n"
                "    gd.V2PersonaId = h.chosen_id\nend\n\n"
            ).encode()
        )
        data = _ai_edit(data, part, replacement)
    return data


def _delivery(files):
    prefix = LUA + "AI/V2_Strategies/v2_"
    for role, key in (("adaptive_assault_v6", "plan_timer"), ("counterplay_defense_v8", "tick_timer")):
        path = prefix + role + ".lua"
        files[path] = _ai_edit(
            files[path], b"if ctx.timer and s then", f"if ctx.timer and s and not s.{key} then".encode()
        )
    for role, strategy in (("attack", "AssaultV6"), ("defense", "DefenseV8")):
        path = prefix + "persona_" + role + ".lua"
        files[path] = _late_id(files[path], strategy)
    defense = prefix + "persona_defense.lua"
    flag = b"free_vision = (p.free_vision == true),"
    files[defense] = _ai_edit(
        files[defense], flag, flag + b"\n        fog_honest = p.free_vision ~= true and p.fog_honest ~= false,"
    )
    variety = prefix + "fortify_variety.lua"
    call_site = b"        local base_type = asset.ObjectType"
    files[variety] = _ai_edit(files[variety], call_site, b"        ctx.spawn_attempted = true\n" + call_site)
    fort = prefix + "persona_fortify.lua"
    data = _ai_edit(files[fort], b"    gd.V2PersonaId = chosen_id\n", b"")
    call = b"h.Variety.run(pbm, ai_player, budget, trench_layout, gd, ctx, merged)"
    files[fort] = _ai_edit(
        data,
        b"return " + call,
        b"local result = " + call + b"\n    if result ~= nil then gd.V2PersonaId = chosen_id end\n    return result",
    )


def _delegate(entry):
    """No wrapper may replace a stock callback until every dependency loads."""
    stock = "require('AI.TGWAI')"
    begin = entry.index(stock)
    end = entry.index("local HOST = {", begin)
    imports = entry[begin + len(stock) : end]
    require(imports.count(" = require(") == AI_IMPORTS)
    init = """local loaded, result = pcall(require, 'AI.TGWAI')
local stock = loaded and (result == nil or result == true)
    and type(InitializeAI) == 'function' and type(LoadGameplayData) == 'function'
local witness_ok, witness = pcall(require, 'AI.V2_TESTPersona')
if not witness_ok or type(witness) ~= 'table' then return end
local ready = stock
local function checked(name)
    if not ready then return nil end
    local ok, value = pcall(require, name)
    ready = ok and type(value) == 'table'
    if ready then return value end
end
"""
    gate = "if not witness.delegate(stock, ready, require) then return end\nlocal HOST = { measure = witness,"
    return (
        entry[:begin]
        + init
        + imports.replace(" = require(", " = checked(")
        + gate
        + entry[end + len("local HOST = {") :]
    )


def _handover(entry):
    # Reuse the exact pristine-manager reset on failed install as well as on reload.
    start = entry.index("        if type(DefenseManager) == 'table' then", entry.index("    if is_reload then"))
    end = entry.index("    elseif HOST.active_strategy", start)
    rollback = """    if not HOST.disabled then return end
    if HOST.stock_init then InitializeAI = HOST.stock_init end
    if HOST.orig_load_gameplay_data then LoadGameplayData = HOST.orig_load_gameplay_data end
    if HOST.orig_om_init then OffenseManager.Init = HOST.orig_om_init end
    if HOST.orig_alloc_def then DefenseManager.AllocateDefenses = HOST.orig_alloc_def end
    if HOST.orig_prebattle_init then PreBattleManager.Init = HOST.orig_prebattle_init end
    if HOST.orig_purchase_trenches then PreBattleManager.PurchaseTrenches = HOST.orig_purchase_trenches end
end
"""
    restore = "HOST.restore_stock_methods = function(HOST)\n" + entry[start:end] + rollback
    entry = entry[:start] + "        HOST.restore_stock_methods(HOST)\n" + entry[end:]
    marker = "function V2_BestAI_ActivateFromAIData(is_reload)\n    local HOST = V2_TacEntry_Host()"
    entry = _ai_edit(
        entry, marker, restore + marker + "\n    if HOST.disabled or HOST.activating then return false end"
    )
    begin = entry.index("    pcall(HOST.active_strategy.install, ctx, params)")
    end = entry.index("    HOST.active_rpc_applied = raw_rpc", begin)
    hook = """    if is_off then HOST.profile = V2_PA_Host else HOST.profile = V2_PD_Host end
    if not HOST.measure.activate(HOST, ctx, params, is_reload, gd, require) then
        st.installed_mode = 'fallback'
        return false
    end
"""
    entry = entry[:begin] + hook + entry[end:]
    success = "        if ok_f and res ~= nil then\n"
    entry = _ai_edit(
        entry, success, success + "            HOST.measure.fortify(AIData, fort_params.persona_id, require)\n"
    )
    marker = "            return res\n        end\n"
    fallback = (
        "        return HOST.measure.stock_fortify(HOST, require, ctx.spawn_attempted, "
        "self, player, supply, trenchLayout)\n"
    )
    entry = _ai_edit(entry, marker, marker + fallback)
    guard = "elseif HOST.orig_om_init == nil and Timer"
    entry = _ai_edit(entry, guard, "elseif HOST.orig_om_init == nil and not HOST.deferred_timer_armed and Timer")
    timer = "        local t = Timer:Create('V2BestAIDeferredActivate')"
    return _ai_edit(entry, timer, "        HOST.deferred_timer_armed = true\n" + timer)


def _witness(data):
    """Keep the experiment off the DLL and disable the vision slider."""
    entry = data.decode("utf-8")
    begin = entry.index("    -- Optional AI advantage toggle")
    end = entry.index("    local params = {", begin)
    entry = entry[:begin] + "    local free_vision_on = false\n" + entry[end:]
    out = entry.replace("dll_engine = V2Engine,", "dll_engine = nil,")
    if "V2Engine" in out:
        raise ValueError("unexpected engine reference")
    return _handover(_delegate(out)).encode()


def _receipts(files):
    for role in ("delegate", "fortify", "attack", "defend", "reload"):
        outcomes = ("ok", "fallback", "fault") if role == "delegate" else AI_RECEIPTS
        for name in outcomes:
            key = f"V2_TEST_{role}_{name}"
            files[f"{LUA}AI/{key}.lua"] = f"return require('AI.{key}_ack') == true\n".encode()
            files[f"{LUA}AI/{key}_ack.lua"] = b"return true\n"


def _bind_tactical_ai(files, strings, fair_xml=None):
    files["Data/XML/AIDefaultPersonalities.xml"] = _personalities(silent=True).replace(
        b"V2_TESTSilent.lua", b"V2_BestAI_Tactical.lua"
    )
    strings["TEXT_NAME_FAR_20X22_MAP_04_CLN"] = "V2 TEST | French Woods"
    files[CSV] = english_table(strings)
    if fair_xml is not None:
        files["Data/" + AI_FAIR] = _fair_table(fair_xml)
        config = ET.fromstring("<ModConfigs><ModConfig><AdditionalGameConstantsXMLFiles/></ModConfig></ModConfigs>")
        ET.SubElement(config[0][0], "Entry").text = Path(AI_FAIR).name
        files[CONFIG] = xml_bytes(config)


def measure_archive(rev, out, validate):
    """Seal the single tactical trial with stock strategic AI, no DLL, and no campaign scripts."""
    files = _study_files()
    witness = "tools/lua/V2_TESTPersona.lua"
    perception = "tools/lua/V2_TESTPerception.lua"
    kit = snapshot(
        rev, [witness, perception, "mod/" + META, *(f"mod/{LUA}V2/{m}.lua" for m in ("Core", "Util", "Store"))]
    )
    _perception(files, kit.pop(perception))
    _delivery(files)
    files[LUA + "AI/V2_TESTPersona.lua"] = kit.pop(witness)
    files.update({path.removeprefix("mod/"): data for path, data in kit.items()})
    files[AI_ENTRY] = _witness(files[AI_ENTRY])
    labels = unique(
        (label(k), label(v.split()[0]))
        for k, v in (row.split("\t") for row in files.pop("Data/" + AI_LABELS).decode("utf-8").splitlines())
    )
    strings = {key: value + " (TEST): Equal combat and Supply multipliers." for key, value in labels.items()}
    _bind_tactical_ai(files, strings, files["Data/" + AI_FAIR])
    _receipts(files)
    _test_identity(
        files, "ai", "Soldier only. Both advantages off.", "TACTICAL   /   AI", "ONE TEST    /    NO BONUSES"
    )
    return _test_archive(rev, out, files, "ai", validate)


STAGE1_AI_GUIDE = "docs/tests/ai-stage1.md"
_STAGE_TICKS = tuple(range(20, 301, 20))
_HP_DIAG_RECEIPTS = ("hp_nil", "hp_zero", "hp_frac", "hp_raw", "hp_drop", "dmg_sig")
STAGE1_AI_RECEIPTS = (
    "delegate_ok",
    "delegate_fallback",
    "delegate_fault",
    "fortify_elastic",
    "fortify_fault",
    "defend_elastic",
    "attack_elastic",
    "defend_fallback",
    "defend_fault",
    "hold_quiet",
    "hold_20s",
    "hold_40s",
    "hold_56s",
    *(f"tick_{s}s" for s in _STAGE_TICKS),
    "act_hold",
    "act_stop_feed",
    "act_yield",
    "act_killbox",
    "act_retake",
    "read_p00",
    "read_p20",
    "read_p40",
    "read_p60",
    "read_l0",
    "read_l1",
    "read_r_low",
    "read_r_mid",
    "read_r_high",
    "trigger_tank",
    "trigger_contest",
    "trigger_losses",
    "yield_fallback",
    "yield_fault",
    "def_arty",
    "hold_killbox",
    "counterattack",
    "counterattack_fault",
    "in_see_y",
    "in_see_n",
    "in_bleed_far",
    "in_role_unknown",
    *_HP_DIAG_RECEIPTS,
    *(
        f"t{s:03d}_{tag}"
        for s in _STAGE_TICKS
        for tag in (
            "p00",
            "p20",
            "p40",
            "p60",
            "l0",
            "l1",
            "e0",
            "e1",
            "e4",
            "c0",
            "c1",
            "c4",
            "tank",
            "contest",
            "bf1",
        )
    ),
)


def _ai_receipts(files, prefix, names):
    for name in names:
        key = f"{prefix}_{name}"
        files[f"{LUA}AI/{key}.lua"] = f"return require('AI.{key}_ack') == true\n".encode()
        files[f"{LUA}AI/{key}_ack.lua"] = b"return true\n"


def _stage_ai_base(rev, witness_name, mod_paths):
    witness = f"tools/lua/{witness_name}.lua"
    kit = snapshot(rev, [witness, *mod_paths])
    files = {path.removeprefix("mod/"): data for path, data in kit.items() if path.startswith("mod/")}
    player_only(files)
    files[f"{LUA}AI/{witness_name}.lua"] = kit[witness]
    return files


def _tactical_ai_archive(rev, out, validate, spec):
    mod_paths = [
        "mod/" + META,
        "mod/" + AI_ENTRY,
        *(f"mod/{LUA}V2/{m}.lua" for m in ("Core", "Store", "Util")),
        *(f"mod/{LUA}V2/Mechanics/enemy_commander{s}.lua" for s in spec["mechanics"]),
        *(f"mod/{LUA}V2/Mechanics/general_personas{s}.lua" for s in ("", "Data")),
        *spec.get("extra_mod_paths", ()),
        *(f"mod/{LUA}AI/V2_Strategies/V2_AI_{n}.lua" for n in spec["strategies"]),
    ]
    files = _stage_ai_base(rev, spec["witness"], mod_paths)
    attach = spec.get(
        "attach",
        f"\nV2_BestAI_AttachWitness(require('AI.{spec['witness']}').create(require))\n",
    ).encode()
    files[AI_ENTRY] = files[AI_ENTRY].rstrip(b"\n") + attach
    _bind_tactical_ai(files, {})
    _ai_receipts(files, spec["prefix"], spec["receipts"])
    _test_identity(files, spec["family"], spec["summary"], spec["card"], spec["subcard"])
    return _test_archive(rev, out, files, spec["family"], validate)


def stage1_ai_archive(rev, out, validate):
    """Seal the repo-native Stage 1 tactical AI Skirmish test kit (no DLL, stock difficulty & strategic AI)."""
    return _tactical_ai_archive(
        rev,
        out,
        validate,
        {
            "family": "ai-stage1",
            "witness": "V2_TESTAiStage1",
            "mechanics": ("", "Data"),
            "strategies": ("Fortify", "Defense"),
            "prefix": "V2_TEST",
            "receipts": STAGE1_AI_RECEIPTS,
            "summary": "Stage 1 tactical AI Skirmish test (ELASTIC_COUNTERPUNCHER, Normal 1.0x, Vision OFF).",
            "card": "TACTICAL   /   AI STAGE 1",
            "subcard": "STAGE 1    /    NORMAL",
        },
    )


STAGE2_AI_GUIDE = "docs/tests/ai-stage2.md"
_STAGE2_COORD_BUCKETS = (
    "m12",
    "m10",
    "m08",
    "m06",
    "m04",
    "m02",
    "p00",
    "p02",
    "p04",
    "p06",
    "p08",
    "p10",
    "p12",
)
_STAGE2_TARGET_KINDS = ("cp", "tr", "mg", "mt", "ft", "co", "hq", "ot")
STAGE2_AI_RECEIPTS = (
    "atk_delegate_ok",
    "delegate_fault",
    "fortify_ok",
    "fortify_fault",
    "atk_mode_on",
    "attack_fault",
    "scout_suppressed",
    "atk_fallback",
    "atk_axis_picked",
    "atk_axis_next",
    "atk_recon_sent",
    "atk_prep_fired",
    "atk_fire_light",
    "atk_fire_heavy",
    "atk_fire_smoke",
    "atk_fire_other",
    "atk_wave_launched",
    "atk_wave_moving",
    "atk_wave_big",
    "atk_eng_obj",
    "atk_storm",
    "atk_wave_arrived",
    "atk_called_off",
    "atk_co_loss",
    "atk_co_stll",
    "atk_co_col",
    "atk_col_00",
    "atk_col_02",
    "atk_col_05",
    "atk_col_08",
    "atk_col_12",
    "atk_thr_05",
    "atk_thr_08",
    "atk_cpy_50",
    "atk_cpy_75",
    "atk_cpy_90",
    "in_see_y",
    "in_see_n",
    *(f"{prefix}_{k}" for prefix in ("atk_tgt", "atk_from", "atk_to") for k in _STAGE2_TARGET_KINDS),
    *(f"{axis}_{b}" for axis in ("ax_x", "ax_y", "vg_x", "vg_y") for b in _STAGE2_COORD_BUCKETS),
    *_HP_DIAG_RECEIPTS,
    *(f"atk_tick_{s}s" for s in _STAGE_TICKS),
    *(f"t{s:03d}_{tag}" for s in _STAGE_TICKS for tag in ("e0", "e1", "e4", "c0", "c1", "c4")),
)


def stage2_ai_archive(rev, out, validate):
    """Seal the repo-native Stage 2 tactical AI ATTACKING Skirmish test kit (no DLL, stock difficulty)."""
    return _tactical_ai_archive(
        rev,
        out,
        validate,
        {
            "family": "ai-stage2",
            "witness": "V2_TESTAiStage2",
            "mechanics": ("", "Data", "_attack", "_attackData"),
            "strategies": ("Fortify", "Defense", "Attack"),
            "prefix": "V2_TEST2",
            "receipts": STAGE2_AI_RECEIPTS,
            "summary": "Stage 2 tactical AI ATTACKING Skirmish test (ELASTIC_COUNTERPUNCHER, Normal 1.0x, Vision OFF).",
            "card": "TACTICAL   /   AI STAGE 2",
            "subcard": "STAGE 2    /    ATTACKING",
        },
    )


STAGE5_AI_GUIDE = "docs/tests/ai-stage5.md"
STAGE5_AI_RECEIPTS = (
    "siting_init",
    "siting_no_sup_ok",
    "siting_sup_fault",
    "siting_e1_zero_cost",
    "siting_e1_cost_fault",
    "siting_e2_no_snap_ok",
    "siting_snap_fault",
    "siting_accept_90_ok",
    "siting_comm_ok",
    "siting_done",
)


def stage5_ai_archive(rev, out, validate):
    """Seal the repo-native Stage 5 Design-C tactical trench siting Skirmish test kit (no DLL, stock difficulty)."""
    attach = (
        "\nV2_BestAI_AttachTrenchSiting("
        "require('V2.Mechanics.trench_sitingData'), "
        "require('V2.Mechanics.trench_siting'), "
        "require('AI.V2_Strategies.V2_AI_TrenchSiting'), "
        "require('AI.V2_TESTAiStage5').create(require), "
        "{ run_e1_probe = true })\n"
    )
    return _tactical_ai_archive(
        rev,
        out,
        validate,
        {
            "family": "ai-stage5",
            "witness": "V2_TESTAiStage5",
            "mechanics": ("", "Data"),
            "extra_mod_paths": (
                f"mod/{LUA}V2/Mechanics/trench_siting.lua",
                f"mod/{LUA}V2/Mechanics/trench_sitingData.lua",
            ),
            "strategies": ("Fortify", "Defense", "TrenchSiting"),
            "prefix": "V2_TEST5",
            "receipts": STAGE5_AI_RECEIPTS,
            "attach": attach,
            "summary": "Stage 5 Design-C tactical trench siting Skirmish test (E1/E2 check, Normal 1.0x, Vision OFF).",
            "card": "TACTICAL   /   AI STAGE 5",
            "subcard": "STAGE 5    /    SITING",
        },
    )


STAGE6_AI_GUIDE = "docs/tests/ai-stage6.md"
STAGE6_AI_RECEIPTS = (
    "strat_init",
    "strat_turn_1",
    "strat_turn_2",
    "strat_turn_3",
    "strat_turn_4",
    "strat_turn_5",
    "strat_turn_6",
    "strat_end_turn",
    "strat_floor_ok",
    "strat_atk_cap_ok",
    "strat_cap_fault",
    "strat_reload_ok",
    "strat_reload_fault",
    "strat_built_depot",
    "strat_built_hospital",
    "strat_built_other",
    "strat_built_cap2",
    "strat_built_overcap",
    "strat_persona_iron_bastion",
    "strat_persona_elastic",
    "strat_persona_opportunist",
    "strat_persona_siege",
    "strat_persona_signature_pick",
    "strat_habit_observed",
    "strat_sup_stack_cap3",
)


def stage6_ai_archive(rev, out, validate):
    """Seal the repo-native Stage 6a+6b + Stage 4 Campaign AI test kit (no DLL, stock difficulty & weather)."""
    mod_paths = [
        "mod/" + META,
        "mod/" + AI_ENTRY,
        "mod/" + AI_STRATEGIC_ENTRY,
        *(f"mod/{LUA}V2/{m}.lua" for m in ("Core", "Store", "Util")),
        *(
            f"mod/{LUA}V2/Mechanics/enemy_commander{s}.lua"
            for s in ("", "Data", "_attack", "_attackData", "_strategic", "_strategicData")
        ),
        *(f"mod/{LUA}V2/Mechanics/general_personas{s}.lua" for s in ("", "Data")),
        *(f"mod/{LUA}AI/V2_Strategies/V2_AI_{n}.lua" for n in ("Fortify", "Defense", "Attack", "Strategic")),
    ]
    files = _stage_ai_base(rev, "V2_TESTAiStage6", mod_paths)
    attach_w = b"\nV2_BestAI_Strat_AttachWitness(require('AI.V2_TESTAiStage6').create(require))\n"
    files[AI_STRATEGIC_ENTRY] = files[AI_STRATEGIC_ENTRY].rstrip(b"\n") + attach_w
    pers = _personalities(silent=False)
    require(pers.count(b"V2_TESTTactical.lua") == 1 and pers.count(b"V2_TESTStrategic.lua") == 1)
    files["Data/XML/AIDefaultPersonalities.xml"] = pers.replace(
        b"V2_TESTTactical.lua", b"V2_BestAI_Tactical.lua"
    ).replace(b"V2_TESTStrategic.lua", b"V2_BestAI_Strategic.lua")
    files[CONFIG] = xml_bytes(ET.fromstring("<ModConfigs><ModConfig/></ModConfigs>"))
    _ai_receipts(files, "V2_TEST6", STAGE6_AI_RECEIPTS)
    _test_identity(
        files,
        "ai-stage6",
        "Stage 6a+6b + Stage 4 Campaign AI test (1916 Turn 1-3 + Save/Reload, Soldier 1.0x, stock weather).",
        "STRATEGIC  /  AI STAGE 6",
        "STAGE 6    /    CAMPAIGN",
    )
    return _test_archive(rev, out, files, "ai-stage6", validate)


def entry_archive(rev, out, validate):
    """Seal the exact two-entry private M1 probe, not stock AI scripts or policy edits."""
    roles = ("Tactical", "Strategic", "Entry")
    blobs = snapshot(rev, ["mod/" + META, *(f"tools/lua/V2_TEST{role}.lua" for role in roles)])
    files = {
        META: blobs.pop("mod/" + META),
        CONFIG: xml_bytes(ET.fromstring("<ModConfigs><ModConfig/></ModConfigs>")),
        ENTRY_XML: _personalities(silent=False),
    }
    files.update({LUA + "AI/" + Path(key).name: data for key, data in blobs.items()})
    _test_identity(files, "entry", "Observe the two stock commanders. New Allied 1916 campaign only.", "AI   /   ENTRY")
    return _test_archive(rev, out, files, "entry", validate)


def _test_front(rev, *, save_state=False):
    """Both stock leaves with the shared, read-only deployment witnesses."""
    src = snapshot(rev, ["mod/" + key for key in (*FRONT_INPUTS, META)] + [TEST_STATE])
    state = src.pop(TEST_STATE)
    files = {name[4:]: data for name, data in src.items()}
    player_only(files)
    links = ET.fromstring("<ModConfigs><ModConfig><AdditionalInstancesXMLFiles/></ModConfig></ModConfigs>")
    _register_front(links)
    files[CONFIG] = xml_bytes(links)
    _front_controls(files, fields=False)
    files[LUA + "MapScripts/V2_TESTState.lua"] = state
    for leaf in "AB":
        files[LUA + f"MapScripts/V2_Front{leaf}.lua"] += (
            b"\nlocal state = " if save_state and leaf == "A" else b"\n"
        ) + b"require('MapScripts.V2_TESTState')\n"
    return files


def _native_age(rev, *, save_state=False):
    """Expose stock leaves and the normal battle age, with no result shortcut."""
    files = _test_front(rev, save_state=save_state)
    del files[FRONT_AGE]
    links = ET.fromstring(files[CONFIG])
    config = links.find("ModConfig")
    config.remove(config.find("AdditionalGameConstantsXMLFiles"))
    files[CONFIG] = xml_bytes(links)
    return files


def _allied_instance():
    return _campaign_entry("CAMPAIGN_STRATEGIC_ALLIES_01")


def _campaign_entry(name, *, regions=r"Strategic\Regions_1916.xml"):
    """Pin the stock campaign entry and starting year before either replay."""
    stock = ET.parse(WORK / "game/ModTools/src/xml/Instances.xml")
    (instance,) = stock.findall(f"Instance[@Name='{name}']")
    require(instance.findtext("LuaMapScriptName").strip() == r"lua\MapScripts\FAR_STRATEGIC_EVENTS_FACTION_01.lua")
    require(instance.findtext("StrategicRegionsFileName").strip() == regions)
    return name


def _register_probe(rev, name, files, role, existing):
    stem = "V2_TEST" + role
    config = ET.fromstring(files[CONFIG])
    entries = config.find("ModConfig/AdditionalInstancesXMLFiles")
    require([e.text for e in entries] == existing)
    ET.SubElement(entries, "Entry").text = f"{stem}.xml"
    files[CONFIG] = xml_bytes(config)
    tree = ET.Element("Instances")
    link = ET.SubElement(tree, "Instance", Name=name, Modify="")
    ET.SubElement(link, "LuaMapScriptName").text = rf"lua\MapScripts\{stem}.lua"
    files[f"Data/XML/{stem}.xml"] = xml_bytes(tree)
    script = f"tools/lua/{stem}.lua"
    files[LUA + f"MapScripts/{stem}.lua"] = snapshot(rev, [script])[script]


def token_archive(rev, out, validate):
    """Observe one strategic restart on the exact Day 6 control, never a player build."""
    name = _allied_instance()
    files = original(TOKEN_PIN)
    _register_probe(rev, name, files, "Token", ["V2_Fields.xml", "V2_Handover.xml"])
    _test_identity(
        files,
        "rows",
        "Allied 1916. Save 128 short rows. Restart control only.",
        "SAVE   /   ROWS",
        "ALLIED    /    1916",
    )
    return _test_archive(rev, out, files, "token", validate)


def sites_files(rev, *, joints=False):
    """Page the first field's fixed sites at deployment. No asset or rule changes."""
    files = _native_age(rev, save_state=True)
    folder = LUA + "MapScripts/"
    parts = ("Work", "Survey", "Joints") if joints else ("Work", "Survey", "Bounds", "Sites")
    names = [f"tools/lua/V2_TEST{part}.lua" for part in parts]
    for script, body in snapshot(rev, names).items():
        files[folder + Path(script).name] = body
    if joints:
        for path in (folder + "V2_Joints.lua", LUA + "V2/Mechanics/carryData.lua"):
            files[path] = snapshot(rev, ["mod/" + path])["mod/" + path]
        args = (
            b"nil,nil,nil,require('MapScripts.V2_TESTJoints')(require('MapScripts.V2_Joints'),"
            b"require('V2.Mechanics.carryData')),state,10"
        )
        _test_identity(files, "joints", "Read three trenches behind X at tick ten. No orders.", "JOINTS   /   D10")
    else:
        args = b"require('MapScripts.V2_TESTBounds'),nil,nil,require('MapScripts.V2_TESTSites'),state"
        _test_identity(files, "sites", "Read Thionville deployment sites. No orders on the field.", "FIELD   /   SITES")
    files[folder + "V2_FrontA.lua"] += b"require('MapScripts.V2_TESTSurvey')(" + args + b")\n"
    return files


def sites_archive(rev, out, validate, *, joints=False):
    """Only the untouched first deployment can inform the shared strip."""
    name = "joints" if joints else "sites"
    return _test_archive(rev, out, sites_files(rev, joints=joints), name, validate)


def switch_files(rev, *, omit=False):
    """Tactical Main on A only; no age override or result shortcut on either leaf."""
    files = _native_age(rev)
    folder = LUA + "MapScripts/"
    paths = ["tools/lua/V2_TESTSwitch.lua"]
    if omit:
        paths.append("tools/lua/V2_TESTDefault.lua")
    for script, body in snapshot(rev, paths).items():
        files[folder + Path(script).name] = body
    method = b"require('MapScripts.V2_TESTDefault')" if omit else b"'explicit'"
    files[folder + "V2_FrontA.lua"] += b"require('MapScripts.V2_TESTSwitch')(" + method + b")\n"
    _test_identity(
        files,
        "omit" if omit else "switch",
        "May 1916. Redirect the first Thionville battle to 1918.",
        "SWITCH   /   OMITTED" if omit else "SWITCH   /   EXPLICIT",
    )
    return files


def switch_archive(rev, out, validate):
    """Seal the first tactical switch probe against the original contract."""
    return _test_archive(rev, out, switch_files(rev), "switch", validate)


def omit_archive(rev, out, validate):
    """No remaps in the tactical request. Never include the helper on B."""
    return _test_archive(rev, out, switch_files(rev, omit=True), "omit", validate)


def finish_files(rev, *, winner, scale):
    """Compose the entire private TEST payload from pinned blobs, never from a daily ZIP."""
    matched = winner in ("clock", "hq")
    scales = {"attacker": (1, 2), "defender": (1, 2), "offer": (11,)}
    require(type(scale) is int and scale in ((11, 40) if matched else scales.get(winner, ())))
    files = _test_front(rev)
    helper = snapshot(rev, [TEST_SCRIPT])[TEST_SCRIPT]
    if matched or winner == "offer":
        # Only the scalar, A-entry tag and manager labelling vary within each pair.
        age = ET.fromstring(files[FRONT_AGE])
        age.find("GameConstantsClass/BattleAgeBattleCountMultiplier").text = str(scale)
        files[FRONT_AGE] = xml_bytes(age)
        _front_controls(files, fields=False, multiplier=scale)
    command = ""
    if script := TEST_CALLBACKS.get(winner):
        callback = Path(script).stem
        files[LUA + f"MapScripts/{callback}.lua"] = snapshot(rev, [script])[script]
        command = f",require('MapScripts.{callback}')"
    call = f"\nrequire('MapScripts.V2_TESTFinish')('{winner}',{scale}{command})\n"
    files[LUA + "MapScripts/V2_FrontA.lua"] += call.encode("ascii")
    files[LUA + "MapScripts/V2_TESTFinish.lua"] = helper
    description, label = {
        "clock": ("May Thionville: 45 seconds, stock scoring.", f"45 SEC   /   AGE x{scale}"),
        "offer": ("May Thionville: German surrender offer. Choose in UI.", "SURRENDER OFFER"),
        "hq": ("May Thionville: enemy HQ only, stock scoring.", f"ENEMY HQ   /   AGE x{scale}"),
    }.get(
        winner, ("Requests first Thionville result. Not for normal play.", f"{winner.upper()} WIN   /   SCALE {scale}")
    )
    _test_identity(files, f"{winner} {scale}", description, label)
    return files


def finish_archive(rev, out, *, winner, scale, validate):
    """Only TEST gate: no caller-supplied payload, basename, root or installation option."""
    files = finish_files(rev, winner=winner, scale=scale)
    return _test_archive(rev, out, files, f"{winner}-{scale}", validate)


def _settlement(files, rev, name, helper="Work"):
    scripts = [f"tools/lua/V2_TEST{part}.lua" for part in (name.title(), helper, "Settlement")]
    modules = (*CORE_MODULES, f"Mechanics/{name}", f"Mechanics/{name}Data")
    if name == "carry":
        modules += ("Mechanics/V2_Carry_Advance", "Mechanics/V2_Carry_Return")
    blobs = snapshot(rev, [*scripts, *(f"mod/{LUA}V2/{m}.lua" for m in modules)])
    for script in scripts:
        files[LUA + "MapScripts/" + Path(script).name] = blobs.pop(script)
    files.update({path.removeprefix("mod/"): data for path, data in blobs.items()})


def _quote(files, rev, text, prefix):
    card = "Data/XML/V2_Parapet.xml"
    inputs = snapshot(rev, ["mod/" + card, text])
    bind_quote(files, card, inputs["mod/" + card].replace(b"TEXT_V2_X_", prefix), fallback_labels(inputs[text]))


def bind_quote(files, card, event, labels, extra=()):
    """Exactly one tactical card and all of its captions, plus any lobby labels."""
    require(CSV not in files and card not in files)
    root = ET.fromstring(event)
    name = "V2_REVERSE_PARAPET" if card == "Data/XML/V2_Reverse.xml" else "V2_TURN_AT_X"
    require(len(root) == 1 and root[0].get("Name") == name)
    expected = {node.text for node in root.iter() if node.text and node.text.startswith("TEXT_")}
    require(labels.keys() == expected.union(extra))
    files[card] = event
    files[CSV] = english_table(labels)
    links = ET.fromstring(files[CONFIG])
    group = ET.SubElement(links.find("ModConfig"), "AdditionalGameObjectXMLFiles")
    ET.SubElement(group, "Entry").text = Path(card).name
    files[CONFIG] = xml_bytes(links)


def drill_archive(rev, out, validate):
    """One ordinary first-field quote. No saved works, debit, commander edits or shortcuts."""
    files = _native_age(rev)
    _settlement(files, rev, "parapet", "Drill")
    _quote(files, rev, "mod/Data/Text/V2_Drill.tsv", b"TEXT_V2_X_")
    files[LUA + "MapScripts/V2_FrontA.lua"] += (
        b"require('MapScripts.V2_TESTDrill')(require('MapScripts.V2_TESTParapet'))\n"
    )
    _test_identity(
        files, "drill", "May 1916. Rehearse the order at X. No charge or placement.", "ENGINEERS   /   DRILL"
    )
    return _test_archive(rev, out, files, "drill", validate)


def offset_files(rev, *, sweep=False):
    """The December alias only. Keep stock date resolution, age and terrain."""
    folder = LUA + "MapScripts/"
    entry = folder + "V2_FrontA.lua"
    src = snapshot(rev, ["mod/" + key for key in (META, entry, folder + "V2_Front.lua")] + [TEST_SCRIPT, TEST_STATE])
    files = {key[4:]: src.pop(key) for key in list(src) if key.startswith("mod/")}
    player_only(files)
    links = ET.fromstring("<ModConfigs><ModConfig><AdditionalInstancesXMLFiles/></ModConfig></ModConfigs>")
    ET.SubElement(links.find("ModConfig/AdditionalInstancesXMLFiles"), "Entry").text = Path(FRONT_LEAVES).name
    leaves = ET.Element("Instances")
    route = ET.SubElement(leaves, "Instance", Name="FAR_MAP_I_NORMAL_SIDE_A", Modify="")
    ET.SubElement(route, "LuaMapScriptName").text = r"lua\MapScripts\V2_FrontA.lua"
    files[CONFIG], files[FRONT_LEAVES] = xml_bytes(links), xml_bytes(leaves)
    files.update({folder + Path(name).name: blob for name, blob in src.items()})
    _settlement(files, rev, "offset")
    mode, offer = "offset", b""
    if sweep:
        mode = "sweep"
        files[folder + "V2_TESTOffer.lua"] = snapshot(rev, [TEST_OFFER])[TEST_OFFER]
        offer = b",require('MapScripts.V2_TESTOffer')"
    files[entry] += (
        b"\nrequire('MapScripts.V2_TESTState')\n"
        + f"require('MapScripts.V2_TESTFinish')('{mode}',11,".encode("ascii")
        + b"require('MapScripts.V2_TESTOffset')(require('MapScripts.V2_TESTWork')"
        + offer
        + b"))\n"
    )
    if sweep:
        _test_identity(files, mode, "December 1914. Move one empty Basic on surrender.", "AFTER SURRENDER")
    else:
        _test_identity(files, mode, "December 1914. Move one empty Basic on a hold.", "TWO ROWS BACK")
    return files


def offset_archive(rev, out, validate):
    """Exact one-alias, one-rule TEST, never an input to a daily build."""
    return _test_archive(rev, out, offset_files(rev), "offset", validate)


def sweep_archive(rev, out, validate):
    """Same December sector and paid work, but a stock surrender instead of expiry."""
    return _test_archive(rev, out, offset_files(rev, sweep=True), "sweep", validate)


def _offer_observer(rev, role):
    """Attach one private observer to the same May surrender event."""
    files = finish_files(rev, winner="offer", scale=11)
    folder = LUA + "MapScripts/"
    _settlement(files, rev, role.lower())
    entry = folder + "V2_FrontA.lua"
    callback = b"require('MapScripts.V2_TESTOffer')"
    require(files[entry].count(callback) == 1)
    wrapped = (
        f"require('MapScripts.V2_TEST{role}')(".encode("ascii") + callback + b",require('MapScripts.V2_TESTWork'))"
    )
    files[entry] = files[entry].replace(callback, wrapped)
    return files


def revisit_archive(rev, out, validate):
    """Repeat E10, excluding automatic copies on the second visit only."""
    files = finish_files(rev, winner="clock", scale=40)
    _register_probe(rev, _allied_instance(), files, "Revisit", [Path(FRONT_LEAVES).name])
    folder = LUA + "MapScripts/"
    for key, data in snapshot(rev, ["tools/lua/V2_TESTEmpty.lua", "tools/lua/V2_TESTWork.lua"]).items():
        files[folder + Path(key).name] = data
    for tag in "AB":
        files[folder + f"V2_Front{tag}.lua"] += (
            f"require('MapScripts.V2_TESTEmpty')(require('MapScripts.V2_TESTWork'),'{tag}')\n".encode("ascii")
        )
    _test_identity(files, "c1", "Allied May 1916. Check the same front again in June.", "RETURN   /   EMPTY")
    return _test_archive(rev, out, files, "c1", validate)


def carry_archive(rev, out, validate):
    """Read the complete firing-trench report before pruning. No transfer, placement or terrain substitution."""
    files = _offer_observer(rev, "Carry")
    _register_probe(rev, _allied_instance(), files, "Return", [Path(FRONT_LEAVES).name])
    _test_identity(files, "carry", "Allied May 1916. Accept surrender and read the first report.", "FIRST   /   REPORT")
    return _test_archive(rev, out, files, "carry", validate)


def _roster_readers(rev, files):
    folder = LUA + "MapScripts/"
    scripts = snapshot(rev, ["tools/lua/V2_TESTLinks.lua", "tools/lua/V2_TESTClaims.lua"])
    files.update({folder + Path(key).name: content for key, content in scripts.items()})
    data = LUA + "V2/Mechanics/carryData.lua"
    for key, value in ((b"limit = 128,", b"limit = 192,"), (b"roster = false,", b"roster = true,")):
        require(files[data].count(key) == 1)
        files[data] = files[data].replace(key, value)


def roster_archive(rev, out, validate):
    """Both kinds of trench plus the two command anchors. No wound or field request."""
    files = _offer_observer(rev, "Carry")
    _register_probe(rev, _allied_instance(), files, "Return", [Path(FRONT_LEAVES).name])
    _roster_readers(rev, files)
    folder = LUA + "MapScripts/"
    entry = folder + "V2_FrontA.lua"
    observer = b"require('MapScripts.V2_TESTWork'))"
    require(files[entry].count(observer) == 1)
    files[entry] = files[entry].replace(observer, observer[:-1] + b",nil,nil,require('MapScripts.V2_TESTLinks'))")
    _test_identity(
        files, "c2", "Allied May 1916. Check the trench network before and after battle.", "TRENCH   /   LINKS"
    )
    return _test_archive(rev, out, files, "c2", validate)


def _wound(files, rev, *, restart):
    scripts = snapshot(rev, ["tools/lua/V2_TESTWound.lua", "tools/lua/V2_TESTDeploy.lua"])
    files.update({LUA + "MapScripts/" + Path(k).name: blob for k, blob in scripts.items()})
    data = LUA + "V2/Mechanics/carryData.lua"
    require(files[data].count(b"controlHP = 800,") == 1)
    files[data] = files[data].replace(b"controlHP = 800,", b"controlHP = 401.5,")
    if restart:
        require(files[data].count(b"restart = false,") == 1)
        files[data] = files[data].replace(b"restart = false,", b"restart = true,")


def recreate_archive(rev, out, validate):
    """Same field after a hold. Never suppress native recreation or build a replacement."""
    files = finish_files(rev, winner="clock", scale=11)
    _settlement(files, rev, "carry")
    _register_probe(rev, _allied_instance(), files, "Return", [Path(FRONT_LEAVES).name])
    _wound(files, rev, restart=True)
    data = LUA + "V2/Mechanics/carryData.lua"
    require(files[data].count(b"held = false,") == 1)
    files[data] = files[data].replace(b"held = false,", b"held = true,")
    a = LUA + "MapScripts/V2_FrontA.lua"
    state = b"require('MapScripts.V2_TESTState')"
    clock = b"require('MapScripts.V2_TESTFinish')('clock',11)"
    require(files[a].count(state) == files[a].count(clock) == 1)
    files[a] = (
        files[a]
        .replace(state, b"local state = " + state)
        .replace(
            clock,
            b"require('MapScripts.V2_TESTFinish')('hold',11,require('MapScripts.V2_TESTCarry')(nil,"
            b"require('MapScripts.V2_TESTWork'),nil,require('MapScripts.V2_TESTWound'),nil,"
            b"{state=state,deploy=require('MapScripts.V2_TESTDeploy')}))",
        )
    )
    _test_identity(
        files,
        "recreate",
        "Dig one empty Basic. Save after the hold. Restart and revisit.",
        "HOLD   /   DIG",
        "THIONVILLE    /    TWO VISITS",
    )
    return _test_archive(rev, out, files, "recreate", validate)


def _two_battles(rev, receiver):
    files = _offer_observer(rev, "Carry")
    folder = LUA + "MapScripts/"
    old = ET.fromstring(files[FRONT_LEAVES])
    (other,) = [e for e in old if e.get("Name") == FRONT_FAMILY + "_1918"]
    old.remove(other)
    files[FRONT_LEAVES] = xml_bytes(old)
    _register_probe(rev, _allied_instance(), files, "Advance", [Path(FRONT_LEAVES).name])
    config = ET.fromstring(files[CONFIG])
    ET.SubElement(config.find("ModConfig/AdditionalInstancesXMLFiles"), "Entry").text = "V2_Advance.xml"
    files[CONFIG] = xml_bytes(config)
    cards = "mod/Data/XML/V2_Advance.xml"
    pieces = snapshot(
        rev, [cards, *(f"tools/lua/V2_TEST{role}.lua" for role in ("Ground", "Return", "Beach", receiver, "Sweep"))]
    )
    files[cards[4:]] = pieces.pop(cards)
    files.update({folder + Path(k).name: blob for k, blob in pieces.items()})
    files[folder + "V2_FrontB.lua"] += b"require('MapScripts.V2_TESTGround')('ADVANCE')\n"
    return files


def landing_files(rev, *, network=False, recovery=False):
    """Check sites, carry the earned line, or also test a return to that field."""
    require(not recovery or network)
    files = _two_battles(rev, "Landing")
    _roster_readers(rev, files)
    folder = LUA + "MapScripts/"
    paint = "tools/lua/V2_TESTPaint.lua"
    files[folder + Path(paint).name] = snapshot(rev, [paint])[paint]
    a = folder + "V2_FrontA.lua"
    observer = b"require('MapScripts.V2_TESTWork'))"
    require(files[a].count(observer) == 1)
    wound = b"require('MapScripts.V2_TESTWound')" if network else b"nil"
    files[a] = files[a].replace(
        observer,
        observer[:-1] + b",require('MapScripts.V2_TESTSweep')," + wound + b",require('MapScripts.V2_TESTLinks'))",
    )
    build = b",require('MapScripts.V2_TESTLine')" if network else b""
    files[folder + "V2_FrontB.lua"] += (
        b"require('MapScripts.V2_TESTLanding')(require('MapScripts.V2_TESTWork')" + build + b")\n"
    )
    if network:
        _wound(files, rev, restart=False)
        readers = ["Place", "Line"]
        if recovery:
            readers.extend(("Recovery", "Watch"))
        for role in readers:
            name = f"V2_TEST{role}.lua"
            path = "tools/lua/" + name
            files[folder + name] = snapshot(rev, [path])[path]
        data = LUA + "V2/Mechanics/carryData.lua"
        for old, new in (
            (b"shift = 20800,", b"shift = 22400,"),
            (b"nextY = -8380,", b"nextY = -9980,"),
            (b"northY = 10820,", b"northY = 12420,"),
        ):
            require(files[data].count(old) == 1)
            files[data] = files[data].replace(old, new)
        if recovery:
            flag = b"recovery = false,"
            require(files[data].count(flag) == 1)
            files[data] = files[data].replace(flag, b"recovery = true,")
            _test_identity(
                files,
                "recovery",
                "Allied 1916. Dig in June. Return to the same trench after recovery.",
                "RETURN   /   TO THE LINE",
                "THIONVILLE    /    THREE BATTLES",
            )
            return files
        _test_identity(
            files,
            "network",
            "Allied 1916. Keep the captured line and check it under fire.",
            "HOLD   /   THE LINE",
            "THIONVILLE    /    TWO BATTLES",
        )
        return files
    _test_identity(
        files,
        "landing",
        "Allied 1916. Check sites for the captured line. No rebuilding.",
        "SITES   /   CAPTURE",
        "THIONVILLE    /    TWO BATTLES",
    )
    return files


def advance_files(rev, *, damage=False, restart=False, connected=False):
    """Permit one earned-ground trial; never instrument the other stock date as the new field."""
    require(not restart or damage)
    require(not connected or (damage and not restart))
    files = _two_battles(rev, "Place")
    folder = LUA + "MapScripts/"
    observer = b"require('MapScripts.V2_TESTWork'))"
    a = folder + "V2_FrontA.lua"
    require(files[a].count(observer) == 1)
    adapter = b""
    if damage:
        _wound(files, rev, restart=restart)
        adapter = b",require('MapScripts.V2_TESTWound')"
        data = LUA + "V2/Mechanics/carryData.lua"
        if connected:
            script = "tools/lua/V2_TESTLinks.lua"
            files[folder + Path(script).name] = snapshot(rev, [script])[script]
            require(files[data].count(b"connected = false,") == 1)
            files[data] = files[data].replace(b"connected = false,", b"connected = true,")
    reader = b",require('MapScripts.V2_TESTLinks')" if connected else b""
    files[a] = files[a].replace(
        observer, observer[:-1] + b",require('MapScripts.V2_TESTSweep')" + adapter + reader + b")"
    )
    if damage:
        adapter += b",require('MapScripts.V2_TESTDeploy')"
    files[folder + "V2_FrontB.lua"] += (
        b"require('MapScripts.V2_TESTPlace')(require('MapScripts.V2_TESTWork')" + adapter + reader + b")\n"
    )
    if connected:
        _test_identity(
            files,
            "c5",
            "Allied 1916. Follow the captured line behind X.",
            "LINE   /   X",
            "THIONVILLE    /    TWO BATTLES",
        )
    elif restart:
        _test_identity(
            files,
            "c6",
            "Allied 1916. Save after taking one star. Restart before June.",
            "RELOAD   /   X",
            "THIONVILLE    /    TWO RUNS",
        )
    elif damage:
        _test_identity(
            files,
            "c4",
            "Allied 1916. Compare a damaged trench before and after capture.",
            "DAMAGE   /   X",
            "THIONVILLE    /    TWO BATTLES",
        )
    else:
        _test_identity(
            files,
            "c3",
            "Allied 1916. After taking one star, look for the captured trench.",
            "ADVANCE   /   X",
            "THIONVILLE    /    TWO BATTLES",
        )
    return files


def entrench_files(rev):
    """Give the newly displaced defender one rebuilding allowance on the bare second field."""
    files = advance_files(rev, damage=True)
    _settlement(files, rev, "entrench")
    entry = LUA + "MapScripts/V2_FrontB.lua"
    end = b"require('MapScripts.V2_TESTDeploy'))\n"
    require(files[entry].endswith(end))
    files[entry] = files[entry][:-2] + b",nil,require('MapScripts.V2_TESTEntrench'))\n"
    _test_identity(
        files,
        "deepfront",
        "Allied 1916. When the front moves, the defender gets 24 Supply for trenches.",
        "DIG IN   /   +24",
        "THIONVILLE    /    TWO BATTLES",
    )
    return files


def _ornes(rev, files):
    """Same manager identity as June. Extend the network probe by one instance."""
    folder = LUA + "MapScripts/"
    data = LUA + "V2/Mechanics/carryData.lua"
    victory = "tools/lua/V2_TESTVictory.lua"
    files[folder + Path(victory).name] = snapshot(rev, [victory])[victory]
    del files[folder + "V2_TESTOffer.lua"]
    a = folder + "V2_FrontA.lua"
    for old, new in (
        (b"require('MapScripts.V2_TESTOffer')", b"require('MapScripts.V2_TESTVictory')"),
        (b"require('MapScripts.V2_TESTLinks'))", b"require('MapScripts.V2_TESTLinks'),'setup')"),
    ):
        require(files[a].count(old) == 1)
        files[a] = files[a].replace(old, new)
    flag = b"ornes = false,"
    require(files[data].count(flag) == 1)
    files[data] = files[data].replace(flag, b"ornes = true,")
    config = ET.fromstring(files[CONFIG])
    ET.SubElement(config.find("ModConfig/AdditionalInstancesXMLFiles"), "Entry").text = "V2_Ornes.xml"
    files[CONFIG] = xml_bytes(config)
    entry = folder + "V2_FrontC.lua"
    request = "tools/lua/V2_TESTCrossing.lua"
    parts = snapshot(rev, ["mod/" + entry, request, "maps/ornes/advance.json"])
    files[entry] = parts["mod/" + entry]
    files[folder + Path(request).name] = parts[request]
    # Ornes has one name and one set of art, never two registrations in one kit.
    card = files["Data/XML/V2_Advance.xml"]
    old = b"V2_THIONVILLE_EXT_SLICE2_ALLIED_1916"
    leaf = json.loads(parts["maps/ornes/advance.json"])["leaf"].encode("ascii")
    require(card.count(old) == CAMPAIGN_LEAF_REFERENCES and card.count(b"V2_FrontB.lua") == 1)
    files["Data/XML/V2_Ornes.xml"] = card.replace(old, leaf).replace(b"V2_FrontB.lua", b"V2_FrontC.lua")
    _, sep, observer = files[folder + "V2_FrontB.lua"].partition(b"require('MapScripts.V2_TESTGround')('ADVANCE')\n")
    require(sep and b"V2_TESTLine" in observer)
    files[entry] += sep.replace(b"ADVANCE", b"ORNES") + observer


def _verdun_route(files):
    """Invert only the sealed R19 route. No active mode in the daily build."""
    key = LUA + "V2/Mechanics/carryData.lua"
    for old, new, count in (
        (b"FAR_20X25_MAP_02_000_ALLIED_1916", b"V2_THIONVILLE_EXT_SLICE3_ALLIED_1916", 2),
        (b"region = 32,", b"region = 19,", 2),
        (b"depth = 1,", b"depth = 2,", 1),
        (b"homeX = 8180,", b"homeX = 4820,", 1),
        (b"homeY = -12380,", b"homeY = -9980,", 1),
        (b"awayX = -7660,", b"awayX = 6740,", 1),
        (b"controlHP = 401.5,", b"controlHP = 317.5,", 1),
        (b"restart = false,", b"restart = true,", 1),
        (b"recovery = true,", b"recovery = false,", 1),
        (b"ornes = true,", b"ornes = false,", 1),
        (b"verdun = false,", b"verdun = true,", 1),
    ):
        require(files[key].count(old) == count)
        files[key] = files[key].replace(old, new)


def verdun_files(rev):
    """German 1916: Ornes is the first field, Bezonvaux the receiver."""
    files = landing_files(rev, network=True, recovery=True)
    _ornes(rev, files)
    _verdun_route(files)
    folder = LUA + "MapScripts/"
    for name in ("V2_FrontA", "V2_TESTPaint", "V2_TESTClaims"):
        del files[folder + name + ".lua"]
    extra = snapshot(rev, ["tools/lua/V2_TESTPurchase.lua", "tools/lua/V2_TESTCentral.lua"])
    files.update({folder + Path(k).name: data for k, data in extra.items()})
    start = folder + "V2_FrontC.lua"
    require(files[start].endswith(b"require('MapScripts.V2_TESTLine'))\n"))
    files[start] = files[start][:-2] + b",true)\n"
    del files[FRONT_LEAVES]
    config = ET.fromstring(files[CONFIG])
    entries = config.find("ModConfig/AdditionalInstancesXMLFiles")
    require(entries[0].text == Path(FRONT_LEAVES).name)
    entries.remove(entries[0])
    files[CONFIG] = xml_bytes(config)
    script = "Data/XML/V2_TESTAdvance.xml"
    instances = ET.fromstring(files[script])
    (entry,) = instances.findall("Instance")
    require(entry.get("Name") == "CAMPAIGN_STRATEGIC_ALLIES_01")
    entry.set("Name", _campaign_entry("CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01"))
    files[script] = xml_bytes(instances)
    _test_identity(
        files,
        "verdun",
        "German 1916. Attack Verdun in May. Save, reload and attack in June.",
        "VERDUN   /   SOUTH",
        "ORNES    /    BEZONVAUX",
    )
    return files


def occupation_files(rev):
    """One live May return. Offer a human order on the earned June ground only."""
    files = verdun_files(rev)
    folder = LUA + "MapScripts/"
    core = LUA + "V2/"
    roles = ("Occupation", "Companies", "Pivot", "Rampart")
    scripts = [f"tools/lua/V2_TEST{role}.lua" for role in roles]
    files.update({folder + Path(k).name: data for k, data in snapshot(rev, scripts).items()})
    names = ("Turn", "Mechanics/reverseData", "Mechanics/parapet", "Mechanics/craters", "Mechanics/cratersData")
    modules = ["mod/" + core + name + ".lua" for name in names]
    modules.append("mod/" + folder + "V2_Craters.lua")
    for path, data in snapshot(rev, modules).items():
        files[path[4:].replace("/reverseData.lua", "/parapetData.lua")] = data
    card, captions = "Data/XML/V2_Reverse.xml", "mod/Data/Text/V2_Reverse.tsv"
    inputs = snapshot(rev, ["mod/" + card, captions])
    bind_quote(files, card, inputs["mod/" + card], fallback_labels(inputs[captions]))
    key = core + "Mechanics/carryData.lua"
    flag = b"verdun = true,"
    require(files[key].count(flag) == 1)
    files[key] = files[key].replace(flag, flag + b" occupation = true,")
    entry = folder + "V2_FrontB.lua"
    start, sep, args = files[entry].partition(b"require('MapScripts.V2_TESTLanding')")
    require(sep and args.endswith(b"V2_TESTLine'))\n"))
    files[entry] = (
        start
        + b"local order = require('MapScripts.V2_TESTOccupation')()\n"
        + sep
        + args[:-2]
        + b",order)\norder.bind()\n"
    )
    _test_identity(
        files,
        "occupation",
        "German 1916. Attack Verdun in May and June without saving.",
        "TURN THE LINE",
        "ORNES    /    BEZONVAUX",
    )
    return files


def holdline_files(rev):
    """Keep the exact crossing but archive the player's held deployment too."""
    files = occupation_files(rev)
    key = LUA + "V2/Mechanics/carryData.lua"
    flag = b"occupation = true,"
    require(files[key].count(flag) == 1)
    files[key] = files[key].replace(flag, flag + b" remember = true,")
    _test_identity(
        files,
        "holdline",
        "German 1916. Save after June. Return in July without orders.",
        "HOLD THE LINE",
        "BEZONVAUX    /    JULY",
    )
    return files


def holdline_archive(rev, out, validate):
    """One archive for a crossing and a subsequent native hold."""
    return verdun_archive(rev, out, validate, trial="holdline")


def occupation_archive(rev, out, validate):
    """Seal the same two fields with the human order on the receiving one."""
    return verdun_archive(rev, out, validate, trial="occupation")


def verdun_archive(rev, out, validate, *, trial="verdun"):
    """Require two independently pinned, playable fields with French AI offers."""
    files = {"occupation": occupation_files, "holdline": holdline_files, "verdun": verdun_files}[trial](rev)
    southern_layers(rev, files)
    return _test_archive(rev, out, files, trial, validate)


def southern_layers(rev, files):
    """Attach the same pinned Ornes and Bezonvaux layers to a private kit."""
    _southern_field(rev, files, ("ornes", "flank", "battle", "advance"))
    bezonvaux(rev, files)


def bezonvaux(rev, files):
    """One pinned receiver. No assets for other fields or depths."""
    _southern_field(rev, files, ("bezonvaux", "network", "network", "salient"))


def _southern_field(rev, files, spec):
    name, room, pins, plan = spec
    field = import_module("tools.maps.mapformat.advance")
    assets, layout, south = (f"maps/{name}/{key}.json" for key in (pins, plan, "south"))
    docs = snapshot(rev, [assets, layout, south])
    layers = field.baked(
        WORK / room, docs[assets], docs[layout], WORK / "game/ModTools/src", south=json.loads(docs[south])
    )
    require(files.keys().isdisjoint(layers))
    files.update(layers)


def _about(rev, files):
    """Bind the consent and turnover exclusively at the Bezonvaux receiver."""
    _settlement(files, rev, "parapet", "Breach")
    _quote(files, rev, "mod/Data/Text/V2_About.tsv", b"TEXT_V2_ABOUT_")
    folder = LUA + "MapScripts/"
    scripts = [f"tools/lua/V2_TEST{role}.lua" for role in ("Companies", "Pivot", "Rampart", "Volley")]
    files.update({folder + Path(k).name: data for k, data in snapshot(rev, scripts).items()})
    data = LUA + "V2/Mechanics/carryData.lua"
    flag = b"ornes = true,"
    require(files[data].count(flag) == 1)
    files[data] = files[data].replace(flag, flag + b" turning = true,")
    key = folder + "V2_FrontB.lua"
    landing = b"require('MapScripts.V2_TESTLanding')"
    entry, sep, args = files[key].partition(landing)
    require(sep and args.endswith(b"V2_TESTLine'))\n"))
    files[key] = (
        entry
        + b"local order, bind = require('MapScripts.V2_TESTBreach')('V2_THIONVILLE_EXT_SLICE2_ALLIED_1916',true)\n"
        + landing
        + args[:-2]
        + b",order)\nbind()\n"
    )


def advance_archive(rev, out, validate, *, mode="c3"):
    """Seal only the pinned editor export, never unbaked preview or skirmish navigation."""
    field = import_module("tools.maps.mapformat.advance")
    assets, layout = "maps/meuse/field.json", "maps/bezonvaux/advance.json"
    room = WORK / "advance"
    if mode in {"network", "recovery", "ornes", "about"}:
        assets, layout, room = "maps/bezonvaux/network.json", "maps/bezonvaux/salient.json", WORK / "network"
    docs = snapshot(rev, [assets, layout])
    require(mode in {"c3", "c4", "c5", "c6", "deepfront", "landing", "network", "recovery", "ornes", "about"})
    if mode == "deepfront":
        files = entrench_files(rev)
    elif mode in {"landing", "network", "recovery", "ornes", "about"}:
        files = landing_files(rev, network=mode != "landing", recovery=mode in {"recovery", "ornes", "about"})
    else:
        files = advance_files(rev, damage=mode != "c3", restart=mode == "c6", connected=mode == "c5")
    layers = field.baked(room, docs[assets], docs[layout], WORK / "game/ModTools/src")
    if mode in {"ornes", "about"}:
        _ornes(rev, files)
        if mode == "about":
            _about(rev, files)
        pins, plan = "maps/ornes/battle.json", "maps/ornes/advance.json"
        third = snapshot(rev, [pins, plan])
        more = field.baked(WORK / "flank", third[pins], third[plan], WORK / "game/ModTools/src")
        require(layers.keys().isdisjoint(more))
        layers.update(more)
    require(files.keys().isdisjoint(layers))
    return _test_archive(rev, out, files | layers, mode, validate)


def salvage_files(rev):
    """Add one Core decision and in-place ownership request to the stock surrender event."""
    files = _offer_observer(rev, "Salvage")
    _test_identity(files, "salvage", "Accept surrender in May. Keep one empty trench near X.", "CAPTURE   /   X")
    return files


def salvage_archive(rev, out, validate):
    """Never include these callbacks in a daily, trial or normal campaign."""
    return _test_archive(rev, out, salvage_files(rev), "salvage", validate)


def _wallet_files(rev):
    """Keep the authenticated field and map-side observations identical in both arms."""
    stem, *pin = KITS["belleau"]
    files = original(tuple(pin), stem=stem)
    folder = LUA + "MapScripts/"
    files[folder + stem + ".lua"] += b"\nrequire('MapScripts.V2_TESTWallet')\n"
    files[folder + "V2_TESTWallet.lua"] = snapshot(rev, [TEST_WALLET])[TEST_WALLET]
    return files


DUTY_DATA = {
    "DefaultData": "c7dcdec4fb7529f1d4f028219f54acbe18456e76b82d3bbb80ff9c53b7d90b1c",
    "ATTACK": "301d33224611f2fe644c919c909dd9169675cac551dbdb96f052fbc9abfce16c",
}


def _duty_scripts(files):
    """Keep the field registration; one unique empty user script per spelling."""
    root = ET.fromstring(files[CONFIG])
    (config,) = root.findall("ModConfig")
    require(config.find("AdditionalAIScripts") is None)
    scripts = ET.SubElement(config, "AdditionalAIScripts")
    for entry, path in (
        ("V2_TESTAddA.lua", "V2_TESTAddA.lua"),
        (r"lua\AI\V2_TESTAddB.lua", "AI/V2_TESTAddB.lua"),
        ("AI.V2_TESTAddC", "AI/V2_TESTAddC.lua"),
    ):
        ET.SubElement(scripts, "Entry").text = entry
        files[LUA + path] = b"-- V2_TEST: additional server script, no actions.\n"
    files[CONFIG] = xml_bytes(root)


def _duty_import(files, script, sha, marker):
    """Preserve the entire private stock program and add one uniquely attributable final lookup."""
    stock = (WORK / "game/ModTools/src/lua/lua/AI" / script).read_bytes()
    require(digest(stock) == sha)
    files[LUA + "AI/" + script] = stock + f"\nrequire('AI.{marker}')\n".encode("ascii")
    files[LUA + f"AI/{marker}.lua"] = b"-- V2_TEST: passive tactical import; no callbacks or changes.\n"


def duty_archive(rev, out, validate):
    """One passive Belleau run for the server, data, alternate XML and direct commander routes."""
    files = _wallet_files(rev)
    _duty_scripts(files)
    for profile, sha in DUTY_DATA.items():
        _duty_import(files, f"data/{profile}.lua", sha, "V2_TEST" + profile)
    template = _personalities(silent=True)
    for folder, name in (("Art/XML", "Art"), ("XML", "Flat")):
        script = f"V2_TEST{name}.lua"
        files[f"Data/{folder}/AIDefaultPersonalities.xml"] = template.replace(b"V2_TESTSilent.lua", script.encode())
        files[LUA + "AI/" + script] = b"require('AI.TGWAI')\n"
    # Only the uniquely named XML alternatives can delegate to the tactical entry.
    _duty_import(files, "TGWAI.lua", ENTRY_SOURCES["lua/lua/AI/TGWAI.lua"], "V2_TESTDuty")
    _test_identity(
        files,
        "duty",
        "Observe tactical script loading. Belleau skirmish only. Never play a campaign.",
        "AI   /   DUTY",
        "BELLEAU    /    SKIRMISH ONLY",
    )
    return _test_archive(rev, out, files, "duty", validate)


def approach_archive(rev, out, validate):
    """Seal one passive German defence reader, no map or strategic script overrides."""
    modules = (*CORE_MODULES, "Mechanics/block", "Mechanics/blockData", "Reserve", "Picket")
    entry = "tools/lua/V2_TESTApproach.lua"
    blobs = snapshot(rev, [entry, "mod/" + META, *(f"mod/{LUA}V2/{m}.lua" for m in modules)])
    delegate = blobs.pop(entry)
    files = {path.removeprefix("mod/"): data for path, data in blobs.items()}
    files[CONFIG] = xml_bytes(ET.fromstring("<ModConfigs><ModConfig/></ModConfigs>"))
    files["Data/XML/AIDefaultPersonalities.xml"] = _personalities(silent=True).replace(
        b"V2_TESTSilent.lua", b"V2_TESTApproach.lua"
    )
    files[LUA + "AI/V2_TESTApproach.lua"] = delegate
    # Only first-use lookups are evidence. Never synthesize filenames from game state.
    stages = (
        "delegate_failed load install_failed ready eligible excluded paid unmatched mismatch overlap interrupted "
        "opening_fault purchase_fault decision_fault receipt_fault guard quiet divided covered breach race shadow"
    )
    for stage in stages.split():
        files[LUA + f"AI/V2_TEST_{stage}.lua"] = b"-- V2_TEST: passive decision receipt.\n"
    _test_identity(files, "approach", "Observe German reserves. Fresh Allies 1916 only.", "HQ   /   SHADOW")
    return _test_archive(rev, out, files, "approach", validate)


def _silent_opponent(files):
    """Isolate the skirmish from enemy orders without changing the map or strategic binding."""
    extra = {
        "Data/XML/AIDefaultPersonalities.xml": _personalities(silent=True),
        LUA + "AI/V2_TESTSilent.lua": b"-- V2_TEST: intentionally no tactical commander.\n",
    }
    require(set(map(str.casefold, extra)).isdisjoint(map(str.casefold, files)))
    files.update(extra)


def silent_archive(rev, out, validate):
    """Test the tactical binding with a nonempty file containing NO executable Lua."""
    files = _wallet_files(rev)
    _silent_opponent(files)
    _test_identity(
        files,
        "silent",
        "Testing an empty opponent script. Belleau skirmish only. Never play a campaign.",
        "AI   /   SILENT",
        "BELLEAU    /    SKIRMISH ONLY",
    )
    return _test_archive(rev, out, files, "silent", validate)


def wallet_archive(rev, out, validate):
    """Add only a TEST HUD reader to the sealed single-field Belleau skirmish."""
    files = _wallet_files(rev)
    meta = ET.fromstring(files[META])
    meta.find("ModInfo/Name").text = "V2_TEST wallet"
    meta.find("ModInfo/Description").text = "TEST ONLY. Belleau starting budgets. Stock opponent."
    files[META] = xml_bytes(meta)
    image, _, caption = manager_frame()
    caption(80, 330, 92, "TEST ONLY", "#e9bc75")
    caption(80, 470, 56, "BELLEAU   /   WALLET")
    files[ART] = manager_jpeg(image)
    return _test_archive(rev, out, files, "wallet", validate)


def route_archive(rev, out, lua, *, march=False, flank=False):
    """Seal a private skirmish route or observe reserves on a six-layer campaign map."""
    kit = import_module("tools.maps.mapformat.route")
    src = WORK / "game/ModTools/src"
    require(not (march and flank))
    if flank:
        advance = import_module("tools.maps.mapformat.advance")
        files, args = advance.battle(
            rev,
            WORK / "flank",
            src,
            base="maps/ornes/",
            registration=("Data/XML/V2_Flank.xml", "Data/Text/V2_Flank.tsv"),
        )
        name, title, description = (
            "flank",
            "DEPTH 2   /   ORNES",
            "Send a British company around the ponds. Skirmish only.",
        )
    else:
        files, args = kit.assemble(rev, WORK / "route", src)
        name, title, description = "route", "INFANTRY   /   CROSSING", "Track one British company in a skirmish."
        if march:
            _silent_opponent(files)
            name, title = "march", "INFANTRY   /   MARCH"
            description = "Empty opponent. Bezonvaux skirmish only. Never play a campaign."
    _test_identity(
        files,
        name,
        description,
        title,
        "THIONVILLE    /    SKIRMISH ONLY",
    )

    def validate(root):
        kit.replay(lua, root, src, args)

    return _test_archive(rev, out, files, name, validate)


def railheads_stock(src):
    """Volunteers must give two home corps before we redirect the first one."""
    root = src / "xml/Objects"
    tech = ET.parse(root / "Strategic/Strategic_Tech_Tree_Objects.xml")
    (unlock,) = tech.findall("ObjectTypeClass[@Name='TECH_NODE_Recruitment_Drive_1']/TechTreeNodeComponent")
    _stock_xml(unlock, "UnlockPointCost", "<UnlockPointCost>1</UnlockPointCost>")
    _stock_xml(
        unlock,
        "FactionCorpsTypesSpawned",
        "<FactionCorpsTypesSpawned><entry><Faction>Faction1_Strategic</Faction><Types>"
        "<entry>CORPS_British_Base</entry><entry>CORPS_French_Base</entry></Types></entry>"
        "<entry><Faction>Faction2_Strategic</Faction><Types>"
        "<entry>CORPS_German_Base</entry><entry>CORPS_German_Base</entry></Types></entry></FactionCorpsTypesSpawned>",
    )
    corps = ET.parse(root / "Misc/Corps_Objects.xml")
    for nation, home in (("British", 58), ("French", 1), ("German", 31)):
        (unit,) = corps.findall(f"ObjectTypeClass[@Name='CORPS_{nation}_Base'][@Classification='Corps']/CorpsComponent")
        tag = "StartingStrategicRegion"
        _stock_xml(unit, tag, f"<{tag}>Strategic_Region_{home}</{tag}>")


def sidings_stock(src):
    """Verify Depot I, both build lists, Sourced Materials and all three canteen bonuses."""
    depot_stock(src)
    objects = ET.parse(src / "xml/Objects/Strategic_Objects/Strategic_Structure_Objects.xml")
    for level, morale in enumerate((10, 25, 40), 1):
        (component,) = objects.findall(
            f"ObjectTypeClass[@Name='STRATEGIC_STRUCTURE_Canteen_0{level}']/StrategicStructureComponent"
        )
        for tag, value in {
            "Category": "Canteen",
            "Level": str(level),
            "RegionSupplyCapModifier": "0",
            "RequiresTechTreeUnlock": "true",
            "TurnsToBuild": "0",
            "CarePackageCostReduction": f"0.{level}",
            "ConstructionBonusRegionMaxMoraleModifier": str(morale),
        }.items():
            _stock_xml(component, tag, f"<{tag}>{value}</{tag}>")


def siege_stock(src):
    """Only ship the test if neither kind of siege train already brings combat supply."""
    corps = ET.parse(src / "xml/Objects/Misc/Corps_Objects.xml")
    for side in ("Allied", "CP"):
        (unit,) = corps.findall(f"ObjectTypeClass[@Name='CORPS_{side}_Siege_Artillery_Base']")
        _stock_xml(
            unit, "CorpsComponent/RegionSupplyCapModifier", "<RegionSupplyCapModifier>0</RegionSupplyCapModifier>"
        )


def reserve_stock(src):
    """Refuse a shifted tier table or an existing early movement bonus."""
    (constants,) = ET.parse(src / "xml/GameConstants.xml").findall("GameConstantsClass")
    for suffix, values in {
        "Tiers": "3",
        "CostResources": "<entry>600</entry>" * 3,
        "BonusCorpsMovements": "<entry>false</entry>" * 2 + "<entry>true</entry>",
        "MaxMoraleGains": "<entry>0</entry><entry>10</entry><entry>20</entry>",
    }.items():
        tag = "StrategicPurchaseCarePackage" + suffix
        _stock_xml(constants, tag, f"<{tag}>{values}</{tag}>")


AIR_I = "STRATEGIC_STRUCTURE_Air_Field_01"


def bombers_stock(src):
    """Pin stock bomber anti-structure abilities: WeaponAbilityComponent present, spread unset."""
    xml = src / "xml/Objects/Units"
    targets = (
        ("Allies/Unit_AIR_British_HandleyPage_00.xml", "Bomber_Anti_Structure_Attack_Ability"),
        ("CentralPowers/Unit_AIR_German_GothaGIV_00.xml", "German_Bomber_Anti_Structure_Attack_Ability"),
    )
    for rel, ability in targets:
        tree = ET.parse(xml / rel)
        (weapon,) = tree.findall(f"ObjectTypeClass[@Name='{ability}']/WeaponAbilityComponent")
        _stock_xml(weapon, "TypeOfDamage", "<TypeOfDamage>Damage_Explosive</TypeOfDamage>")
        _stock_xml(weapon, "AoEDamage", "<AoEDamage>200 + SourceAttribute.GenericEffectValue1</AoEDamage>")
        require(weapon.find("VolleySpreadRandomOffset") is None)
        require(weapon.find("VolleySpreadRandomDice") is None)


BOMBERS_GUIDE = "docs/tests/bombers.md"
MODSETTINGS_GUIDE = "docs/tests/mod-settings.md"


def bombers_archive(rev, out, validate):
    """Seal an isolated Skirmish TEST kit carrying only the V2_Bombers.xml spread override."""
    xml_path = "Data/XML/V2_Bombers.xml"
    source = snapshot(rev, ["mod/" + META, "mod/" + xml_path])
    links = ET.Element("ModConfigs")
    config = ET.SubElement(links, "ModConfig")
    ET.SubElement(ET.SubElement(config, "AdditionalGameObjectXMLFiles"), "Entry").text = "V2_Bombers.xml"
    files = {META: source["mod/" + META], CONFIG: xml_bytes(links), xml_path: source["mod/" + xml_path]}
    _test_identity(
        files,
        "bombers",
        "Verify bomber anti-structure spread (900/3) on both sides in Skirmish.",
        "BOMBER SPREAD",
        "AIR    /    SKIRMISH",
    )
    return _test_archive(rev, out, files, "bombers", validate)


def modsettings_archive(rev, out, validate):
    """Seal an isolated Mod Settings TEST kit with shipped UI/Registry plus TEST-only ProbeA/ProbeB."""
    labels_path = "Data/Text/V2_ModSettings.tsv"
    mod_lua = (
        LUA + "SetupEmptyUI.lua",
        LUA + "ModSettings/Registry.lua",
        LUA + "ModSettings/ModStore.lua",
        LUA + "ModSettings/Server.lua",
        LUA + "UI/V2_UiCommon.lua",
        LUA + "UI/V2_ModSettingsUI.lua",
        LUA + "UI/V2_DllModsUI.lua",
    )
    probe_a = "tools/lua/V2_TESTModSettingsProbeA.lua"
    probe_b = "tools/lua/V2_TESTModSettingsProbeB.lua"
    source = snapshot(rev, ["mod/" + META, "mod/" + labels_path, *("mod/" + p for p in mod_lua), probe_a, probe_b])
    labels = {
        **fallback_labels(source["mod/" + labels_path]),
        "TEXT_V2_TEST_MODSETTINGS": "V2 TEST: Mod Settings",
        "TEXT_V2_TEST_MODSETTINGS_DESC": "Probe B skirmish for Mod Settings RPC verification.",
    }
    inst_root = ET.Element("Instances")
    inst = ET.SubElement(
        inst_root,
        "Instance",
        Name="V2_TEST_MODSETTINGS",
        Variant="Base_SimpleRTS_Skirmish_Instance",
    )
    for tag, attrs, value in (
        ("IsDeveloper", {}, "false"),
        ("IsMultiplayerMap", {}, "false"),
        ("LocationNameTextID", {}, "TEXT_V2_TEST_MODSETTINGS"),
        ("LocationDescriptionTextID", {"network": "client"}, "TEXT_V2_TEST_MODSETTINGS_DESC"),
        ("LuaMapScriptName", {}, r"lua\MapScripts\V2_TESTModSettingsProbeB.lua"),
        ("MapFileName", {}, "FAR_20x22_MAP_04_1918.ted"),
        ("ServerObjectFileName", {}, "FAR_20x22_MAP_04_000_ALLIED_CTRL.sob"),
        ("ArtServerObjectFileName", {}, "FAR_20x22_MAP_04_1918.sob"),
        ("PassabilityFilePrefix", {}, "FAR_20x22_MAP_04_SHARED"),
        ("MPSkirmishAttackerFaction", {}, "Faction1"),
        ("MPSkirmishDefenderFaction", {}, "Faction2"),
        ("MPSkirmishTechLevel", {}, "2"),
        ("PreviewLoadingTextureName", {}, "FAR_20x22_MAP_04_1918.tga"),
    ):
        ET.SubElement(inst, tag, attrs).text = value
    ET.SubElement(ET.SubElement(inst, "LoadingTextureNames"), "Entry").text = "Empty.tga"
    ET.SubElement(ET.SubElement(inst, "RandomLoadingTextIDs"), "Entry").text = "TEXT_V2_TEST_MODSETTINGS_DESC"
    flag_pos = ET.SubElement(inst, "MapFlagPosition", {"network": "client"})
    ET.SubElement(flag_pos, "X").text = "187"
    ET.SubElement(flag_pos, "Y").text = "421"
    inst_xml = "Data/XML/V2_TEST_ModSettings.xml"
    links = ET.Element("ModConfigs")
    config = ET.SubElement(links, "ModConfig")
    ET.SubElement(ET.SubElement(config, "AdditionalInstancesXMLFiles"), "Entry").text = "V2_TEST_ModSettings.xml"
    witness_tags = (
        "bool_btn_mouse_on",
        "bool_btn_signal",
        "slot_early_scene",
        "slot_early_rebuilding",
        "slot_early_in_change",
        "slot_early_no_fn",
        "bool_on_change",
        "before_net_set",
        "net_no_api",
        "net_rate_drop",
    )
    witness_hook = (
        b"\nlocal _v2_ms_seen = {}\n"
        b"require('UI.V2_ModSettingsUI').attach_trace(function(tag)\n"
        b"    if type(tag) == 'string' and not _v2_ms_seen[tag] then\n"
        b"        local ok, res = pcall(require, 'ModSettings.Specs.V2_TESTMS_' .. tag)\n"
        b"        if ok and res == true then\n"
        b"            _v2_ms_seen[tag] = true\n"
        b"        end\n"
        b"    end\n"
        b"end)\n"
    )
    index_bytes = source[probe_a].replace(b"\nreturn spec", witness_hook + b"\nreturn spec", 1)
    files = {
        META: source["mod/" + META],
        CONFIG: xml_bytes(links),
        CSV: english_table(labels),
        inst_xml: xml_bytes(inst_root),
        **{p: source["mod/" + p] for p in mod_lua},
        LUA + "ModSettings/Specs/Index.lua": index_bytes,
        LUA + "MapScripts/V2_TESTModSettingsProbeB.lua": source[probe_b],
        **{f"{LUA}ModSettings/Specs/V2_TESTMS_{t}.lua": b"return true\n" for t in witness_tags},
    }
    _test_identity(
        files,
        "modsettings",
        "Verify integrated Options MODS tab (ProbeA front-end + ProbeB server RPC).",
        "MOD SETTINGS",
        "UI    /    OPTIONS TAB",
    )
    return _test_archive(rev, out, files, "modsettings", validate)


def rain_stock(src):
    """A single unlock, price and weather object for both campaign seats."""
    xml = src / "xml"
    _structure_lists(xml)
    base = xml / "Objects/Strategic"
    tree = ET.parse(base / "Strategic_Tech_Tree_Objects.xml")
    (tech,) = tree.findall("ObjectTypeClass[@Name='TECH_NODE_Air_Support_System_1']/TechTreeNodeComponent")
    _stock_xml(tech, "UnlockPointCost", "<UnlockPointCost>1</UnlockPointCost>")
    _stock_xml(tech, "FactionBuildableTypesUnlocked", _unlocks(base=AIR_I))
    buildings = ET.parse(xml / "Objects/Strategic_Objects/Strategic_Structure_Objects.xml")
    (building,) = buildings.findall(f"ObjectTypeClass[@Name='{AIR_I}']")
    _stock_xml(building, "StrategicStructureComponent/Category", "<Category>Airfield</Category>")
    _stock_xml(
        building, "StrategicStructureComponent/UpgradesTo", "<UpgradesTo>STRATEGIC_STRUCTURE_Air_Field_02</UpgradesTo>"
    )
    _stock_xml(
        building,
        "AttributeDirectoryComponent/DynamicBaseValues/Entry[Key='StrategicPrice']/Value",
        "<Value><OverrideValue>500</OverrideValue></Value>",
    )
    weather = ET.parse(base / "Strategic_Region_Effects.xml")
    (rain,) = weather.findall(
        "ObjectTypeClass[@Name='Strategic_Region_Effect_Rainy_Season']/StrategicRegionEffectComponent"
    )
    require(rain.find("Limiters") is None)
    for tag in ("AffectsFactions", "AffectsFactionTypes"):
        entries = "".join(f"<entry>{k}</entry>" for k in (*DEPOT_FACTIONS, "Faction1", "Faction2"))
        _stock_xml(rain, tag, f"<{tag}>{entries}</{tag}>")


def rain_buyer(lua, root, src):
    """Run the original AI purchasing callback with and without a native offer."""
    buyer = "lua/lua/AI/TGWStrategicAI.lua"
    require(digest((src / buyer).read_bytes()) == ENTRY_SOURCES[buyer])
    subprocess.run([lua, "tools/lua/finish.lua", root, str(src / "lua") + "/", "rain"], cwd=ROOT, check=True)


def rain_rule(data):
    """Weather changes the initial order only, never upgrades or operating fields."""
    (change,) = ET.fromstring(data)
    require(
        change.tag == "ObjectTypeClass"
        and change.attrib == {"Name": "Strategic_Region_Effect_Rainy_Season", "Modify": ""}
    )
    require([node.tag for node in change] == ["EncyclopediaComponent", "StrategicRegionEffectComponent"])
    _stock_xml(
        change,
        "StrategicRegionEffectComponent",
        "<StrategicRegionEffectComponent><Limiters>"
        f"<BlocksStructureTypes><entry>{AIR_I}</entry></BlocksStructureTypes></Limiters></StrategicRegionEffectComponent>",
    )


def intel_stock(src):
    """Reject an existing limit for either seat or a competing setter on either unlock."""
    xml = src / "xml/Objects"
    players = ET.parse(xml / "Misc/Players.xml")
    key = "MaxStartNewEspionageMissionsPerTurn"
    path = f"AttributeDirectoryComponent/DynamicBaseValues/Entry[Key='{key}']/Value"
    for role in ("HumanPlayer", "AIPlayer"):
        (player,) = players.findall(f"ObjectTypeClass[@Name='{role}']")
        _stock_xml(player, path, "<Value><OverrideValue>-1</OverrideValue></Value>")
    tree = ET.parse(xml / "Strategic/Strategic_Tech_Tree_Objects.xml")
    for tech, state in (("Intelligence_Warfare_1", "IntWarfare_1"), ("Regional_Espionage_1", "RegionEsp_1")):
        (node,) = tree.findall(f"ObjectTypeClass[@Name='TECH_NODE_{tech}']/TechTreeNodeComponent")
        require(node.find("SetPlayerAttributes") is None)
        _stock_xml(
            node, "AppliedPlayerStates", f"<AppliedPlayerStates><entry>TECH_WSTG_{state}</entry></AppliedPlayerStates>"
        )
        _stock_xml(node, "UnlockPointCost", "<UnlockPointCost>1</UnlockPointCost>")


def turn_stock(src):
    """Pin the inherited price, opposite brushes and exact options being replaced."""
    tree = ET.parse(src / "xml/Objects/Prototype_Test/Trench_Firing_Basic.xml")
    base = "Firing_Trench_Basic"
    (south,) = tree.findall(f"ObjectTypeClass[@Name='{base}']")
    (north,) = tree.findall(f"ObjectTypeClass[@Name='{base}_03']")
    require(north.get("Variant") == base)
    require(north.find("StructureConstructionComponent") is None and north.find("AttributeDirectoryComponent") is None)
    _stock_xml(south, "StructureConstructionComponent/InitialPrice", "<InitialPrice>2</InitialPrice>")
    _stock_xml(
        south,
        "AttributeDirectoryComponent/DynamicBaseValues/Entry[Key='TacticalPrice']/Value",
        "<Value><OverrideValue>2</OverrideValue></Value>",
    )
    for node, suffix in ((south, "04"), (north, "01")):
        _stock_xml(node, "BrushComponent/BrushName", f"<BrushName>Trench_Firing_Basic_{suffix}</BrushName>")
    _stock_xml(
        north,
        "StructureComponent/UpgradesIntoList",
        '<UpgradesIntoList overwrite=""><Entry>Trench_Triangle_Test_03</Entry>'
        "<Entry>Firing_Trench_Advanced_03</Entry></UpgradesIntoList>",
    )


def _allied_files(rev, rule, binding_name):
    name = _allied_instance()
    event = f"Data/XML/V2_{rule.title()}.xml"
    entry = f"Data/XML/V2_{binding_name}.xml"
    label_source = f"mod/Data/Text/V2_{rule.title()}.tsv"
    modules = (*CORE_MODULES, f"Mechanics/{rule}", f"Mechanics/{rule}Data")
    if rule == "bread":
        modules += ("Mechanics/luxury",)
    paths = [META, entry, LUA + f"MapScripts/V2_{rule.title()}.lua", *(f"{LUA}V2/{m}.lua" for m in modules)]
    paths.append(event)
    blobs = snapshot(rev, [label_source, *("mod/" + path for path in paths)])
    files = {path: blobs["mod/" + path] for path in paths}
    (binding,) = ET.fromstring(files[entry])
    require(binding.attrib == {"Name": name, "Modify": ""})
    require(binding.findtext("LuaMapScriptName") == rf"lua\MapScripts\V2_{rule.title()}.lua")
    require([node.tag for node in binding] == ["LuaMapScriptName"])
    links = ET.Element("ModConfigs")
    config = ET.SubElement(links, "ModConfig")
    for group, key in (("AdditionalGameObjectXMLFiles", event), ("AdditionalInstancesXMLFiles", entry)):
        ET.SubElement(ET.SubElement(config, group), "Entry").text = Path(key).name
    files[CONFIG] = xml_bytes(links)
    files[CSV] = english_table(fallback_labels(blobs[label_source]))
    return files


REGION_DIGEST = "6596fdc3608a196a2b7a29ae430171b008e95315afd39111362e373149b59ad1"
REGION_COUNT, TOWN_COUNT, OPEN_DEPOTS = 149, 105, 21


def _commission_towns(root):
    require(root.tag == "Regions" and len(root) == REGION_COUNT)
    towns = []
    existing = set()
    for node in root:
        region = int(node.get("Id"))
        require(node.tag == "Region" and region not in existing)
        existing.add(region)
        name = node.findtext("ObjectTypeName").strip()
        if name == f"Spacer_Region_{region}":
            continue
        require(name == f"Strategic_Region_{region}")
        if region in (8, 34):
            require(
                node.findtext("StartingOwnerFaction").strip() == DEPOT_FACTIONS[0]
                and node.find("StartingStructures") is None
            )
        towns.append(region)
    require(len(towns) == TOWN_COUNT and {8, 34} <= set(towns))
    return sorted(towns)


def _commission_start(src):
    depot_stock(src)
    stock = (src / "xml/Strategic/Regions_1916.xml").read_bytes()
    require(stock.count(DEPOT_ID.encode()) == OPEN_DEPOTS and digest(stock) == REGION_DIGEST)
    instances = ET.parse(src / "xml/Instances.xml")
    (start,) = instances.findall("Instance[@Name='CAMPAIGN_STRATEGIC_ALLIES_01']/StartingTechMap")
    # The working I must net to zero for either player. Check both unlocks before sealing.
    require(len(start) == len(DEPOT_FACTIONS))
    for faction in DEPOT_FACTIONS:
        (faction_tech,) = start.findall(f"Entry[Key='{faction}']/Value")
        tech = [node.text.strip() for node in faction_tech.findall("Entry")]
        require(tech.count(DEPOT_TECH) == 1 and tech.count("TECH_NODE_Sourced_Materials_1") == 1)
    return _commission_towns(ET.fromstring(stock))


def commission_archive(rev, out, validate):
    """Pay for the works first. Preserve all already-open depots in the private Allied start."""
    files = _allied_files(rev, "commission", "Works")
    towns = _commission_start(WORK / "game/ModTools/src")
    objects = "Data/XML/V2_Commission.xml"
    tree = ET.fromstring(files[objects])
    tree.extend(ET.fromstring(f"<ObjectTypeList>{_depot_access(WORKS_ID)}</ObjectTypeList>"))
    files[objects] = xml_bytes(tree)
    key = LUA + "V2/Mechanics/commissionData.lua"
    controls = b"{ 8, 34 }"
    require(files[key].count(controls) == 1)
    files[key] = files[key].replace(controls, ("{ " + ", ".join(map(str, towns)) + " }").encode())
    _test_identity(
        files,
        "commission",
        "Pay for the site now. Open it two turns later at no extra cost.",
        "DEPOT WORKS",
        "ALLIED    /    1916",
    )
    return _test_archive(rev, out, files, "commission", validate)


FRONTS_DIGEST = "d17ca7a01586585bd83e8b002f27fb600e47bb222e746be2beffbc3e58c8acdf"


def _upkeep_rows(root, edges):
    """Bill each exposed town only once. No seed data overrides live ownership."""
    towns = set(_commission_towns(root))
    regions = {int(node.get("Id")): node for node in root}
    rows = []
    for number, node in sorted(regions.items()):
        if number not in towns:
            rows.append(f"'{number}:0:'")
            continue
        owner = DEPOT_FACTIONS.index(node.findtext("StartingOwnerFaction").strip()) + 1
        peers = sorted(b for a, b in edges if a == number and b in towns)
        require(peers and all(b != number and (b, number) in edges for b in peers))
        rows.append(f"'{number}:{owner}:{','.join(map(str, peers))}'")
    return ("{ " + ", ".join(rows) + " }").encode()


def _upkeep_graph(xml):
    regions = (xml / "Strategic/Regions_1916.xml").read_bytes()
    require(digest(regions) == REGION_DIGEST)
    require(digest((xml / "Objects/Strategic/Strategic_Regions.xml").read_bytes()) == FRONTS_DIGEST)
    variant = import_module("tools.maps.variant")
    return _upkeep_rows(ET.fromstring(regions), variant.neighbours(xml))


LONGWY_LEAF = "FAR_20x25_MAP_02_V1_000_ALLIED_1916"
UPKEEP_INSTANCES = "78a3b6f3da2a713d2c16c84a1c3b047e3f4f25a1b753c6c67f4250b3bd73aa57"
UPKEEP_CONSTANTS = "ead6ff645727a4fd1fce3b16eaa40fb5a4482cc3fd50557ff95503dcf1700033"


def _upkeep_reports(source):
    """Keep the one stock-style pane intact; only the event and description keys differ."""
    root = ET.fromstring(source)
    (quote,) = root
    description = "EncyclopediaComponent/ObjectDescriptionTextID"
    require(quote.get("Name") == "EVENT_V2_UPKEEP_QUOTE")
    require(quote.findtext(description) == "TEXT_V2_UPKEEP_QUOTE")
    for tag in ("JUNE", "JUNE_LONGWY", "JUNE_METZ", "JULY", "JULY_LONGWY", "JULY_METZ", "STOP"):
        card = deepcopy(quote)
        card.set("Name", f"EVENT_V2_UPKEEP_{tag}")
        card.find(description).text = f"TEXT_V2_UPKEEP_{tag}"
        root.append(card)
    return xml_bytes(root)


def _upkeep_offer(rev, files, xml):
    """Keep native selection. Only Verdun attacks Longwy on this dated leaf in the pinned graph."""
    require(digest((xml / "Instances.xml").read_bytes()) == UPKEEP_INSTANCES)
    require(digest((xml / "GameConstants.xml").read_bytes()) == UPKEEP_CONSTANTS)
    entry = "Data/XML/V2_Quartermaster.xml"
    tree = ET.fromstring(files[entry])
    node = ET.SubElement(tree, "Instance", Name=LONGWY_LEAF, Modify="")
    ET.SubElement(node, "LuaMapScriptName").text = r"lua\MapScripts\V2_FrontA.lua"
    files[entry] = xml_bytes(tree)
    folder = LUA + "MapScripts/"
    scripts = (TEST_SCRIPT, TEST_OFFER, "mod/" + folder + "V2_FrontA.lua", "mod/" + folder + "V2_Front.lua")
    for script, body in snapshot(rev, scripts).items():
        files[folder + Path(script).name] = body
    files[folder + "V2_FrontA.lua"] += (
        b"require('MapScripts.V2_TESTFinish')('longwy',11,require('MapScripts.V2_TESTOffer'))\n"
    )


def upkeep_archive(rev, out, validate):
    """Two bills, one changed line. TEST surrender on the Longwy leaf only."""
    files = _allied_files(rev, "upkeep", "Quartermaster")
    key = LUA + "V2/Mechanics/upkeepData.lua"
    stub = b"{ '1:1:2', '2:2:1', '3:0:' }"
    require(files[key].count(stub) == 1)
    xml = WORK / "game/ModTools/src/xml"
    files[key] = files[key].replace(stub, _upkeep_graph(xml))
    _upkeep_offer(rev, files, xml)
    reports = "Data/XML/V2_Upkeep.xml"
    files[reports] = _upkeep_reports(files[reports])
    _test_identity(
        files,
        "upkeep",
        "Compare Longwy with Metz. TEST surrender offer on Longwy only.",
        "FRONTLINE UPKEEP",
        "ALLIED    /    1916",
    )
    return _test_archive(rev, out, files, "upkeep", validate)


def add_campaign_rules(rev, files, kits):
    """Register the tested native records and captions, not the private campaign wrappers."""
    kits = tuple(kits)
    require(kits and set(kits) <= {"intel", "rain", "railheads", "trials"})
    names = [f"V2_{kit.capitalize()}" for kit in kits]
    paths = [(f"Data/XML/{name}.xml", f"mod/Data/Text/{name}.tsv") for name in names]
    source = snapshot(rev, [path for xml, text in paths for path in ("mod/" + xml, text)])
    config = ET.fromstring(files[CONFIG])
    (group,) = config.findall("ModConfig/AdditionalGameObjectXMLFiles")
    taken = {Path(key).name.casefold() for key in files}
    taken.update(entry.text.strip().casefold() for entry in group)
    table = rows(files)
    additions = {}
    for xml, captions in paths:
        leaf = Path(xml).name
        require(leaf.casefold() not in taken)
        taken.add(leaf.casefold())
        ET.SubElement(group, "Entry").text = leaf
        additions[xml] = source["mod/" + xml]
        labels = rows({CSV: english_table(fallback_labels(source[captions]))})
        require(table[0] == labels[0])
        table.extend(labels[1:])
    require(len({row[0].casefold() for row in table[1:]}) == len(table) - 1)
    files.update({**additions, CONFIG: xml_bytes(config), CSV: encode_rows(table)})


def add_intel(rev, files):
    """Register Agent Housing once, preserving every event and translated text row."""
    add_campaign_rules(rev, files, ("intel",))


def amiens_archive(rev, out, validate):
    """Check both new June receipts and the matching research hint in one launch, without engine support."""
    files = _allied_files(rev, "bread", "Bakers")
    add_intel(rev, files)
    _test_identity(
        files, "amiens", "Follow the May choice into June. Inspect Agent Housing.", "AMIENS", "ALLIED    /    1916"
    )
    return _test_archive(rev, out, files, "amiens", validate)


def bread_archive(rev, out, validate):
    """One stock campaign script binding and one native event, with no reward code in Lua."""
    files = _allied_files(rev, "bread", "Bakers")
    _test_identity(
        files,
        "bread",
        "Choose how to feed Amiens after the opening reports.",
        "BREAD FOR AMIENS",
        "ALLIED    /    1916",
    )
    return _test_archive(rev, out, files, "bread", validate)


def campaign_archive(rev, out, validate, *, kit):
    """Isolate one native campaign rule, with no commander or campaign override."""
    description, title, subject = {
        "rain": ("Rain blocks new airfields. Start a fresh 1916 campaign.", "WATERLOGGED", "AIRFIELDS"),
        "reserve": ("Buy an extra corps move with a Care Package.", "RESERVE TRAINS", "GOLD"),
        "intel": ("Spend a research point to scout a second front.", "AGENT HOUSING", "ESPIONAGE"),
        "railheads": ("Send Volunteers to Abbeville or Ghent with one Research Point.", "RAILHEADS", "VOLUNTEERS"),
        "sidings": ("Build a canteen for 100 more Supply Pipeline in its region.", "RATION SIDINGS", "SUPPLY"),
        "siege": ("Move 120 Combat Supply with your siege artillery.", "SIEGE TRAINS", "ARTILLERY"),
        "trials": (
            "Deploy two regular French or German infantry companies for one Research Point.",
            "FIELD TRIALS",
            "RESEARCH",
        ),
        "turn": (
            "Basic trench, arrows up: try Upgrade: 1 to point them down.",
            "PAID TURN",
            "TRENCHES",
        ),
    }[kit]
    stem = kit.capitalize()
    labels = f"Data/Text/V2_{stem}.tsv"
    groups = {"AdditionalGameObjectXMLFiles": f"V2_{stem}.xml"}
    if kit == "reserve":
        groups["AdditionalGameConstantsXMLFiles"] = "V2_Transport.xml"
    paths = ["Data/XML/" + name for name in groups.values()]
    source = snapshot(rev, ["mod/" + path for path in (META, labels, *paths)])
    links = ET.Element("ModConfigs")
    config = ET.SubElement(links, "ModConfig")
    for group, name in groups.items():
        ET.SubElement(ET.SubElement(config, group), "Entry").text = name
    files = {
        META: source["mod/" + META],
        CONFIG: xml_bytes(links),
        CSV: english_table(fallback_labels(source["mod/" + labels])),
        **{path: source["mod/" + path] for path in paths},
    }
    year = 1914 if kit in {"turn", "trials"} else 1916
    _test_identity(files, kit, description, title, f"{subject}    /    {year} CAMPAIGN")
    return _test_archive(rev, out, files, kit, validate)


def layers_archive(rev, out):
    """Seal the checked Skirmish sample edits with their original script and pathing bindings."""
    kit = import_module("tools.maps.mapformat.carriage")
    return _test_archive(rev, out, kit.files(WORK / "game"), "layers", kit.check)


def ground_archive(rev, out, lua, *, dig=False):
    """Seal only the scheduled pair or player-dig control, with its own guide and extracted-script replay."""
    kit = import_module("tools.maps.mapformat.edge")
    src = WORK / "game/ModTools/src"
    files = kit.files(rev, src, dig=dig)

    def validate(root):
        kit.replay(lua, root, src, dig=dig)

    return _test_archive(rev, out, files, "dig" if dig else "ground", validate)


def _test_archive(rev, out, files, name, validate):
    guide = {
        "campaign-march": "docs/tests/march.md",
        "route": ROUTE_GUIDE,
        "sites": SITES_GUIDE,
        "joints": JOINTS_GUIDE,
        "drill": DRILL_GUIDE,
        "upkeep": UPKEEP_GUIDE,
        "bread": BREAD_GUIDE,
        "amiens": AMIENS_GUIDE,
        "commission": COMMISSION_GUIDE,
        "token": TOKEN_GUIDE,
        "c1": REVISIT_GUIDE,
        "c3": ADVANCE_GUIDE,
        "landing": LANDING_GUIDE,
        "network": LANDING_GUIDE,
        "holdline": HOLDLINE_GUIDE,
        "occupation": OCCUPATION_GUIDE,
        "verdun": VERDUN_GUIDE,
        "ornes": ORNES_GUIDE,
        "about": "docs/tests/about-face.md",
        "recovery": RECOVERY_GUIDE,
        "c4": DAMAGE_GUIDE,
        "deepfront": ENTRENCH_GUIDE,
        "c5": LINE_GUIDE,
        "c6": RELOAD_GUIDE,
        "recreate": HELD_GUIDE,
        "carry": CARRY_GUIDE,
        "c2": ROSTER_GUIDE,
        "switch": SWITCH_GUIDE,
        "omit": SWITCH_GUIDE,
        "salvage": SALVAGE_GUIDE,
        "offset": OFFSET_GUIDE,
        "sweep": OFFSET_GUIDE,
        "march": ROUTE_GUIDE,
        "flank": FLANK_GUIDE,
        "approach": APPROACH_GUIDE,
        "ai": MEASURE_GUIDE,
        "ai-stage1": STAGE1_AI_GUIDE,
        "ai-stage2": STAGE2_AI_GUIDE,
        "ai-stage5": STAGE5_AI_GUIDE,
        "ai-stage6": STAGE6_AI_GUIDE,
        "entry": ENTRY_GUIDE,
        "wallet": WALLET_GUIDE,
        "silent": SILENT_GUIDE,
        "duty": DUTY_GUIDE,
        "ground": GROUND_GUIDE,
        "dig": GROUND_GUIDE,
        **CAMPAIGN_GUIDES,
        "layers": LAYERS_GUIDE,
        "bombers": BOMBERS_GUIDE,
        "modsettings": MODSETTINGS_GUIDE,
        "ai-cheats": "docs/tests/ai-cheats.md",
        "heavy-return": "docs/tests/heavy-return.md",
        "held-ground": "docs/tests/held-ground.md",
        "hg-grid": "docs/tests/held-ground.md",
        "impacts": "docs/tests/impact-sample.md",
        "indian-crews": "docs/tests/indian-crews.md",
        "pimprez-return": "docs/tests/pimprez-return.md",
        "rain-showers": "docs/tests/rain-showers.md",
        "sappers": "docs/tests/sappers.md",
        "scars-look": "docs/tests/scars-look.md",
        "scars-stock": "docs/tests/scars-look-stock.md",
        "trench-shock": "docs/tests/trench-shock.md",
        "winter-fog": "docs/tests/winter-fog.md",
        "breach": "docs/tests/breach.md",
    }.get(name, TEST_GUIDE)

    def check(root):
        """Validate the extracted TEST kit before its harness runs."""
        require(_exact(root, files))
        validate(root)

    data = _manifest({TEST_ROOT + "/" + k: v for k, v in files.items()}, rev, guide)
    # Landing is the non-building control in the two-battle C3 family.
    family = "c3" if name in {"landing", "network"} else name
    return _seal(data, out, f"V2-TEST-{family}-{rev[:12]}.zip", check, TEST_ROOT)
