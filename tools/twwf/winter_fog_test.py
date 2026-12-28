"""Seal the isolated private TEST archive for Winter Fog (Dec-Feb fog draws without winter storms)."""

import os
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import game_data, player_front
from tools.twwf import package as pkg

GUIDE = "docs/tests/winter-fog.md"
ENTRY_SRC = "tools/lua/V2_TESTWinterFog.lua"
ENTRY_DEST = pkg.LUA + "AI/V2_TESTWinterFog.lua"
MOD_LUA = (
    pkg.LUA + "V2/Mechanics/winter_fogData.lua",
    pkg.LUA + "V2/Mechanics/winter_fog.lua",
)
EXPECTED_FILES = tuple(
    sorted(
        (
            pkg.META,
            pkg.CONFIG,
            pkg.ART,
            player_front.TACTICAL_AI_XML,
            ENTRY_DEST,
            *MOD_LUA,
        )
    )
)


def check_stock(src: Path) -> None:
    """Pin stock winter weather selector and Heavy Fog / Blizzard strategic region effects."""
    ai_text = (src / "lua/lua/AI/TGWStrategicAI.lua").read_text(encoding="utf-8", errors="replace")
    for needle in (
        "WEATHER_CHANCE_WINTER_FOG = 0.25",
        "function TGWStrategicAI:SelectWeatherType(month)",
        "if(month > 11)or(month < 3)then",
        'weatherType = "STRATEGIC_REGION_EFFECT_BLIZZARD"',
        "if self.TutorialActive then return false end",
        "PGServer.Remove_Strategic_Region_Effect(regionName, weather)",
    ):
        pkg.require(needle in ai_text)

    effects = ET.parse(src / "xml/Objects/Strategic/Strategic_Region_Effects.xml").getroot()
    (fog,) = effects.findall(
        "ObjectTypeClass[@Name='Strategic_Region_Effect_Heavy_Fog']/StrategicRegionEffectComponent"
    )
    fog_states = {(s.text or "").strip() for s in fog.findall("./PlayerTacticalModifierStates/entry")}
    pkg.require({"TacticalFOWRevealRangeDecrease", "TacticalHeavyFogLockout"} <= fog_states)
    pkg.require((fog.findtext("WeatherEffectType") or "").strip() == "Strategic_Map_Pawn_Weather_Fog")

    (blizz,) = effects.findall(
        "ObjectTypeClass[@Name='Strategic_Region_Effect_Blizzard']/StrategicRegionEffectComponent"
    )
    blizz_states = {(s.text or "").strip() for s in blizz.findall("./PlayerTacticalModifierStates/entry")}
    pkg.require("BlizzardFOWRevealRangeDecrease" in blizz_states)


def _personalities_winter_fog() -> bytes:
    """Keep Balanced tactical AI stock and bind only BalancedStrategic to V2_TESTWinterFog.lua."""
    pers = pkg._personalities(silent=False)
    pkg.require(pers.count(b"V2_TESTTactical.lua") == 1 and pers.count(b"V2_TESTStrategic.lua") == 1)
    result = pers.replace(b"V2_TESTTactical.lua", b"TGWAI.lua").replace(
        b"V2_TESTStrategic.lua", b"V2_TESTWinterFog.lua"
    )
    pkg.require(b"lua\\AI\\TGWAI.lua" in result and b"lua\\AI\\V2_TESTWinterFog.lua" in result)
    return result


def payload(rev: str) -> dict[str, bytes]:
    """Assemble the isolated 7-file Winter Fog TEST payload with stock tactical AI untouched."""
    paths = ["mod/" + pkg.META, ENTRY_SRC, *("mod/" + p for p in MOD_LUA)]
    source = pkg.snapshot(rev, paths)
    links = ET.Element("ModConfigs")
    ET.SubElement(links, "ModConfig")
    files = {
        pkg.META: source["mod/" + pkg.META],
        pkg.CONFIG: pkg.xml_bytes(links),
        player_front.TACTICAL_AI_XML: _personalities_winter_fog(),
        ENTRY_DEST: source[ENTRY_SRC],
        **{p: source["mod/" + p] for p in MOD_LUA},
    }
    pkg._test_identity(
        files,
        "winter-fog",
        "Verify winter (Dec-Feb) draws Heavy Fog (~25%) alongside Blizzard with zero winter storms.",
        "WINTER FOG",
        "STRATEGIC WEATHER    /    DEC-FEB",
    )
    pkg.require(tuple(sorted(files)) == EXPECTED_FILES)
    return files


def replay(root: Path, stock: Path | None) -> None:
    """Replay test_winter_fog.lua against the extracted TEST Lua tree (and real stock when present)."""
    lua = Path(os.environ.get("TWWF_CHECK_ENV", pkg.WORK / "checks")) / "usr/bin/lua5.1"
    args = [str(lua), "tools/lua/test_winter_fog.lua", str(root / pkg.LUA) + "/"]
    if stock is not None:
        args.append(str(stock / "lua") + "/")
    subprocess.run(args, cwd=pkg.ROOT, check=True)


def build() -> tuple[Path, str]:
    """Seal V2-TEST-winter-fog-<rev>.zip from one clean commit. No install or launch."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    src = pkg.WORK / "game/ModTools/src"
    check_stock(src)
    files = payload(rev)
    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))

    def validate(root):
        game_data.check_xml(root, src)
        replay(root, src)

    return pkg._test_archive(rev, out, files, "winter-fog", validate)
