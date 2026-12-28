"""Seal the isolated 4-file stock-field Battle Scars Look TEST archive (surface FX only)."""

import os
import tempfile
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path

from tools.twwf import game_data
from tools.twwf import package as pkg

GUIDE = "docs/tests/scars-look-stock.md"
SURFACE_FX_XML = "Data/XML/V2_TESTScarsSurfaceFX.xml"
TARGET_GENERATOR = "Artillery_Area_Barrage_Explosion_Damage_Effect_Generator"
TARGET_EFFECT = "Artillery_Default_Explosion_Visual_Effect"
TARGET_EVENT = "SURFACEFX_Alt_Generic_Artillrey"
MUDDY_STATE = "TacticalMuddyGround"
BLOB_MATERIAL = "Shadowblob_Bump_Crater_01"
STOCK_FADEOUT = "60"
LOOK_FADEOUT = "0"
EXPECTED_FILES = tuple(sorted((pkg.META, pkg.CONFIG, pkg.ART, SURFACE_FX_XML)))
ENTRY_TAGS = ("Key", "Value")
VALUE_TAGS = ("ParticlesList", "ParticleMinEnergy", "TerrainBlob", "IgnoreFOW")
BLOB_TAGS = ("BlobMaterial", "Intensity", "Size", "SizeVariation", "IsRandomlyRotated", "FadeoutTime")


@dataclass(frozen=True)
class StockSurfaceSpec:
    """Verified stock DEFAULT fields copied for the single-event override."""

    particles: tuple[str, ...]
    min_energy: str
    blob_material: str
    intensity: str
    size: str
    size_variation: str
    randomly_rotated: str
    ignore_fow: str


def _leaf(elem: ET.Element, expected_tag: str) -> str:
    pkg.require(elem.tag == expected_tag and not elem.attrib and not list(elem))
    text = (elem.text or "").strip()
    pkg.require(bool(text))
    return text


def _exact_children(parent: ET.Element, expected_tags: tuple[str, ...]) -> tuple[ET.Element, ...]:
    pkg.require(not parent.attrib)
    children = tuple(parent)
    pkg.require(tuple(child.tag for child in children) == expected_tags)
    return children


def _parse_default_value(root: ET.Element, event_name: str, *, require_modify: bool) -> tuple[StockSurfaceSpec, str]:
    pkg.require(root.tag == "SurfaceEffects" and not root.attrib)
    events = root.findall(f"SurfaceFXEventClass[@Name='{event_name}']")
    pkg.require(len(events) == 1)
    ev = events[0]
    expected_attrib = {"Name": event_name, "Modify": ""} if require_modify else {"Name": event_name}
    pkg.require(ev.attrib == expected_attrib)
    if require_modify:
        pkg.require(len(list(root)) == 1)
    (settings,) = list(ev)
    pkg.require(settings.tag == "Settings")
    (entry,) = _exact_children(settings, ("Entry",))
    key_el, val_el = _exact_children(entry, ENTRY_TAGS)
    pkg.require(_leaf(key_el, "Key") == "DEFAULT")
    plist_el, energy_el, blob_el, fow_el = _exact_children(val_el, VALUE_TAGS)
    pkg.require(not plist_el.attrib)
    particles = tuple(_leaf(item, "entry") for item in plist_el)
    pkg.require(bool(particles))
    mtl_el, int_el, sz_el, var_el, rot_el, fade_el = _exact_children(blob_el, BLOB_TAGS)
    spec = StockSurfaceSpec(
        particles=particles,
        min_energy=_leaf(energy_el, "ParticleMinEnergy"),
        blob_material=_leaf(mtl_el, "BlobMaterial"),
        intensity=_leaf(int_el, "Intensity"),
        size=_leaf(sz_el, "Size"),
        size_variation=_leaf(var_el, "SizeVariation"),
        randomly_rotated=_leaf(rot_el, "IsRandomlyRotated"),
        ignore_fow=_leaf(fow_el, "IgnoreFOW"),
    )
    return spec, _leaf(fade_el, "FadeoutTime")


