"""Narrow input adapter for trusted, private ModTools/src; no game data cache."""

import json
import re
from collections import Counter
from dataclasses import dataclass
from hashlib import sha256
from itertools import pairwise
from pathlib import Path
from xml.etree import ElementTree as ET

# Preserve the public tools.sim.data imports used by the simulator and its CLIs.
from tools.twwf.validation import SEATS, integer, label, number, one, require, text, unique

MIN_BASIC = 6
MIN_DICE = 2
MAX_DICE = 64
EXPECTED_ROLLS = 2
MIN_TIERS = 3


REVIEWED = {"17044257": "365fbe4688f500794e2279284748cc331f0eef86a4b775d0f273f058ce41a861"}


def read(path, limit=2**20):
    path = Path(path)
    require(path.is_file() and path.stat().st_size <= limit, f"not a file or too large: {path}")
    return path.read_bytes()


def document(path):
    return parse(read(path))


def parse(raw):
    return json.loads(raw, object_pairs_hook=unique, parse_constant=lambda x: number(x))


def fields(obj, names):
    require(isinstance(obj, dict) and set(obj) == set(names.split()), f"expected exactly: {names}")


@dataclass(frozen=True)
class Unit:
    size: int
    hp: float
    damage: float
    period: float
    morale: float
    penalty: float
    replace: float
    price: float
    setup: float
    points: float
    stock: int


@dataclass(frozen=True)
class Corps:
    count: int
    support: int
    attack: float
    defense: float
    supply: float


@dataclass(frozen=True)
class Rules:
    version: str
    fingerprint: str
    units: dict
    corps: dict
    scores: tuple
    point: float
    tiers: tuple  # ordered (upper, type, human delta, enemy delta)
    fatigue: float
    will: dict
    ceiling: int
    drain_start: int
    drain: int
    stop: int
    pop: int
    total_pop: int
    support_cap: int
    setup: float
    setup_fraction: float
    divisor: float
    discount: float
    dice: int
    matrix: tuple
    results: dict  # type -> (Will, lost fraction, opponent type)


def synthetic():
    """Invented, deliberately asymmetric small example, not fitted to the game."""
    return Rules(
        "synthetic-v1",
        "fixture",
        {"allied": Unit(48, 5, 6, 4, 68, 2, 0.7, 8, 3, 15, 10), "central": Unit(50, 5, 5, 3, 64, 2, 0.6, 7, 4, 15, 10)},
        {"allied": Corps(12, 2, 90, 98, 94), "central": Corps(12, 2, 82, 101, 96)},
        (100, 170),
        150,
        ((0.8, "down", -4, 2), (1.3, "even", -1, -1), (1e4, "up", 2, -4)),
        -9,
        dict.fromkeys(SEATS, 80),
        120,
        12,
        8,
        16,
        25,
        50,
        4,
        30,
        0.4,
        10,
        0.12,
        3,
        ((0.6, ("down", "down", "even")), (1.0, ("down", "even", "up")), (1.4, ("even", "up", "up"))),
        {"down": (-8, 0.8, "up"), "even": (-1, 0.5, "even"), "up": (1, 0.2, "down")},
    )


def val(node, path):
    return number(float(text(node, path)), -1e6)


def count(node, path):
    return integer(int(text(node, path)), 1)


def named(root, name, kind="ObjectTypeClass"):
    require(re.fullmatch(r"\w+", name), "unsupported object name")
    return one(root, f"{kind}[@Name='{name}']")


def attr(node, key, parent=None):
    path = "AttributeDirectoryComponent/DynamicBaseValues/Entry"
    entries = [e for e in node.findall(path) if text(e, "Key") == key]
    if not entries and parent is not None:
        return attr(parent, key)
    require(len(entries) == 1, f"missing/ambiguous override for {key}")
    return val(entries[0], "Value/OverrideValue")


def pairmap(node, path):
    return unique((text(x, "Key"), text(x, "Value")) for x in node.findall(path + "/Entry"))


