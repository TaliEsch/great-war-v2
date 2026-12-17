"""Independent, tiny campaign: named forks, a pool, an undated pair, unsorted stamps."""

import unittest
from contextlib import redirect_stderr, redirect_stdout
from dataclasses import replace
from datetime import date
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
from xml.etree import ElementTree as ET

from tools.maps import selector
from tools.maps.variant import Visit, forecast
from tools.twwf.tests import registered

VERDUN = 19
MAX_INT32 = 2_147_483_647
CAMPAIGN_REGION = "Base_SimpleRTS_Campaign_Region_Instance"


MAY = Visit(19, 32, "allied", date(1916, 5, 1), 0)
JUNE = replace(MAY, month=date(1916, 6, 1), prior=1)
POOL = replace(JUNE, origin=20)


def fields(node, **values):
    for key, value in values.items():
        ET.SubElement(node, key).text = str(value)
    return node


def fixture():
    constants = ET.Element("GameConstants")
    rules = fields(
        ET.SubElement(constants, "GameConstantsClass"),
        StrategicStartDateYear=1914,
        StrategicStartDateMonth=12,
        StrategicStartDateDay=1,
        BattleAgeBattleCountMultiplier=11,
    )
    table = ET.SubElement(rules, "BattleAgeToDateVariationStructList")
    for cap, year in [(36, 1915), (999999, 1917), (11, 1914)]:
        fields(ET.SubElement(table, "Entry"), BattleAge=cap, Year=year, Month=0, Day=0)
    pool = ET.SubElement(rules, "RegionFrontInstanceList")
    instances = ET.Element("Instances")
    for suffix, route in [("ALLIED", "East"), ("GERMAN", "West")]:
        family = "Hill_" + suffix
        ET.SubElement(instances, "Instance", Name=route, Variant="via_" + route.lower())
        ET.SubElement(instances, "Instance", Name="Via_" + route, Variant=family)
        base = ET.Element("Instance", Name=family, Variant=CAMPAIGN_REGION.upper())
        fields(base, MapFileName="hill.ted")
        dates = ET.SubElement(base, "AlternatesByDate")
        for year, stage in [(1917, "late"), (1915, "mid")]:
            leaf = f"{stage}_{suffix}"
            fields(
                ET.SubElement(dates, "Entry"), StartYear=year, StartMonth=0, StartDay=0, AlternateInstance=leaf.lower()
            )
            fields(
                ET.SubElement(instances, "Instance", Name=leaf, Variant=family.lower()),
                MapFileName=stage + ".ted",
                IsDateVariation="TRUE",
            )
        instances.append(base)
        fields(
            ET.SubElement(instances, "Instance", Name="Vale_" + suffix, Variant=CAMPAIGN_REGION), MapFileName="vale.ted"
        )
    ET.SubElement(instances, "Instance", Name=CAMPAIGN_REGION)
    for name in ("Vale_ALLIED", "Vale_GERMAN", "Hill_ALLIED", "Hill_GERMAN"):
        fields(pool, Entry=name)

    regions = ET.Element("ObjectTypeList")
    for origin in (32, 19, 20):
        obj = ET.SubElement(regions, "ObjectTypeClass", Classification="StrategicRegion")
        region = fields(ET.SubElement(obj, "StrategicRegionComponent"), RegionId=origin)
        fronts = ET.SubElement(region, "Fronts")
        for target in (19, 32, 20):
            if target == origin:
                continue
            entry = fields(ET.SubElement(fronts, "Entry"), RegionId=target)
            if VERDUN in (origin, target):
                marker = int(origin != VERDUN)
                fields(
                    entry,
                    InstanceForOwnerAsFaction1="WEST" if marker else "east",
                    InstanceForOwnerAsFaction2="east" if marker else "WEST",
                    StartMarkerIndexAsFaction1=marker,
                    StartMarkerIndexAsFaction2=marker,
                )
    return constants, instances, regions


