"""Generate additive Modify="" XML fixes for verified stock tank and unit/structure omissions."""

import xml.etree.ElementTree as ET

from tools.twwf import package as pkg

_ARMOR_GEN = "Armor_Support_Bonus_Aura_Radius_From_Tech_Effect_Generator"
_WEATHER_GEN = "Universal_Weather_Sight_Reduction_Effect_Generator"
_AMMO_AURA = "Ammo_Dump_Ability_Cost_Reduction_Aura_Effect_Generator"
_MORTAR_CONCRETE = "Mortar_Concrete_Attack_Ability"
_MORTAR_MIN = "Mortar_Min_Range_Dummy_Attack_Ability"
_NARROW_TRACKS = "SurfaceFX_Tank_Track_Generic_SM"

# Light Renault FT models ship narrow dust/tread attachments (FX_Unit_Tank_Trail_SM_00) but stock
# binds wide 40-unit SurfaceFX_Tank_Track_Generic on both French FT parents; because Variant=
# resolves before Modify="", both US FT variants must also carry the explicit narrow-track binding.
_FT_NARROW_TRACKS = frozenset(
    {
        "Unit_VEH_Tank_French_FT_00",
        "Unit_VEH_Tank_French_FT_01",
        "Unit_VEH_Tank_American_FT_00",
        "Unit_VEH_Tank_American_FT_01",
    }
)

_TEAL = ("0.0", "0.6", "0.5", "0.5")
_ORANGE = ("1.0", "0.6", "0.0", "1.0")
_MIN_COLOR = ("0.8", "0.4", "0.0", "0.5")
_MIN_RADAR = ("0.8", "0.4", "0.0", "0.8")

# (name, need_aoe_base, append_generators, ring=(weapon, deg, tex, morale_gen) | None)
# AreaOfEffectValue1=0 is required by Armor_Support_Bonus_Aura_Radius_From_Tech (+600 on 1200).
# FlakpanzerA7V_00 already has _WEATHER_GEN and German_Tank_Morale_Bonus_Effect_Generator in stock.
_TANK_SPEC = (
    (
        "Unit_VEH_Tank_American_FT_00",
        False,
        (_ARMOR_GEN, _WEATHER_GEN),
        ("Tank_FrenchFT_Attack_Ability", "360", "I_FIRINGARC_FADEIN", "American_Tank_Morale_Bonus_Effect_Generator"),
    ),
    (
        "Unit_VEH_Tank_American_FT_01",
        False,
        (_ARMOR_GEN, _WEATHER_GEN),
        ("Tank_FrenchFT_Attack_Ability", "360", "I_FIRINGARC_FADEIN", "American_Tank_Morale_Bonus_Effect_Generator"),
    ),
    (
        "Unit_VEH_Tank_British_MkI_00",
        False,
        (),
        (
            "Tank_British_MkI_Cannon_Attack_Ability",
            "270",
            "I_FiringArc_FadedEdges",
            "British_Tank_Morale_Bonus_Effect_Generator",
        ),
    ),
    (
        "Unit_VEH_Tank_British_MkI_01",
        False,
        (),
        (
            "Tank_British_MkI_Cannon_Attack_Ability",
            "270",
            "I_FiringArc_FadedEdges",
            "British_Tank_Morale_Bonus_Effect_Generator",
        ),
    ),
    (
        "Unit_VEH_Tank_French_Heavy_00",
        False,
        (),
        (
            "Tank_French_Heavy_Tank_Cannon_Attack_Ability",
            "360",
            "I_FiringArc_FadedEdges",
            "French_Tank_Morale_Bonus_Effect_Generator",
        ),
    ),
    (
        "Unit_VEH_Tank_German_Captured_MkIV_01",
        True,
        (_ARMOR_GEN, _WEATHER_GEN),
        (
            "Tank_British_MkIV_Cannon_Attack_Ability",
            "270",
            "I_FiringArc_FadedEdges",
            "German_Tank_Morale_Bonus_Effect_Generator",
        ),
    ),
    ("Unit_VEH_Tank_German_FlakpanzerA7V_00", True, (_ARMOR_GEN,), None),
    ("Unit_VEH_Tank_French_FT_00", False, (), None),
    ("Unit_VEH_Tank_French_FT_01", False, (), None),
)

