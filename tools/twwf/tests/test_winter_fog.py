"""Offline checks for the isolated Winter Fog strategic weather private TEST kit."""

import os
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from tools import finish
from tools.twwf import game_data, player_front, winter_fog_test
from tools.twwf import package as pkg
from tools.twwf.tests import registered

ROOT = Path(__file__).resolve().parents[3]

PERS_FIXTURE = (
    b"<AI_Personalities>"
    b"<AIPersonalityTypeClass name='Balanced'>"
    b"<LuaFilename>lua\\AI\\V2_TESTTactical.lua</LuaFilename></AIPersonalityTypeClass>"
    b"<AIPersonalityTypeClass name='BalancedStrategic'>"
    b"<LuaFilename>lua\\AI\\V2_TESTStrategic.lua</LuaFilename></AIPersonalityTypeClass>"
    b"</AI_Personalities>"
)


def _write_stock_fixture(base: Path, *, fog_chance="0.25", missing_fog_state=False):
    ai_dir = base / "lua/lua/AI"
    xml_dir = base / "xml/Objects/Strategic"
    ai_dir.mkdir(parents=True, exist_ok=True)
    xml_dir.mkdir(parents=True, exist_ok=True)
    (ai_dir / "TGWAI.lua").write_text("-- synthetic stock tactical AI\n", encoding="utf-8")
    (ai_dir / "TGWStrategicAI.lua").write_text(
        f"""TGWStrategicAI = {{
    TutorialActive = false,
    WEATHER_CHANCE_WINTER_FOG = {fog_chance},
    WEATHER_CHANCE_SPRING_FOG = 0.25,
    WEATHER_CHANCE_SPRING_STORM = 0.1,
    WEATHER_CHANCE_FALL_FOG = 0.25,
    WEATHER_CHANCE_FALL_STORM = 0.1,
    WEATHER_CHANCE_CLUSTERING = 0.5,
    WEATHER_PRECIPITATION_FRONTLINE = 1.0,
    WEATHER_PRECIPITATION_DECORATIVE = 0.5,
    WeatherStormTotal = 1,
    Weather = {{}},
    HeatMap = {{ [0] = {{ RegionID = 14, FrontLine = true }} }},
    HeatMapSize = 1,
    RegionConnections = {{ [14] = {{}}, [19] = {{}}, [20] = {{}}, [32] = {{}} }},
}}
function TGWStrategicAI:Print() end
function TGWStrategicAI:UpdateWeather()
    if self.TutorialActive then return false end
    local month = PGGame.Get_Campaign_Date_Month()
    for region, weather in pairs(self.Weather) do
        local regionName = "STRATEGIC_REGION_" .. tostring(region)
        PGServer.Remove_Strategic_Region_Effect(regionName, weather)
    end
    self.Weather = {{}}
    local modifier = (math.random() * 0.5) + (Misc.GetDifficulty(0) * 0.1)
    self.Precipitation = month < 7 and (0.1 * (7 - month) * modifier) or (0.1 * (month - 6) * modifier)
    local front = {{}}
    for i = 0, self.HeatMapSize - 1 do
        if self.HeatMap[i].FrontLine then table.insert(front, self.HeatMap[i].RegionID) end
    end
    local total = math.floor(#front * self.Precipitation * self.WEATHER_PRECIPITATION_FRONTLINE)
    local applied_any = false
    while total > 0 do
        local chosen = front[math.random(1, #front)]
        if not self.Weather[chosen] then
            local wt = self:SelectWeatherType(month)
            local regionName = "STRATEGIC_REGION_" .. tostring(chosen)
            if PGServer.Add_Strategic_Region_Effect(regionName, wt) then applied_any = true end
            self.Weather[chosen] = wt
        end
        total = total - 1
    end
    return applied_any
end
function TGWStrategicAI:SelectWeatherType(month)
    local weatherType = "STRATEGIC_REGION_EFFECT_RAINY_SEASON"
    if(month > 11)or(month < 3)then
        weatherType = "STRATEGIC_REGION_EFFECT_BLIZZARD"
    elseif(month > 2)and(month < 5)then
        if(math.random() < self.WEATHER_CHANCE_SPRING_FOG)then
            weatherType = "STRATEGIC_REGION_EFFECT_HEAVY_FOG"
        end
        if(math.random() < self.WEATHER_CHANCE_SPRING_STORM)then
            weatherType = "STRATEGIC_REGION_EFFECT_HEAVY_STORMS"
        end
    elseif(month > 8)then
        if(math.random() < self.WEATHER_CHANCE_FALL_FOG)then
            weatherType = "STRATEGIC_REGION_EFFECT_HEAVY_FOG"
        end
        if(math.random() < self.WEATHER_CHANCE_FALL_STORM)then
            weatherType = "STRATEGIC_REGION_EFFECT_HEAVY_STORMS"
        end
    end
    if(weatherType == "STRATEGIC_REGION_EFFECT_HEAVY_STORMS")then
        if(self.WeatherStormTotal < 1)then
            if(month > 11 or month < 3)then
                weatherType = "STRATEGIC_REGION_EFFECT_BLIZZARD"
            else
                weatherType = "STRATEGIC_REGION_EFFECT_RAINY_SEASON"
            end
        else
            self.WeatherStormTotal = self.WeatherStormTotal - 1
        end
    end
    return weatherType
end
""",
        encoding="utf-8",
    )
    lockout = "" if missing_fog_state else "<entry>TacticalHeavyFogLockout</entry>"
    (xml_dir / "Strategic_Region_Effects.xml").write_text(
        f"""<ObjectTypeList>
  <ObjectTypeClass Name="Strategic_Region_Effect_Heavy_Fog" Classification="StrategicRegionEffect">
    <StrategicRegionEffectComponent>
      <PlayerTacticalModifierStates>
        <entry>TacticalFOWRevealRangeDecrease</entry>
        {lockout}
      </PlayerTacticalModifierStates>
      <WeatherEffectType>Strategic_Map_Pawn_Weather_Fog</WeatherEffectType>
    </StrategicRegionEffectComponent>
  </ObjectTypeClass>
  <ObjectTypeClass Name="Strategic_Region_Effect_Blizzard" Classification="StrategicRegionEffect">
    <StrategicRegionEffectComponent>
      <PlayerTacticalModifierStates>
        <entry>BlizzardFOWRevealRangeDecrease</entry>
      </PlayerTacticalModifierStates>
      <WeatherEffectType>Strategic_Map_Pawn_Weather_Snow</WeatherEffectType>
    </StrategicRegionEffectComponent>
  </ObjectTypeClass>
</ObjectTypeList>
""",
        encoding="utf-8",
    )


