"""Offline campaign forecasts from trusted ModTools XML. Not a map assignment or a load witness."""

from dataclasses import dataclass
from datetime import date
from graphlib import TopologicalSorter
from itertools import pairwise
from pathlib import Path
from xml.etree import ElementTree as ET

from tools.twwf.validation import SEATS, integer, label, one, require, text, unique

ENTRY_FIELDS = 4
FRONT_FIELDS = 5


REGION = "base_simplerts_campaign_region_instance"
Stamp = tuple[int, int, int]  # effective dates allow zero month/day, unlike campaign dates


@dataclass(frozen=True)
class Visit:
    """One directed deployment and its prior battle history."""

    origin: int
    target: int
    owner: str  # owner of the attacking region; the other faction owns target
    month: date
    prior: int
    age: int | None = None
    family: str | None = None  # oriented base or alias, never a dated leaf


@dataclass(frozen=True)
class Prediction:
    """Effective date and eligible instances under one ageing assumption."""

    mode: str
    multiplier: int
    battle_age: int
    effective: Stamp
    instances: tuple[str, ...]  # in families order


@dataclass(frozen=True)
class Forecast:
    """Route constraints and alternative predictions for one visit."""

    start: date
    age: int
    route: str | None  # None = pooled, even when conditioned on a family
    marker: int | None
    families: tuple[str, ...]
    rows: tuple[Prediction, ...]


def _plain(node):
    """Check that a container has no text mixed in with its children."""
    return not (node.text or "").strip() and not any((c.tail or "").strip() for c in node)


def _scalar(node, path="."):
    """Read a unique text field with no child elements."""
    require(not len(one(node, path)), f"nested scalar {path}")
    return text(node, path)


def _number(node, path):
    """Parse an unsigned decimal field in the nonnegative signed 32-bit range."""
    value = _scalar(node, path)
    require(value.isascii() and value.isdecimal(), f"bad {path}")
    return integer(int(value), high=2**31 - 1)


def _entries(node, tag, allow_empty=False):
    """Validate a single XML list containing only Entry children."""
    entries = one(node, tag)
    require(
        _plain(entries) and (allow_empty or len(entries)) and all(e.tag == "Entry" for e in entries),
        f"malformed or empty {tag}",
    )
    return entries


def _stamp(node, prefix=""):
    """Validate calendar components while preserving zero month and day sentinels."""
    y, m, d = (_number(node, prefix + p) for p in ("Year", "Month", "Day"))
    require(m or not d, "day without a month")
    date(y, m or 1, d or 1)  # reject impossible calendar components, preserve sentinels
    return y, m, d


def _table(node, tag, key, value):
    """Sort four-field date records by unique cap or start date."""
    pairs = []
    for entry in _entries(node, tag):
        require(_plain(entry) and len(entry) == ENTRY_FIELDS, f"bad {tag} entry")
        pairs.append((key(entry), value(entry)))
    return sorted(unique(pairs).items())


def _key(name):
    """Normalize an instance or map reference for case-insensitive lookup."""
    return label(name).strip().casefold()