def rosters(xml, g, allied):
    corps = xml("Objects/Misc/Corps_Objects")
    companies = xml("Objects/Misc/Company_Objects")
    base = xml("Objects/Units/Base_Unit")
    effects = xml("Effects/Company_Effect_Generators")
    states = pairmap(g, "AutoResolveAttackStateToEnumMap")
    values = unique((text(e, "Key"), one(e, "Value")) for e in g.findall("AutoResolveAttackValuesMap/Entry"))
    named(companies, "Base_Infantry_Company")
    unit_base = named(base, "Base_Company_Unit")
    named(base, "Base_Unit_Attack_Ability")

    def army(nation, folder):
        roster = one(named(corps, f"CORPS_{nation}_Base"), "CorpsComponent")
        stock = Counter(text(x) for x in roster.findall("Companies/Entry"))
        basic = "COMPANY_Infantry_" + nation
        attack = defense = support = cost = 0
        for name, n in stock.items():
            props = named(companies, name).findall("ObjectStateComponent/DefaultProperties/Entry")
            types = [text(p) for p in props if text(p).startswith("AR_TYPE_")]
            require(
                len(types) == 1
                and types[0] in ("AR_TYPE_INFANTRY", "AR_TYPE_ARTILLERY_LIGHT", "AR_TYPE_ARTILLERY_HEAVY"),
                f"unsupported state for {name}",
            )
            v = values[states[types[0]]]
            require(count(v, "PopCap") == 1, "non-unit population cost")
            support += n * ("ARTILLERY" in types[0])
            attack += n * count(v, "Offense")
            defense += n * count(v, "Defense")
            cost += n * count(v, "SupplyValue")
        c = named(companies, basic)
        require(c.get("Variant") == "Base_Infantry_Company" and stock[basic] >= MIN_BASIC, "unsupported basic company")
        row = one(c, "CompanyComponent/StartingUnitCounts/entry")
        name = text(row, "key")
        require(name == f"Unit_INF_{nation}_00", "unsupported unit")
        units = xml(f"Objects/Units/{folder}/{name}")
        u = named(units, name)
        ab = named(units, text(u, "AbilityManagerComponent/DefaultAbility"))
        require(
            u.get("Variant") == "Base_Company_Unit" and ab.get("Variant") == "Base_Unit_Attack_Ability",
            "unsupported unit ancestry",
        )
        hit = one(ab, "WeaponAbilityComponent")
        expr = re.fullmatch(r"(\d+(?:\.\d+)?)\s*\+\s*SourceAttribute\.GenericEffectValue0", text(hit, "Damage"))
        require(
            expr and val(hit, "MoraleDamage") == 0 and attr(u, "ScorePointValue", unit_base) == 0, "unsupported formula"
        )
        gen = named(effects, text(u, "DeathComponent/DeathEffectGenerators/Entry"), "EffectGeneratorTypeClass")
        source = one(gen, "GeneratorEntryTypes/entry[@Name='Entry1']")
        effect = named(effects, text(source, "EffectName"), "EffectTypeClass")
        loss = one(effect, "ComponentTypes/Entry")
        require(
            text(source, "TargetGatheringMask") == "SourceCompany" and text(loss, "TheDamageType") == "Damage_Morale",
            "unsupported morale trigger",
        )
        unit = Unit(
            count(row, "value"),
            val(u, "DamageableComponent/MaxHealth/OverrideValue"),
            float(expr[1]) + attr(u, "GenericEffectValue0"),
            val(ab, "AbilityDefinitionComponent/TotalAttackSeconds/OverrideValue"),
            val(c, "DamageableComponent/MaxMorale/OverrideValue"),
            val(loss, "DamageFormula"),
            attr(u, "StrategicReplenishmentCost"),
            attr(c, "TacticalPrice"),
            attr(c, "TacticalPricePreBattle"),
            attr(c, "ScorePointValue"),
            stock[basic],
        )
        for x in vars(unit).values():
            number(x, 0.0001)
        return unit, Corps(sum(stock.values()), support, attack, defense, cost)

    require(allied in ("british", "french"), "unsupported Allied roster")
    british = army("British", "Allies")
    french = army("French", "Allies")
    a, ac = british if allied == "british" else french
    d, dc = army("German", "CentralPowers")
    return a, ac, d, dc