class WinterFogTest(unittest.TestCase):
    def test_stock_pin_synthetic_and_private(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            _write_stock_fixture(base)
            winter_fog_test.check_stock(base)

            _write_stock_fixture(base, fog_chance="0.50")
            with self.assertRaises(ValueError):
                winter_fog_test.check_stock(base)

            _write_stock_fixture(base, missing_fog_state=True)
            with self.assertRaises(ValueError):
                winter_fog_test.check_stock(base)

        sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
        if sample:
            winter_fog_test.check_stock(Path(sample) / "ModTools/src")

    def test_isolated_payload_and_replay(self):
        def fake_snapshot(_rev, paths):
            return {p: (ROOT / p).read_bytes() for p in paths}

        with (
            patch.object(pkg, "snapshot", side_effect=fake_snapshot),
            patch.object(pkg, "_personalities", return_value=PERS_FIXTURE),
        ):
            files = winter_fog_test.payload("0" * 40)

        self.assertEqual(tuple(sorted(files)), winter_fog_test.EXPECTED_FILES)
        pers = ET.fromstring(files[player_front.TACTICAL_AI_XML])
        self.assertEqual(
            pers.findtext("AIPersonalityTypeClass[@name='Balanced']/LuaFilename"),
            r"lua\AI\TGWAI.lua",
        )
        self.assertEqual(
            pers.findtext("AIPersonalityTypeClass[@name='BalancedStrategic']/LuaFilename"),
            r"lua\AI\V2_TESTWinterFog.lua",
        )
        self.assertFalse(any("gameconstants" in name.lower() for name in files))

        sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            if sample:
                stock = Path(sample) / "ModTools/src"
            else:
                stock = root / "stock"
                _write_stock_fixture(stock)
            stage = root / "extracted"
            pkg.stage(stage, files)
            game_data.check_xml(stage, stock)
            winter_fog_test.replay(stage, stock)

    def test_seal_winter_fog_via_finish(self):
        rev = "b" * 40

        def fake_snapshot(_rev, paths):
            return {p: (ROOT / p).read_bytes() for p in paths}

        def fake_git(*args):
            if args[0] == "show" and ":" in args[1]:
                return (ROOT / args[1].split(":", 1)[1]).read_bytes()
            raise AssertionError(f"unexpected git call: {args}")

        with tempfile.TemporaryDirectory() as tmp:
            fake_root = Path(tmp)
            work = fake_root / "work"
            _write_stock_fixture(work / "game/ModTools/src")
            with (
                patch.object(pkg, "ROOT", fake_root),
                patch.object(pkg, "WORK", work),
                patch.object(Path, "cwd", return_value=fake_root),
                patch.object(pkg, "revision", return_value=rev) as rev_mock,
                patch.object(pkg, "snapshot", side_effect=fake_snapshot),
                patch.object(pkg, "git", side_effect=fake_git),
                patch.object(pkg, "_personalities", return_value=PERS_FIXTURE),
                patch.object(game_data, "check_xml", return_value=0) as xml_mock,
                patch.object(winter_fog_test, "replay") as replay_mock,
            ):
                rel, digest = finish.build(winner="winter-fog", scale=None)
            rev_mock.assert_called_once_with(winter_fog_test.GUIDE)
            self.assertEqual(rel.name, f"V2-TEST-winter-fog-{rev[:12]}.zip")
            archive = work / rel
            self.assertEqual(pkg.digest(archive.read_bytes()), digest)
            xml_mock.assert_called_once_with(archive.parent / "V2_TEST", work / "game/ModTools/src")
            replay_mock.assert_called_once_with(archive.parent / "V2_TEST", work / "game/ModTools/src")
            with ZipFile(archive) as bundle:
                self.assertEqual(bundle.read("INSTALL.md"), (ROOT / winter_fog_test.GUIDE).read_bytes())
                self.assertEqual(
                    ET.fromstring(bundle.read("V2_TEST/" + pkg.META)).findtext("ModInfo/Name"),
                    "V2_TEST winter-fog",
                )


load_tests = registered(WinterFogTest)