# Engine resolves Variant= before Modify="", so derived children (_01.._05 spurs, American/French
# AA proxies, and 6 Allied Concrete Mortar nation variants) must each carry their own Modify="" entry.
_TEAL_RING_FIXES = (
    ("Structure_AmmoDump_British_Brush_Proxy", "EffectType", _AMMO_AURA, None),
    ("Structure_AmmoDump_German", "EffectType", _AMMO_AURA, None),
    ("Structure_AmmoDump_German_Brush_Proxy", "EffectType", _AMMO_AURA, None),
    *(
        (f"Trench_Spur_AmmoDump_German{suffix}", "EffectType", _AMMO_AURA, "Structure_AmmoDump_German_Brush_Proxy")
        for suffix in ("", "_01", "_02", "_03", "_04", "_05")
    ),
    ("Turret_AntiAir_British_Brush_Proxy", "AbilityType", "AA_Turret_Attack_Ability", None),
    ("Turret_AntiAir_American_Brush_Proxy", "AbilityType", "AA_Turret_Attack_Ability", None),
    ("Turret_AntiAir_French_Brush_Proxy", "AbilityType", "AA_Turret_Attack_Ability", None),
    ("Turret_AntiAir_German_Brush_Proxy", "AbilityType", "German_AA_Nest_Attack_Ability", None),
)

# The brush inherits the German turret before Modify runs. Match the preview to the live gun.
_GERMAN_CONCRETE_MORTARS = ("Turret_Mortar_Concrete_German", "Turret_Mortar_Concrete_German_Brush_Proxy")
_MORTAR_RING_FIXES = (
    "Turret_Mortar_Concrete_Allies",
    "Turret_Mortar_Concrete_American",
    "Turret_Mortar_Concrete_Australian",
    "Turret_Mortar_Concrete_Belgian",
    "Turret_Mortar_Concrete_Canadian",
    "Turret_Mortar_Concrete_French",
    "Turret_Mortar_Concrete_Indian",
    *_GERMAN_CONCRETE_MORTARS,
)

_STATE_PARITY_FIXES = (
    ("COMPANY_Aircraft_German", "AirPatrolCompany"),
    ("COMPANY_Infantry_German_Elite", "Veteran"),
    ("COMPANY_Infantry_Jaeger_Elite", "Veteran"),
)

_CORPSE_ASSET_FIXES = (
    ("Corpse_INF_Jaeger_Elite_00", "Death_Jaeger_INF00.ALO"),
    ("Corpse_INF_Jaeger_Elite_01", "Death_Jaeger_INF01.ALO"),
    ("Corpse_INF_Jaeger_Elite_02", "Death_Jaeger_INF02.ALO"),
)


def _rgba(parent, tag, values):
    box = ET.SubElement(parent, tag)
    for channel, val in zip(("R", "G", "B", "A"), values, strict=True):
        ET.SubElement(box, channel).text = val


def _add_teal_ring(arcs, kind, target):
    entry = ET.SubElement(arcs, "Entry")
    ET.SubElement(entry, kind).text = target
    _rgba(entry, "Color", _TEAL)
    ET.SubElement(entry, "Texture").text = "I_FIRINGARC_BROKEN"
    ET.SubElement(entry, "DrawInnerOutline").text = "false"


def _add_weapon_arc(arcs, ability, degrees, texture, style=(False, True, _ORANGE, None)):
    rotate, offset, color, radar = style
    entry = ET.SubElement(arcs, "Entry")
    ET.SubElement(entry, "AbilityType").text = ability
    ET.SubElement(entry, "FireArcDegrees").text = degrees
    if rotate:
        ET.SubElement(entry, "RotateDegrees").text = "0"
    if offset:
        off = ET.SubElement(entry, "Offset")
        ET.SubElement(off, "X").text = "0"
        ET.SubElement(off, "Y").text = "0"
    _rgba(entry, "Color", color)
    if radar is not None:
        _rgba(entry, "RadarColor", radar)
    ET.SubElement(entry, "Texture").text = texture
    ET.SubElement(entry, "DrawInnerOutline").text = "false"
    ET.SubElement(entry, "AlphaBlendedLines").text = "true"


