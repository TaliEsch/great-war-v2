"""Offline checks for the isolated Winter Fog strategic weather private TEST kit."""

import os
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import MagicMock, patch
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


def _read_tracked(_rev: str, paths: tuple[str, ...] | list[str]) -> dict[str, bytes]:
    return {rel: (ROOT / rel).read_bytes() for rel in paths}


def _git_show_local(*argv: str) -> bytes:
    if argv[:1] == ("show",) and ":" in argv[1]:
        return (ROOT / argv[1].split(":", 1)[1]).read_bytes()
    raise AssertionError(f"unexpected git invocation: {argv!r}")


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
        with patch.multiple(
            pkg,
            snapshot=MagicMock(side_effect=_read_tracked),
            _personalities=MagicMock(return_value=PERS_FIXTURE),
        ):
            payload_files = winter_fog_test.payload("0" * 40)

        self.assertEqual(tuple(sorted(payload_files)), winter_fog_test.EXPECTED_FILES)
        pers = ET.fromstring(payload_files[player_front.TACTICAL_AI_XML])
        self.assertEqual(
            pers.findtext("AIPersonalityTypeClass[@name='Balanced']/LuaFilename"),
            r"lua\AI\TGWAI.lua",
        )
        self.assertEqual(
            pers.findtext("AIPersonalityTypeClass[@name='BalancedStrategic']/LuaFilename"),
            r"lua\AI\V2_TESTWinterFog.lua",
        )
        self.assertFalse(any("gameconstants" in rel.lower() for rel in payload_files))

        with tempfile.TemporaryDirectory() as tmpdir:
            extracted = Path(tmpdir) / "mod_root"
            pkg.stage(extracted, payload_files)
            private_sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
            if private_sample:
                stock_dir = Path(private_sample) / "ModTools/src"
            else:
                stock_dir = Path(tmpdir) / "stock"
                _write_stock_fixture(stock_dir)
            self.assertGreaterEqual(game_data.check_xml(extracted, stock_dir), 1)
            winter_fog_test.replay(extracted, stock_dir)

    def test_seal_winter_fog_via_finish(self):
        fake_rev = "b" * 40
        with tempfile.TemporaryDirectory() as tmpdir:
            sandbox = Path(tmpdir)
            work_dir = sandbox / "work"
            stock_src = work_dir / "game/ModTools/src"
            _write_stock_fixture(stock_src)
            mock_rev = MagicMock(return_value=fake_rev)
            with (
                patch.multiple(
                    pkg,
                    ROOT=sandbox,
                    WORK=work_dir,
                    revision=mock_rev,
                    snapshot=MagicMock(side_effect=_read_tracked),
                    git=MagicMock(side_effect=_git_show_local),
                    _personalities=MagicMock(return_value=PERS_FIXTURE),
                ),
                patch.object(Path, "cwd", return_value=sandbox),
                patch.object(game_data, "check_xml", return_value=0) as mock_xml,
                patch.object(winter_fog_test, "replay") as mock_replay,
            ):
                rel_zip, sha = finish.build(winner="winter-fog", scale=None)
            mock_rev.assert_called_once_with(winter_fog_test.GUIDE)
            self.assertEqual(rel_zip.name, f"V2-TEST-winter-fog-{fake_rev[:12]}.zip")
            zip_path = work_dir / rel_zip
            self.assertEqual(pkg.digest(zip_path.read_bytes()), sha)
            mod_stage = zip_path.parent / "V2_TEST"
            mock_xml.assert_called_once_with(mod_stage, stock_src)
            mock_replay.assert_called_once_with(mod_stage, stock_src)
            with ZipFile(zip_path) as zf:
                self.assertEqual(zf.read("INSTALL.md"), (ROOT / winter_fog_test.GUIDE).read_bytes())
                meta = ET.fromstring(zf.read(f"V2_TEST/{pkg.META}"))
                self.assertEqual(meta.findtext("ModInfo/Name"), "V2_TEST winter-fog")


load_tests = registered(WinterFogTest)