def check_stock(src: Path) -> StockSurfaceSpec:
    """Pin stock Clear-Summer Heavy Barrage -> SURFACEFX_Alt_Generic_Artillrey chain."""
    gen_root = ET.parse(src / "xml/Effects/Artillery_Cast_Ability_Generators.xml").getroot()
    (gen_node,) = gen_root.findall(f"EffectGeneratorTypeClass[@Name='{TARGET_GENERATOR}']")
    dry_entries = [
        row
        for row in gen_node.findall("./GeneratorEntryTypes/entry")
        if (row.findtext("EffectName") or "").strip() == TARGET_EFFECT
    ]
    pkg.require(len(dry_entries) == 1)
    excluded = {
        (state.text or "").strip() for state in dry_entries[0].findall("./ObjectStateChecks/Entry/ExcludedStates/Entry")
    }
    pkg.require(MUDDY_STATE in excluded)

    (eff_node,) = gen_root.findall(f"EffectTypeClass[@Name='{TARGET_EFFECT}']")
    surface_names = [(node.text or "").strip() for node in eff_node.findall("./ComponentTypes/Entry/SurfaceFXName")]
    pkg.require(surface_names == [TARGET_EVENT])

    sfx_root = ET.parse(src / "xml/SurfaceFX.xml").getroot()
    spec, fadeout = _parse_default_value(sfx_root, TARGET_EVENT, require_modify=False)
    pkg.require(spec.blob_material == BLOB_MATERIAL and fadeout == STOCK_FADEOUT)

    mtl_root = ET.parse(src / "xml/ShadowBlobMaterials.xml").getroot()
    (mtl_node,) = mtl_root.findall(f"ShadowBlobMtl[@Name='{BLOB_MATERIAL}']")
    stacking = mtl_node.find(".//IsAffectedByStackingRestriction")
    pkg.require(stacking is None or (stacking.text or "").strip().lower() in ("false", "0"))
    return spec


def surface_fx_xml(spec: StockSurfaceSpec) -> bytes:
    """Emit the single-event SurfaceEffects override preserving every stock sibling field."""
    root = ET.Element("SurfaceEffects")
    ev = ET.SubElement(root, "SurfaceFXEventClass", Name=TARGET_EVENT, Modify="")
    entry = ET.SubElement(ET.SubElement(ev, "Settings"), "Entry")
    ET.SubElement(entry, "Key").text = "DEFAULT"
    val = ET.SubElement(entry, "Value")
    plist = ET.SubElement(val, "ParticlesList")
    for alo in spec.particles:
        ET.SubElement(plist, "entry").text = alo
    ET.SubElement(val, "ParticleMinEnergy").text = spec.min_energy
    blob = ET.SubElement(val, "TerrainBlob")
    ET.SubElement(blob, "BlobMaterial").text = spec.blob_material
    ET.SubElement(blob, "Intensity").text = spec.intensity
    ET.SubElement(blob, "Size").text = spec.size
    ET.SubElement(blob, "SizeVariation").text = spec.size_variation
    ET.SubElement(blob, "IsRandomlyRotated").text = spec.randomly_rotated
    ET.SubElement(blob, "FadeoutTime").text = LOOK_FADEOUT
    ET.SubElement(val, "IgnoreFOW").text = spec.ignore_fow
    return pkg.xml_bytes(root)


def check_rule(xml_bytes: bytes, spec: StockSurfaceSpec) -> None:
    """Verify V2_TESTScarsSurfaceFX.xml alters only FadeoutTime -> 0 on TARGET_EVENT."""
    parsed, fadeout = _parse_default_value(ET.fromstring(xml_bytes), TARGET_EVENT, require_modify=True)
    pkg.require(parsed == spec and fadeout == LOOK_FADEOUT)


def payload(rev: str, spec: StockSurfaceSpec) -> dict[str, bytes]:
    """Assemble the isolated 4-file stock-field Battle Scars Look TEST payload."""
    source = pkg.snapshot(rev, ["mod/" + pkg.META])
    sfx_bytes = surface_fx_xml(spec)
    check_rule(sfx_bytes, spec)
    links = ET.Element("ModConfigs")
    config = ET.SubElement(links, "ModConfig")
    ET.SubElement(ET.SubElement(config, "AdditionalSurfaceFXXMLFiles"), "Entry").text = Path(SURFACE_FX_XML).name
    files = {
        pkg.META: source["mod/" + pkg.META],
        pkg.CONFIG: pkg.xml_bytes(links),
        SURFACE_FX_XML: sfx_bytes,
    }
    pkg._test_identity(
        files,
        "scars-stock",
        "Stock FAR_30X22_MAP_01 Late War look: permanent Heavy Barrage surface craters (FadeoutTime=0).",
        "SCARS STOCK",
        "STOCK LATE WAR    /    SURFACE FX ONLY",
    )
    pkg.require(tuple(sorted(files)) == EXPECTED_FILES)
    return files


def _validate_extracted(extracted_root: Path, stock_src: Path, spec: StockSurfaceSpec) -> None:
    game_data.check_xml(extracted_root, stock_src)
    check_rule((extracted_root / SURFACE_FX_XML).read_bytes(), spec)


def build() -> tuple[Path, str]:
    """Seal V2-TEST-scars-stock-<rev>.zip from one clean commit. No install or launch."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    stock_src = pkg.WORK / "game/ModTools/src"
    spec = check_stock(stock_src)
    commit_rev = pkg.revision(GUIDE)
    archive_files = payload(commit_rev, spec)
    stage_dir = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))
    return pkg._test_archive(
        commit_rev,
        stage_dir,
        archive_files,
        "scars-stock",
        lambda root: _validate_extracted(root, stock_src, spec),
    )