def load(src, version, allied="british"):
    require(label(version) in REVIEWED, "unreviewed build")
    digest = sha256()

    def file(path):
        data = read(Path(src) / path, 8 << 20)
        digest.update(data)
        return data

    # Pin hand-transcribed formulae and modifier chains alongside parsed values.
    for path in (
        "lua/lua/MapScripts/FAR_20x22_MAP_03.lua",
        "lua/pglua/Design/Misc.lua",
        "lua/lua/AI/TGWStrategicAI.lua",
        "xml/Attributes.xml",
        "xml/Objects/Misc/Faction1.xml",
        "xml/Objects/Misc/Faction2.xml",
        "xml/Objects/Misc/TargetFilters.xml",
        "xml/Objects/Prototype_Test/Trench_HQ_Triangle.xml",
    ):
        file(path)

    def xml(path):
        return ET.fromstring(file("xml/" + path + ".xml"))

    g = one(xml("GameConstants"), "GameConstantsClass")
    a, ac, d, dc = rosters(xml, g, allied)
    points = xml("Objects/Structures/Capturable/Capturable_Strategic_Location_Marker")
    marker = "Capturable_Strategic_Location_Marker"
    for side in ("Allied", "German"):
        cp = named(points, f"Capture_Point_{side}_01")
        require(
            cp.get("Variant") == marker and cp.find("AttributeDirectoryComponent") is None,
            "unsupported capture point override",
        )
    instance = named(xml("Instances"), "CAMPAIGN_STRATEGIC_ALLIES_00", "Instance")
    will = pairmap(instance, "StrategicStartingNationalWills")
    start = {s: integer(int(will[f"Faction{i}_Strategic"]), 1) for i, s in enumerate(SEATS, 1)}
    strategic = file("lua/lua/MapScripts/TGW_Strategic_Victory_Conditions.lua").decode("utf-8-sig")

    def lua(key):
        values = re.findall(rf"^\s*{key}\s*=\s*(\d+)\s*,", strategic, re.M)
        require(len(values) == 1, f"missing/ambiguous {key}")
        return integer(int(values[0]), 1)

    def modifiers(who):
        path = f"TacticalScoreVictoryTypesTo{who}NationalWillModifiers/entry"
        return unique((text(e, "type"), int(text(e, "delta"))) for e in g.findall(path))

    own, other = modifiers("Player"), modifiers("Enemy")
    tiers = tuple(
        (val(e, "tier"), t, own[t], other[t])
        for e in g.findall("TacticalScoreRatiosToNationalWillVictoryTypes/entry")
        for t in [text(e, "type")]
    )
    matrix = tuple(
        (val(e, "AttackRatio"), tuple(text(t) for t in e.findall("VictoryResults/Entry")))
        for e in g.findall("AutoResolveCombatMatrix/Entry")
    )
    results = unique(
        (
            text(e, "Key"),
            (int(text(v, "NationalWillDelta")), number(val(v, "LostCompanies"), 0, 1), text(v, "OpponentResult")),
        )
        for e in g.findall("AutoResolveResultsMap/Entry")
        for v in [one(e, "Value")]
    )
    dice = count(g, "AutoResolveCombatDieRollSize")
    require(
        MIN_DICE <= dice <= MAX_DICE and count(g, "AutoResolveCombatDieRollCount") == EXPECTED_ROLLS, "unsupported dice"
    )
    for rows in (tiers, matrix):
        require(len(rows) >= MIN_TIERS and all(0 < x[0] < y[0] for x, y in pairwise(rows)), "bad tier order")
    for _, row in matrix:
        require(
            len(row) == dice and all(t in results and results[results[t][2]][2] == t for t in row),
            "incomplete combat matrix",
        )
    fatigue = val(g, "StrategicRegionPostBattleFatigueMaxMoraleModifier")
    require(-min(a.morale, d.morale) < fatigue <= 0, "unsupported fatigue")
    require(digest.hexdigest() == REVIEWED[version], "source differs from reviewed copy; re-audit before use")
    return Rules(
        version,
        digest.hexdigest(),
        dict(zip(SEATS, (a, d), strict=False)),
        dict(zip(SEATS, (ac, dc), strict=False)),
        tuple(count(g, f"TacticalCampaign{s}HandicapScoreBoost") for s in ("Attacker", "Defender")),
        attr(named(points, marker), "ScorePointValue"),
        tiers,
        fatigue,
        start,
        count(g, "StrategicMaxNationalWill"),
        lua("NationalWillDrainStart"),
        lua("NationalWillDrain"),
        lua("HardEndGameRound"),
        count(g, "AutoResolvePopCap"),
        count(g, "AutoResolveTimeLimitPopCap"),
        count(g, "AutoResolveMaxArtillery"),
        count(g, "AutoResolveInitialSupplyUse"),
        number(val(g, "AutoResolveInitialSupplyUseCapPercent"), 0, 1),
        count(g, "AutoResolveFatigueDivisor"),
        number(val(g, "AutoResolveFatigueApplyPercent"), 0, 1),
        dice,
        matrix,
        results,
    )