class Selector(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.xml = Path(tmp.name)
        self.constants, self.instances, self.regions = fixture()
        self.paths = (
            self.xml / "GameConstants.xml",
            self.xml / "Instances.xml",
            self.xml / "Objects/Strategic/Strategic_Regions.xml",
        )
        self.paths[-1].parent.mkdir(parents=True)
        self.write()

    def write(self):
        for tree, path in zip((self.constants, self.instances, self.regions), self.paths, strict=False):
            ET.ElementTree(tree).write(path)

    def test_two_visits(self):
        for visit, age, scores, leaves in [
            (MAY, 17, [17] * 3, ["mid_ALLIED"] * 3),
            (JUNE, 18, [18, 29, 58], ["mid_ALLIED"] * 2 + ["late_ALLIED"]),
        ]:
            result = forecast(self.xml, visit, 40)
            self.assertEqual((result.age, result.route, result.marker), (age, "East", 0))
            self.assertEqual(
                [(r.mode, r.multiplier) for r in result.rows], [("age-only", 0), ("native", 11), ("probe", 40)]
            )
            self.assertEqual([r.battle_age for r in result.rows], scores)
            self.assertEqual([r.instances[0] for r in result.rows], leaves)
        self.assertEqual(forecast(self.xml, replace(MAY, target=20)), forecast(self.xml, MAY))
        self.constants.find(".//BattleAgeBattleCountMultiplier").text = "19"
        self.write()
        self.assertEqual(forecast(self.xml, JUNE).rows[-1].battle_age, 37)

    def test_monthly_epoch_and_path(self):
        self.assertEqual(forecast(str(self.xml), MAY), forecast(self.xml, MAY))
        self.constants.find(".//StrategicStartDateDay").text = "15"
        self.write()
        with self.assertRaisesRegex(ValueError, "first-of-month strategic start"):
            forecast(self.xml, MAY)

    def test_orientation(self):
        for a, b, owner, alias, marker, leaf in [
            (32, 19, "central", "East", 1, "mid_ALLIED"),
            (32, 19, "allied", "West", 1, "mid_GERMAN"),
            (19, 32, "central", "West", 0, "mid_GERMAN"),
        ]:
            result = forecast(self.xml, replace(MAY, origin=a, target=b, owner=owner))
            self.assertEqual((result.route, result.marker, result.rows[0].instances), (alias, marker, (leaf,)))

    def test_age_and_thresholds(self):
        for age, expected in [(0, "Hill"), (11, "Hill"), (12, "mid"), (36, "mid"), (37, "late")]:
            result = forecast(self.xml, replace(MAY, month=date(1918, 1, 1), age=age))
            self.assertEqual(result.rows[0].instances, (expected + "_ALLIED",))
        self.assertEqual(forecast(self.xml, replace(MAY, month=date(1914, 12, 1))).age, 0)
        # Effective date, not calendar year. First threshold just beyond the middle bucket.
        for dates in self.instances.findall(".//AlternatesByDate"):
            dates[1].find("StartMonth").text = "2"
            dates[1].find("StartDay").text = "3"
        self.write()
        self.assertEqual(forecast(self.xml, MAY).rows[0].instances, ("Hill_ALLIED",))
        bucket = self.constants.find(".//BattleAgeToDateVariationStructList")[0]
        bucket.find("Month").text = "2"
        bucket.find("Day").text = "3"
        self.write()
        self.assertEqual(forecast(self.xml, MAY).rows[0].instances, ("mid_ALLIED",))

    def test_pool(self):
        result = forecast(self.xml, POOL, 40)
        self.assertIsNone(result.route)
        self.assertIsNone(result.marker)
        self.assertEqual(result.families, ("Hill_ALLIED", "Hill_GERMAN", "Vale_ALLIED", "Vale_GERMAN"))
        self.assertEqual(result.rows[-1].instances, ("late_ALLIED", "late_GERMAN", "Vale_ALLIED", "Vale_GERMAN"))
        self.assertEqual(forecast(self.xml, replace(POOL, family="West")).families, ("Hill_GERMAN",))
        undated = forecast(self.xml, replace(POOL, family="vale_allied"), 40)
        self.assertEqual([r.instances for r in undated.rows], [("Vale_ALLIED",)] * 3)
        self.assertRaises(ValueError, forecast, self.xml, replace(POOL, family="late_ALLIED"))
        self.assertRaises(ValueError, forecast, self.xml, replace(POOL, family="no_such_family"))

    def test_invalid_visit(self):
        for key, bad in dict(
            age=[-1, 19, False],
            prior=[-1, True, 0.5, 999999],
            origin=[0, 32, 1.0],
            owner=["", "blue"],
            target=[99, False],
            family=["West", "mid_ALLIED", "", 1],
            month=[date(1914, 11, 1), date(1916, 5, 2), None],
        ).items():
            for value in bad:
                with self.subTest(key=key, value=value), self.assertRaises(ValueError):
                    forecast(self.xml, replace(JUNE, **{key: value}), 40)
        for bad in (-1, False, 1.5, 999999):
            self.assertRaises(ValueError, forecast, self.xml, JUNE, bad)

    def reject_xml(self, reason):
        self.write()
        with self.assertRaisesRegex(ValueError, reason):
            forecast(self.xml, MAY, 40)

    def test_zero_prior_multiplier_limits(self):
        # With no earlier battle, even a huge factor cannot exhaust the age buckets.
        native = self.constants.find(".//BattleAgeBattleCountMultiplier")
        native.text = str(MAX_INT32)
        self.write()
        rows = forecast(self.xml, MAY, MAX_INT32).rows
        self.assertEqual([(r.multiplier, r.battle_age) for r in rows], [(0, 17), (MAX_INT32, 17), (MAX_INT32, 17)])
        with self.assertRaisesRegex(ValueError, "expected number"):
            forecast(self.xml, MAY, MAX_INT32 + 1)
        with self.assertRaisesRegex(ValueError, "no bucket for battle age"):
            forecast(self.xml, JUNE)
        native.text = str(MAX_INT32 + 1)
        self.reject_xml("expected number")

    def test_prior_limit_at_last_bucket(self):
        self.constants.find(".//BattleAgeBattleCountMultiplier").text = "1"
        self.constants.find(".//BattleAge[.='999999']").text = str(MAX_INT32)
        self.write()
        visit = replace(JUNE, prior=MAX_INT32, age=0)
        native = forecast(self.xml, visit).rows[-1]
        self.assertEqual((native.battle_age, native.instances), (MAX_INT32, ("late_ALLIED",)))
        with self.assertRaisesRegex(ValueError, "expected number"):
            forecast(self.xml, replace(visit, prior=MAX_INT32 + 1))

    def test_unsigned_ascii_xml(self):
        # int() accepts all three spellings, but the XML contract does not.
        for value in ("+11", "1_1", "\u0661\u0661"):
            with self.subTest(value=value):
                self.constants.find(".//BattleAgeBattleCountMultiplier").text = value
                self.reject_xml("bad BattleAgeBattleCountMultiplier")

    def test_alias_label_limit(self):
        name = "x" * 200
        alias = ET.SubElement(self.instances, "Instance", Name=name, Variant="Hill_ALLIED")
        self.write()
        self.assertEqual(forecast(self.xml, replace(MAY, family=name)), forecast(self.xml, MAY))
        for bad in (name + "x", "   "):
            with self.subTest(name=bad):
                alias.set("Name", bad)
                self.reject_xml("missing/invalid label")

    def test_age_table_structure(self):
        table = self.constants.find(".//BattleAgeToDateVariationStructList")
        for node, attr, reason in [
            (table, "text", "malformed or empty"),
            (table[-1], "tail", "malformed or empty"),
            (table[-1], "tag", "malformed or empty"),
            (table[-1], "text", "bad BattleAgeToDateVariationStructList entry"),
            (table[-1][-1], "tail", "bad BattleAgeToDateVariationStructList entry"),
        ]:
            with self.subTest(node=node.tag, attr=attr):
                old = getattr(node, attr)
                try:
                    setattr(node, attr, "Unexpected")
                    self.reject_xml(reason)
                finally:
                    setattr(node, attr, old)
        fields(table[-1], Extra=1)
        self.reject_xml("bad BattleAgeToDateVariationStructList entry")
        table.clear()
        self.reject_xml("malformed or empty")

    def test_instance_declarations(self):
        self.instances.tag = "Other"
        self.reject_xml("bad Instances")
        self.instances.tag = "Instances"
        unused = ET.SubElement(self.instances, "Other", Name="Unused")
        self.reject_xml("bad Instances")
        unused.tag = "Instance"
        unused.set("Variant", "Missing")
        self.reject_xml("unknown Variant")

    def test_direct_bases_without_aliases(self):
        expected = [replace(forecast(self.xml, visit, 40), route="Hill_ALLIED") for visit in (MAY, JUNE)]
        routes = {"east": "Hill_ALLIED", "west": "Hill_GERMAN"}
        for node in list(self.instances):
            if node.get("Name") in ("East", "West", "Via_East", "Via_West"):
                self.instances.remove(node)
        for faction in (1, 2):
            for ref in self.regions.iter(f"InstanceForOwnerAsFaction{faction}"):
                ref.text = routes[ref.text.lower()]
        self.write()
        self.assertEqual([forecast(self.xml, visit, 40) for visit in (MAY, JUNE)], expected)

    def test_inherited_dates(self):
        region = self.instances.find(f"Instance[@Name='{CAMPAIGN_REGION}']")
        region.set("Variant", "Root")
        parent = ET.SubElement(self.instances, "Instance", Name="Root")
        self.write()
        result = forecast(self.xml, JUNE, 40)
        self.assertEqual([r.instances[0] for r in result.rows], ["mid_ALLIED", "mid_ALLIED", "late_ALLIED"])
        for ancestor in (region, parent):
            for tag in ("AlternatesByDate", "IsDateVariation"):
                with self.subTest(ancestor=ancestor.get("Name"), tag=tag):
                    inherited = ET.SubElement(ancestor, tag)
                    try:
                        self.reject_xml("unsupported inherited date settings")
                    finally:
                        ancestor.remove(inherited)

    def test_alias_must_be_plain(self):
        alias = self.instances.find("Instance[@Name='East']")
        alias.text = "override"
        self.reject_xml("expected campaign base or plain alias")
        alias.text = None
        target = alias.attrib.pop("Variant")
        self.reject_xml("expected campaign base or plain alias")
        alias.set("Variant", target)
        fields(alias, MapFileName="hill.ted")
        self.reject_xml("expected campaign base or plain alias")

    def test_pool_pair_names_even_with_matching_terrain(self):
        pool = self.constants.find(".//RegionFrontInstanceList")
        for index, name in [(0, "Vale"), (1, "Other_GERMAN")]:
            with self.subTest(name=name):
                original = pool[index].text
                base = self.instances.find(f"Instance[@Name='{original}']")
                try:
                    base.set("Name", name)
                    pool[index].text = name
                    self.reject_xml("not a swapped campaign pair")
                finally:
                    base.set("Name", original)
                    pool[index].text = original

    def test_strategic_object_type_and_classification(self):
        obj = self.regions[-1]
        obj.tag = "Other"
        self.reject_xml("bad strategic region")
        obj.tag = "ObjectTypeClass"
        obj.set("Classification", "TacticalRegion")
        self.reject_xml("bad strategic region")

    def test_bad_data(self):
        for tree, path, attr, value in [
            (self.instances, "*", "Variant", "Missing"),
            (self.instances, "*", "Variant", "EAST"),
            (self.instances, "*", "Name", "west"),
            (self.instances, "*", "CanInstantiate", "false"),
            (self.instances, ".//AlternateInstance", None, "mid_ALLIED"),
            (self.instances, ".//AlternateInstance", None, "late_GERMAN"),
            (self.instances, ".//IsDateVariation", None, "false"),
            (self.instances, ".//StartYear", None, "1915"),
            (self.instances, ".//MapFileName", None, "wrong"),
            (self.constants, ".//BattleAge", None, "11"),
            (self.constants, ".//Year", None, "1918"),
            (self.constants, ".//Month", None, "13"),
            (self.constants, ".//RegionFrontInstanceList/Entry", None, "East"),
            (self.regions, ".//StartMarkerIndexAsFaction1", None, "0"),
            (self.regions, ".//InstanceForOwnerAsFaction1", None, "Via_West"),
            (self.regions, ".//InstanceForOwnerAsFaction2", None, "Unknown"),
            (self.regions, ".//Fronts/Entry/RegionId", None, "32"),
        ]:
            with self.subTest(path=path, value=value):
                node = tree.find(path)
                if attr:
                    old = node.attrib.copy()
                    node.set(attr, value)
                else:
                    old, node.text = node.text, value
                self.write()
                self.assertRaises(ValueError, forecast, self.xml, MAY)
                if attr:
                    node.attrib = old
                else:
                    node.text = old

    def test_broken_lists(self):
        for tree, path in [
            (self.regions, ".//Fronts"),
            (self.regions, ".//Fronts/Entry"),
            (self.constants, ".//RegionFrontInstanceList"),
            (self.instances, ".//AlternatesByDate"),
        ]:
            with self.subTest(path=path):
                node = tree.find(path)
                first = node[0]
                node.remove(first)
                self.write()
                self.assertRaises(ValueError, forecast, self.xml, MAY)
                node.insert(0, first)
                node.append(first)
                self.write()
                self.assertRaises(ValueError, forecast, self.xml, MAY)
                del node[-1]

    def test_cli(self):
        out = StringIO()
        with redirect_stdout(out):
            selector.main(["19", "32", "allied", "1916-06", "1", "--multiplier", "40"], xml=self.xml)
            selector.main(["20", "32", "allied", "1916-05", "0", "--age", "0"], xml=self.xml)
        for expected in (
            "Forecast only",
            "Age18 (assumed",
            "probe x40: 58 -> 1917-00-00 -> late_ALLIED",
            "Age0 (supplied)",
            "Pooled:",
            "candidates only",
        ):
            self.assertIn(expected, out.getvalue())
        with redirect_stdout(StringIO()) as conditioned:
            selector.main(["20", "32", "allied", "1916-05", "0", "--family", "West"], xml=self.xml)
        self.assertIn("Pooled: conditional on supplied oriented family", conditioned.getvalue())
        self.assertIn("mid_GERMAN", conditioned.getvalue())
        self.assertNotIn("mid_ALLIED", conditioned.getvalue())
        with redirect_stderr(StringIO()) as err, self.assertRaises(SystemExit) as missing:
            selector.main(["19", "32", "allied", "1916-05", "0"], xml=self.xml / "missing")
        self.assertEqual(missing.exception.code, 2)
        self.assertIn("GameConstants.xml", err.getvalue())
        for args in ("1916-13 0", "1916-06 -1", "1916-06 0 --age 19", "1916-06 0 --family mid_ALLIED"):
            with redirect_stderr(StringIO()), self.assertRaises(SystemExit) as error:
                selector.main(("19 32 allied " + args).split(), xml=self.xml)
            self.assertEqual(error.exception.code, 2)


load_tests = registered(Selector)
