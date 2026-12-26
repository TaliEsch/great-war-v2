"""Expand additive V2_AICheats.xml templates into all delta EffectGenerators."""

from copy import deepcopy
from xml.etree import ElementTree as ET

from . import package
from .validation import require

TEMPLATE_ELEMENTS = 4

# Exact delta-on-stock variants (chosen_mult / stock_mult - 1) matching ai_cheatsData.lua.
HEALTH_VARIANTS = (
    ("P25", "0.25"),
    ("P20", "0.20"),
    ("M17", "-0.1667"),
    ("M20", "-0.20"),
    ("M33", "-0.3333"),
)

DAMAGE_VARIANTS = (
    ("P25", "0.25", "Increase"),
    ("M17", "0.1667", "Reduce"),
    ("M33", "0.3333", "Reduce"),
)


def expand_xml(source):
    """Expand the two canonical P50 templates in V2_AICheats.xml into all 10 delta generators."""
    root = ET.fromstring(source)
    require(root.tag == "ObjectTypeList", "V2_AICheats.xml root must be ObjectTypeList")
    require(
        len(root) == TEMPLATE_ELEMENTS,
        f"expected {TEMPLATE_ELEMENTS} template elements in V2_AICheats.xml, got {len(root)}",
    )
    hp_gen, hp_eff, dmg_gen, dmg_eff = list(root)
    require(hp_gen.get("Name") == "V2_AI_Cheat_Health_P50", "missing V2_AI_Cheat_Health_P50 template")
    require(hp_eff.get("Name") == "V2_AI_Cheat_Health_P50_Effect", "missing V2_AI_Cheat_Health_P50_Effect template")
    require(dmg_gen.get("Name") == "V2_AI_Cheat_Damage_P50", "missing V2_AI_Cheat_Damage_P50 template")
    require(dmg_eff.get("Name") == "V2_AI_Cheat_Damage_P50_Effect", "missing V2_AI_Cheat_Damage_P50_Effect template")

    for tag, formula in HEALTH_VARIANTS:
        gen = deepcopy(hp_gen)
        eff = deepcopy(hp_eff)
        gen.set("Name", f"V2_AI_Cheat_Health_{tag}")
        entry = gen.find("GeneratorEntryTypes/Entry")
        require(entry is not None, "missing Health GeneratorEntryTypes/Entry")
        entry.set("Name", f"Health{tag}")
        entry.find("EffectName").text = f"V2_AI_Cheat_Health_{tag}_Effect"
        eff.set("Name", f"V2_AI_Cheat_Health_{tag}_Effect")
        eff.find("ComponentTypes/Entry/ModifierEffectFormula").text = formula
        root.append(gen)
        root.append(eff)

    for tag, amount, mod_type in DAMAGE_VARIANTS:
        gen = deepcopy(dmg_gen)
        eff = deepcopy(dmg_eff)
        gen.set("Name", f"V2_AI_Cheat_Damage_{tag}")
        entry = gen.find("GeneratorEntryTypes/Entry")
        require(entry is not None, "missing Damage GeneratorEntryTypes/Entry")
        entry.set("Name", f"Damage{tag}")
        entry.find("EffectName").text = f"V2_AI_Cheat_Damage_{tag}_Effect"
        eff.set("Name", f"V2_AI_Cheat_Damage_{tag}_Effect")
        mod = eff.find("ComponentTypes/Entry/DamageModification")
        require(mod is not None, "missing DamageModification element")
        mod.set("ModificationName", f"V2_AI_Cheat_Damage_{tag}_Mod")
        mod.find("AmountFormula").text = amount
        mod.find("ModificationType").text = mod_type
        root.append(gen)
        root.append(eff)

    return package.xml_bytes(root)
