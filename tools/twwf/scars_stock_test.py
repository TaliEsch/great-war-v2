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


def _text(parent: ET.Element, path: str) -> str:
    node = parent.find(path)
    pkg.require(node is not None)
    text = (node.text or "").strip()
    pkg.require(bool(text))
    return text


def _default_value(root: ET.Element, event_name: str, *, require_modify: bool) -> ET.Element:
    pkg.require(root.tag == "SurfaceEffects" and not root.attrib)
    events = root.findall(f"SurfaceFXEventClass[@Name='{event_name}']")
    pkg.require(len(events) == 1)
    ev = events[0]
    if require_modify:
        pkg.require(len(list(root)) == 1 and ev.attrib == {"Name": event_name, "Modify": ""})
    (settings,) = list(ev)
    pkg.require(settings.tag == "Settings" and not settings.attrib)
    (entry,) = list(settings)
    pkg.require(entry.tag == "Entry" and not entry.attrib)
    pkg.require(_text(entry, "Key") == "DEFAULT")
    val = entry.find("Value")
    pkg.require(val is not None)
    return val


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
    val = _default_value(sfx_root, TARGET_EVENT, require_modify=False)
    particles = tuple((e.text or "").strip() for e in val.findall("./ParticlesList/entry"))
    pkg.require(bool(particles) and all(particles))
    blob = val.find("TerrainBlob")
    pkg.require(blob is not None)
    pkg.require(_text(blob, "BlobMaterial") == BLOB_MATERIAL)
    pkg.require(_text(blob, "FadeoutTime") == STOCK_FADEOUT)

    mtl_root = ET.parse(src / "xml/ShadowBlobMaterials.xml").getroot()
    (mtl_node,) = mtl_root.findall(f"ShadowBlobMtl[@Name='{BLOB_MATERIAL}']")
    stacking = mtl_node.find(".//IsAffectedByStackingRestriction")
    pkg.require(stacking is None or (stacking.text or "").strip().lower() in ("false", "0"))

    return StockSurfaceSpec(
        particles=particles,
        min_energy=_text(val, "ParticleMinEnergy"),
        blob_material=BLOB_MATERIAL,
        intensity=_text(blob, "Intensity"),
        size=_text(blob, "Size"),
        size_variation=_text(blob, "SizeVariation"),
        randomly_rotated=_text(blob, "IsRandomlyRotated"),
        ignore_fow=_text(val, "IgnoreFOW"),
    )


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
    root = ET.fromstring(xml_bytes)
    val = _default_value(root, TARGET_EVENT, require_modify=True)
    particles = tuple((e.text or "").strip() for e in val.findall("./ParticlesList/entry"))
    pkg.require(particles == spec.particles)
    pkg.require(_text(val, "ParticleMinEnergy") == spec.min_energy)
    pkg.require(_text(val, "IgnoreFOW") == spec.ignore_fow)
    blob = val.find("TerrainBlob")
    pkg.require(blob is not None)
    pkg.require(_text(blob, "BlobMaterial") == spec.blob_material)
    pkg.require(_text(blob, "Intensity") == spec.intensity)
    pkg.require(_text(blob, "Size") == spec.size)
    pkg.require(_text(blob, "SizeVariation") == spec.size_variation)
    pkg.require(_text(blob, "IsRandomlyRotated") == spec.randomly_rotated)
    pkg.require(_text(blob, "FadeoutTime") == LOOK_FADEOUT)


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
