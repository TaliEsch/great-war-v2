"""Seal the isolated private TEST archive for Rain in Showers (passing rain waves and dry lulls)."""

import copy
import os
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import game_data
from tools.twwf import package as pkg

GUIDE = "docs/tests/rain-showers.md"
XML_PATH = "Data/XML/WeatherScenarios.xml"
STOCK_REL = "xml/WeatherScenarios.xml"
STOCK_SHA256 = "0d63b852621de69f631a5489e1317c961c6296e5426f02f8561c7ed16589d315"
EXPECTED_SCENARIOS = (
    "Default_Always_Clear",
    "Rain_Random",
    "Rain_Constant",
    "Rain_Constant_NoFog",
    "Snow_Constant",
    "Snow_Flurries_Constant",
)
EXPECTED_PHASES = (
    ("CLEAR", "0.0", "10", "5"),
    ("RAIN", "0.5", "5", "10"),
    ("RAIN", "1.0", "90", "5"),
    ("RAIN", "0.25", "10", "10"),
    ("CLEAR", "0.0", "50", "5"),
    ("RAIN", "1.0", "10", "5"),
    ("CLEAR", "0.0", "40", "5"),
)
EXPECTED_FILES = tuple(sorted((pkg.META, pkg.CONFIG, pkg.ART, XML_PATH)))


def _phase_signature(scenario):
    rows = []
    for phase in scenario.findall("./Patterns/Phase"):
        rows.append(
            (
                (phase.findtext("Weather") or "").strip(),
                (phase.findtext("EmitterIntensity") or "").strip(),
                (phase.findtext("Duration") or "").strip(),
                (phase.findtext("EaseOutDuration") or "").strip(),
            )
        )
    return tuple(rows)


def check_stock(src: Path, *, pin_digest: bool = True) -> bytes:
    """Pin stock WeatherScenarios.xml baseline: 6 active scenarios, Rain_Constant steady, Rain_Random 7-phase."""
    raw = (src / STOCK_REL).read_bytes()
    if pin_digest:
        pkg.require(pkg.digest(raw) == STOCK_SHA256)
    root = ET.fromstring(raw)
    pkg.require(root.tag == "WeatherScenarios")
    names = tuple(node.attrib.get("name", "") for node in root)
    pkg.require(names == EXPECTED_SCENARIOS)

    (rain_const,) = root.findall("WeatherScenarioClass[@name='Rain_Constant']")
    pkg.require((rain_const.findtext("EmitterName") or "").strip() == "FX_Weather_Rain_00.alo")
    pkg.require((rain_const.findtext("RandomizePatternSelection") or "").strip() == "false")
    pkg.require(_phase_signature(rain_const) == (("RAIN", "1.0", "500", "5"),))
    pkg.require(
        all((p.findtext("LightningIntensity") or "").strip() == "0.0" for p in rain_const.findall("./Patterns/Phase"))
    )

    (rain_random,) = root.findall("WeatherScenarioClass[@name='Rain_Random']")
    pkg.require((rain_random.findtext("EmitterName") or "").strip() == "FX_Weather_Rain_00.alo")
    pkg.require(_phase_signature(rain_random) == EXPECTED_PHASES)
    return raw


def patch_weather_scenarios(stock_bytes: bytes) -> bytes:
    """Replace only Rain_Constant's Patterns with stock Rain_Random's 7-phase cycle and zero lightning."""
    root = ET.fromstring(stock_bytes)
    (rain_const,) = root.findall("WeatherScenarioClass[@name='Rain_Constant']")
    (rain_random,) = root.findall("WeatherScenarioClass[@name='Rain_Random']")
    (old_patterns,) = rain_const.findall("Patterns")
    (src_patterns,) = rain_random.findall("Patterns")
    new_patterns = copy.deepcopy(src_patterns)
    for phase in new_patterns.findall("Phase"):
        lightning = phase.find("LightningIntensity")
        pkg.require(lightning is not None)
        lightning.text = "0.0"
    idx = list(rain_const).index(old_patterns)
    rain_const.remove(old_patterns)
    rain_const.insert(idx, new_patterns)
    return pkg.xml_bytes(root)


def _canonical(node):
    return ET.canonicalize(ET.tostring(node, encoding="unicode"), strip_text=True)


def check_rule(xml_bytes: bytes, stock_bytes: bytes) -> None:
    """Verify only Rain_Constant changed, carries the 7 shower/lull phases, and keeps zero lightning."""
    patched = ET.fromstring(xml_bytes)
    stock = ET.fromstring(stock_bytes)
    pkg.require(patched.tag == "WeatherScenarios" and not patched.attrib)
    pkg.require(tuple(node.attrib.get("name", "") for node in patched) == EXPECTED_SCENARIOS)

    for p_node, s_node in zip(patched, stock, strict=True):
        name = p_node.attrib.get("name", "")
        if name != "Rain_Constant":
            pkg.require(_canonical(p_node) == _canonical(s_node))
            continue
        pkg.require((p_node.findtext("EmitterName") or "").strip() == "FX_Weather_Rain_00.alo")
        pkg.require((p_node.findtext("RandomizePatternSelection") or "").strip() == "false")
        pkg.require(_phase_signature(p_node) == EXPECTED_PHASES)
        phases = p_node.findall("./Patterns/Phase")
        pkg.require(len(phases) == len(EXPECTED_PHASES))
        pkg.require(all((p.findtext("LightningIntensity") or "").strip() == "0.0" for p in phases))
        # Compare the entire modified scenario: phase order, fade, fog and every other field.
        (original,) = s_node.findall("Patterns")
        (actual,) = p_node.findall("Patterns")
        (source,) = stock.findall("WeatherScenarioClass[@name='Rain_Random']/Patterns")
        pkg.require(len(phases) == len(source))
        for phase, template in zip(phases, source, strict=True):
            (lightning,) = phase.findall("LightningIntensity")
            lightning.text = template.findtext("LightningIntensity")
        pkg.require(_canonical(actual) == _canonical(source))
        p_node[list(p_node).index(actual)] = original
    pkg.require(_canonical(patched) == _canonical(stock))


def payload(rev: str, stock_bytes: bytes) -> dict[str, bytes]:
    """Assemble the isolated 4-file Rain in Showers TEST payload."""
    source = pkg.snapshot(rev, ["mod/" + pkg.META])
    weather_xml = patch_weather_scenarios(stock_bytes)
    check_rule(weather_xml, stock_bytes)
    links = ET.Element("ModConfigs")
    ET.SubElement(links, "ModConfig")
    files = {
        pkg.META: source["mod/" + pkg.META],
        pkg.CONFIG: pkg.xml_bytes(links),
        XML_PATH: weather_xml,
    }
    pkg._test_identity(
        files,
        "rain-showers",
        "Verify wet battles pass in rain waves and dry lulls (zero lightning) on plain Rain_Constant fields.",
        "RAIN IN SHOWERS",
        "WEATHER SCENARIO    /    SKIRMISH RAIN",
    )
    pkg.require(tuple(sorted(files)) == EXPECTED_FILES)
    return files


def build() -> tuple[Path, str]:
    """Seal V2-TEST-rain-showers-<rev>.zip from one clean commit. No install or launch."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    src = pkg.WORK / "game/ModTools/src"
    stock_bytes = check_stock(src)
    files = payload(rev, stock_bytes)
    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))

    def validate(root):
        game_data.check_xml(root, src)
        check_rule((root / XML_PATH).read_bytes(), stock_bytes)

    return pkg._test_archive(rev, out, files, "rain-showers", validate)