class _Instances:
    """Index first; never rely on parent/leaf definition order or infer years from names."""

    def __init__(self, root):
        """Check the inheritance graph before resolving any campaign families."""
        require(root.tag == "Instances" and all(n.tag == "Instance" for n in root), "bad Instances")
        self.nodes = unique((_key(n.get("Name")), n) for n in root)
        self.parents = {k: _key(n.get("Variant")) for k, n in self.nodes.items() if "Variant" in n.attrib}
        require(set(self.parents.values()) <= self.nodes.keys(), "unknown Variant")
        TopologicalSorter({k: [v] for k, v in self.parents.items()}).prepare()  # rejects cycles
        require(REGION in self.nodes, "missing campaign region class")
        self.families = {}
        ancestor = REGION
        while True:
            node = self.nodes[ancestor]
            require(
                node.find("AlternatesByDate") is None and node.find("IsDateVariation") is None,
                "unsupported inherited date settings",
            )
            if ancestor not in self.parents:
                break
            ancestor = self.parents[ancestor]

    def name(self, key):
        """Return the declared spelling of a concrete instance."""
        require(key in self.nodes, f"unknown instance {key}")
        node = self.nodes[key]
        require(node.get("CanInstantiate", "true").casefold() == "true", f"abstract instance {key}")
        return node.get("Name").strip()

    def resolve(self, ref):
        """Follow plain aliases to a validated campaign base, never a dated leaf."""
        key = _key(ref)
        while self.parents.get(key) != REGION:
            name = self.name(key)
            node = self.nodes[key]
            require(
                not len(node) and _plain(node) and key in self.parents and key != REGION,
                f"expected campaign base or plain alias, not {name}",
            )
            key = self.parents[key]
        if key not in self.families:
            self.families[key] = self._family(key)
        return key

    def _family(self, key):
        """Match alternate starts one-to-one with direct date children of the base."""
        node = self.nodes[key]
        require(node.find("IsDateVariation") is None, f"not a base: {key}")
        children = {
            k
            for k, parent in self.parents.items()
            if parent == key and self.nodes[k].find("IsDateVariation") is not None
        }
        dates = []
        if node.find("AlternatesByDate") is not None:
            dates = _table(
                node, "AlternatesByDate", lambda e: _stamp(e, "Start"), lambda e: _key(_scalar(e, "AlternateInstance"))
            )
        for _, leaf in dates:
            require(leaf in children, f"unknown, repeated or unrelated alternate {leaf} for {key}")
            children.remove(leaf)
            alt = self.nodes[leaf]
            require(
                _scalar(alt, "IsDateVariation").casefold() == "true" and alt.find("AlternatesByDate") is None,
                f"invalid date leaf {leaf}",
            )
        require(not children, f"unlisted date variations for {key}")
        return [((0, 0, 0), key), *dates]

    def pair(self, refs):
        """Stock swapped layouts share map files, not necessarily a unique terrain per family."""
        a, b = (self.resolve(ref) for ref in refs)
        require(
            a.endswith("_allied") and b == a.removesuffix("_allied") + "_german",
            f"not a swapped campaign pair: {a}, {b}",
        )

        def layout(key):
            """Compare terrain files at each start, including the undated base."""
            maps = []
            for start, k in self.families[key]:
                self.name(k)  # insist even unselected alternates are concrete
                maps.append((start, _key(_scalar(self.nodes[k], "MapFileName"))))
            return maps

        require(layout(a) == layout(b), f"mismatched swapped layouts: {a}, {b}")
        return a, b

    def select(self, family, effective):
        """Find the latest applicable alternate or fall back to the base."""
        return next(self.name(k) for start, k in reversed(self.families[family]) if start <= effective)


def _pool(constants, instances):
    """Collect both orientations of each stock pair without choosing a winner."""
    names = [_scalar(e) for e in _entries(constants, "RegionFrontInstanceList")]
    require(len(names) % 2 == 0, "unpaired pool entry")
    # Adjacency is significant here (GameConstants.xml:633-635), not a probability model.
    pool = [k for i in range(0, len(names), 2) for k in instances.pair(names[i : i + 2])]
    require(len(set(pool)) == len(pool), "duplicate pool family")
    return tuple(sorted(pool))


def _edge(entry, instances):
    """Read a marker and owner bindings, or None for an unnamed front."""
    require(_plain(entry), "unexpected front text")
    if len(entry) == 1:  # RegionId only
        return None
    require(len(entry) == FRONT_FIELDS, "partial or unexpected front fields")
    markers = [_number(entry, f"StartMarkerIndexAsFaction{i}") for i in (1, 2)]
    require(markers[0] == markers[1] in (0, 1), "inconsistent start markers")
    refs = tuple(_key(_scalar(entry, f"InstanceForOwnerAsFaction{i}")) for i in (1, 2))
    instances.pair(refs if markers[0] == 0 else refs[::-1])
    return markers[0], refs