def _add_mortar_arcs(arcs):
    # Matches stock Turret_Mortar_Concrete_Allies_Proxy: outer 5000 ring uses RotateDegrees=0 (no
    # Offset), inner 500 min-range ring uses Offset=(0,0) with muted _MIN_COLOR and _MIN_RADAR.
    _add_weapon_arc(arcs, _MORTAR_CONCRETE, "360", "I_FIRINGARC_FADEIN", (True, False, _ORANGE, None))
    _add_weapon_arc(arcs, _MORTAR_MIN, "360", "I_FIRINGARC_FADEIN", (False, True, _MIN_COLOR, _MIN_RADAR))


def _client_arcs(obj):
    # SelectedAbilityFiringArcs is client-only and has no per-entry replace, so overwrite=""
    # re-emits the stock weapon arc verbatim alongside the fixed aura/range ring.
    select = ET.SubElement(obj, "SelectComponent")
    return ET.SubElement(select, "SelectedAbilityFiringArcs", network="client", overwrite="")


def tank_armor_support_xml() -> bytes:
    """Build additive Modify="" XML restoring tank Armor Support, weather sight, morale rings, and FT narrow tracks."""
    root = ET.Element("ObjectTypeList")
    for name, need_aoe, gens, ring in _TANK_SPEC:
        obj = ET.SubElement(root, "ObjectTypeClass", Name=name, Modify="")
        if need_aoe:
            attrs = ET.SubElement(obj, "AttributeDirectoryComponent")
            dbv = ET.SubElement(attrs, "DynamicBaseValues", append="")
            row = ET.SubElement(dbv, "Entry")
            ET.SubElement(row, "Key").text = "AreaOfEffectValue1"
            val = ET.SubElement(row, "Value")
            ET.SubElement(val, "OverrideValue").text = "0"
        if gens:
            eff = ET.SubElement(obj, "EffectSystemComponent")
            sgs = ET.SubElement(eff, "StartingGeneratorSet", append="")
            for gen in gens:
                ET.SubElement(sgs, "Entry").text = gen
        if name in _FT_NARROW_TRACKS:
            sfx = ET.SubElement(obj, "SurfaceFXComponent")
            ET.SubElement(sfx, "SurfaceFXName").text = _NARROW_TRACKS
        if ring is not None:
            weapon, degrees, texture, morale = ring
            arcs = _client_arcs(obj)
            _add_weapon_arc(arcs, weapon, degrees, texture)
            _add_teal_ring(arcs, "EffectType", morale)
    return pkg.xml_bytes(root)


def unit_omissions_xml() -> bytes:
    """Build additive Modify="" XML restoring verified non-tank UI rings, CompanyReferenceType, and state parity."""
    root = ET.Element("ObjectTypeList")
    for name, kind, target, ref in _TEAL_RING_FIXES:
        obj = ET.SubElement(root, "ObjectTypeClass", Name=name, Modify="")
        if ref is not None:
            enc = ET.SubElement(obj, "EncyclopediaComponent")
            ET.SubElement(enc, "CompanyReferenceType").text = ref
        _add_teal_ring(_client_arcs(obj), kind, target)
    for name in _MORTAR_RING_FIXES:
        obj = ET.SubElement(root, "ObjectTypeClass", Name=name, Modify="")
        if name in _GERMAN_CONCRETE_MORTARS:
            health = ET.SubElement(ET.SubElement(obj, "DamageableComponent"), "MaxHealth")
            ET.SubElement(health, "OverrideValue").text = "600"
        _add_mortar_arcs(_client_arcs(obj))
    for name, state in _STATE_PARITY_FIXES:
        obj = ET.SubElement(root, "ObjectTypeClass", Name=name, Modify="")
        osc = ET.SubElement(obj, "ObjectStateComponent")
        props = ET.SubElement(osc, "DefaultProperties", append="")
        ET.SubElement(props, "Entry").text = state
    for name, asset in _CORPSE_ASSET_FIXES:
        obj = ET.SubElement(root, "ObjectTypeClass", Name=name, Modify="")
        anim = ET.SubElement(obj, "ActorAnimationComponent")
        ET.SubElement(anim, "AssetName").text = asset
    return pkg.xml_bytes(root)