def _edges(root, instances):
    """Index directed fronts and cross-check reciprocal markers and owners."""
    require(root.tag == "ObjectTypeList", "bad region list")
    require(
        all(obj.tag == "ObjectTypeClass" and obj.get("Classification") == "StrategicRegion" for obj in root),
        "bad strategic region",
    )
    components = (one(obj, "StrategicRegionComponent") for obj in root)
    regions = unique((_number(r, "RegionId"), _entries(r, "Fronts", allow_empty=True)) for r in components)
    require(0 not in regions, "invalid region ID")
    edges = unique(
        ((a, _number(e, "RegionId")), _edge(e, instances)) for a, entries in regions.items() for e in entries
    )
    for (a, b), edge in edges.items():
        reverse = None if edge is None else (1 - edge[0], edge[1][::-1])
        require(a != b and (b, a) in edges and edges[b, a] == reverse, f"inconsistent front {a} <-> {b}")
    return edges


def neighbours(xml: Path) -> set[tuple[int, int]]:
    """Directed, reciprocal fronts, irrespective of battlefield variant or season."""
    instances = _Instances(ET.parse(xml / "Instances.xml").getroot())
    return set(_edges(ET.parse(xml / "Objects/Strategic/Strategic_Regions.xml").getroot(), instances))


def forecast(xml: str | Path, visit: Visit, multiplier: int | None = None) -> Forecast:
    """Score one deployment independently. No RNG, state carryover, or archive inspection."""
    xml = Path(xml)
    edge = integer(visit.origin, 1), integer(visit.target, 1)
    require(visit.owner in SEATS, "expected allied or central origin owner")
    require(type(visit.month) is date and visit.month.day == 1, "expected first of month")
    integer(visit.prior, high=2**31 - 1)
    root = ET.parse(xml / "GameConstants.xml").getroot()
    require(root.tag == "GameConstants", "bad GameConstants")
    constants = one(root, "GameConstantsClass")
    start = date(*_stamp(constants, "StrategicStartDate"))
    require(start.day == 1, "expected first-of-month strategic start")
    require(visit.month >= start, "precedes strategic start")
    months = 12 * (visit.month.year - start.year) + visit.month.month - start.month
    age = months if visit.age is None else integer(visit.age, high=months)
    modes = [("age-only", 0), ("native", _number(constants, "BattleAgeBattleCountMultiplier"))]
    if multiplier is not None:
        modes.append(("probe", integer(multiplier, high=2**31 - 1)))
    buckets = _table(constants, "BattleAgeToDateVariationStructList", lambda e: _number(e, "BattleAge"), _stamp)
    require(all(a[1] < b[1] for a, b in pairwise(buckets)), "dates out of order")

    instances = _Instances(ET.parse(xml / "Instances.xml").getroot())
    families = _pool(constants, instances)
    edges = _edges(ET.parse(xml / "Objects/Strategic/Strategic_Regions.xml").getroot(), instances)
    require(edge in edges, f"no front {edge}")
    route = marker = None
    if edges[edge] is not None:
        marker, refs = edges[edge]
        route = instances.name(refs[SEATS.index(visit.owner)])
        families = (instances.resolve(route),)
    if visit.family is not None:
        observed = instances.resolve(visit.family)
        require(observed in families, "family conflicts with route or pool")
        families = (observed,)

    rows = []
    for mode, factor in modes:
        score = age + visit.prior * factor
        effective = next((stamp for cap, stamp in buckets if score <= cap), None)
        require(effective is not None, f"no bucket for battle age {score}")
        rows.append(Prediction(mode, factor, score, effective, tuple(instances.select(k, effective) for k in families)))
    return Forecast(start, age, route, marker, tuple(map(instances.name, families)), tuple(rows))
