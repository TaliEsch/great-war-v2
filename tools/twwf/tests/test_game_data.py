"""Synthetic public/private reference checks. No dependency on the game tree."""

import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.twwf import game_data as data
from tools.twwf import package


class ReferenceTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        base = Path(directory.name)
        self.mod = base / "mod"
        self.mod.mkdir()
        self.stock = base / "src"
        self.xml = self.mod / "probe.xml"
        self.script = self.mod / package.LUA / "Probe.lua"
        self.script.parent.mkdir(parents=True)
        xml = self.stock / "xml"
        xml.mkdir(parents=True)
        (xml / "stock.xml").write_text('<ObjectTypeList><ObjectTypeClass Name="Base"/></ObjectTypeList>')
        self.manual = base / "manual.txt"
        self.manual.write_text("   Functions\n   Known_Timer (id)\nMentioned_Timer() is only prose.\n")
        self.pglua = self.stock / "lua/pglua"
        libs = self.pglua / "Libs"
        libs.mkdir(parents=True)
        (libs / "PGServer.lua").write_text("""
local lib = {Flag=true, {"Flag"}}
PG_Merge_Lib_Tables(lib,PG_Require('Libs.Extra'))
return lib
""")
        (libs / "Extra.lua").write_text("""
local function go() end
-- local function fake() end
local lib = {Go=go, Fake=fake, Internal=go, {'Go','Fake'}}
return lib
""")

    def objects(self, body):
        self.xml.write_text(f"<ObjectTypeList>{body}</ObjectTypeList>")
        return data.check_xml(self.mod, self.stock)

    def test_campaign_ground_rejects_missing_repeated_or_misassigned_regions(self):
        source = Path("mod/Data/XML/V2_GroundEffects.xml").read_text()
        self.xml.write_text(source)
        self.assertEqual(data.check_xml(self.mod, None), 11)
        for old, new in (
            ('network="server"', 'network="client"'),
            ('overwrite=""', 'append=""'),
            ('CanInstantiate="false"', 'CanInstantiate="true"'),
            ("Region_Water_00", "Region_Cover_00"),
            ("Capturable_Region_Allied_03", "Capturable_Region_Allied_04"),
            ("Capture_Point_German", "Capture_Point_Allied"),
            ("Muddy_Terrain", "Dry_Terrain"),
            ("<Name>Region_Cover_00</Name>", ""),
            (next(line for line in source.splitlines() if "Region_Water_00" in line), ""),
        ):
            self.xml.write_text(source.replace(old, new, 1))
            with self.subTest(old=old), self.assertRaises(ValueError):
                data.check_xml(self.mod, None)

    def test_forward_reference_modify_and_separate_namespaces(self):
        refs = self.objects("""
<ObjectTypeClass Name="Base" Modify="">
<StartingGeneratorSet><Entry>Later</Entry></StartingGeneratorSet></ObjectTypeClass>
<EffectGeneratorTypeClass Name="Later"><EffectName>Later</EffectName></EffectGeneratorTypeClass>
<EffectTypeClass Name="Later"><ObjectTypes><entry>Base</entry></ObjectTypes></EffectTypeClass>
""")
        self.assertEqual(refs, 3)

    def test_depot_needs_derived_target_and_registered_text(self):
        source = (Path("mod") / package.DEPOT).read_text()
        self.xml.write_text(source)
        self.assertEqual(data.check_xml(self.mod, None), 1)
        with self.assertRaisesRegex(ValueError, "missing Modify target"):
            data.check_xml(self.mod, self.stock)
        (self.stock / "xml/stock.xml").write_text(
            '<ObjectTypeList><ObjectTypeClass Name="STRATEGIC_STRUCTURE_Supply_Depot_01"/></ObjectTypeList>'
        )
        self.assertEqual(data.check_xml(self.mod, self.stock), 1)
        self.xml.write_text(source.replace("TEXT_V2_DEPOT_1", "TEXT_V2_DEPOT_2"))
        for stock in (None, self.stock):
            with self.assertRaisesRegex(ValueError, "unresolved text.*TEXT_V2_DEPOT_2"):
                data.check_xml(self.mod, stock)

    def test_trials_references_are_typed(self):
        source = Path("mod/Data/XML/V2_Trials.xml").read_text()
        labels = Path("mod/Data/Text/V2_Trials.tsv").read_bytes()
        (self.mod / "labels.tsv").write_bytes(labels)
        for name, kind in (
            ("COMPANY_Infantry_French", "ObjectTypeClass"),
            ("Faction2_Strategic", "Faction"),
            ("TEXT_V2_TRIAL_DONE", "text"),
            ("TEXT_V2_TRIAL_DE_GOAL", "text"),
        ):
            self.xml.write_text(source.replace(name, "Unknown"))
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, f"unresolved {kind} 'Unknown'"):
                data.check_xml(self.mod, None)

    def test_upgrade_targets_are_objects(self):
        upgrade = """<ObjectTypeClass Name="Base" Modify=""><StructureComponent>
<UpgradesIntoList overwrite=""><Entry>Other</Entry></UpgradesIntoList>
</StructureComponent></ObjectTypeClass>"""
        self.assertEqual(self.objects(upgrade + '<ObjectTypeClass Name="Other"/>'), 1)
        with self.assertRaisesRegex(ValueError, "unresolved ObjectTypeClass 'Other'"):
            self.objects(upgrade + '<EffectTypeClass Name="Other"/>')

    def test_blocked_structure_needs_an_object(self):
        with self.assertRaisesRegex(ValueError, "unresolved ObjectTypeClass 'Unknown'"):
            self.objects("""
<ObjectTypeClass Name="Base" Modify=""><StrategicRegionEffectComponent><Limiters>
<BlocksStructureTypes><entry>Unknown</entry></BlocksStructureTypes>
</Limiters></StrategicRegionEffectComponent></ObjectTypeClass>
<EffectTypeClass Name="Unknown"/>
""")

    def test_tactical_price_needs_a_standard_attribute(self):
        body = """<ObjectTypeClass Name="Base" Modify=""><AttributeDirectoryComponent>
<DynamicBaseValues><Entry><Key>Base</Key><Value><OverrideValue>1</OverrideValue></Value></Entry></DynamicBaseValues>
</AttributeDirectoryComponent></ObjectTypeClass>"""
        path = self.stock / "xml/attributes.xml"
        template = '<Attributes><AttributeDefinitionClass Name="Base" Type="{}"/></Attributes>'
        path.write_text(template.format("ModifierSet"))
        with self.assertRaisesRegex(ValueError, "unresolved StandardAttribute 'Base'"):
            self.objects(body)
        path.write_text(template.format("Standard"))
        self.assertEqual(self.objects(body), 1)

    def test_tech_requires_a_settable_attribute(self):
        tech = """<ObjectTypeClass Name="Base" Modify=""><TechTreeNodeComponent>
<SetPlayerAttributes><entry><attribute>Base</attribute><modifier_value>1</modifier_value></entry></SetPlayerAttributes>
</TechTreeNodeComponent></ObjectTypeClass>"""
        path = self.stock / "xml/attributes.xml"
        for value in ("", "False", "True"):
            path.write_text(
                f'<Attributes><AttributeDefinitionClass Name="Base"><Settable>{value}</Settable>'
                "</AttributeDefinitionClass></Attributes>"
            )
            if value == "True":
                self.assertEqual(self.objects(tech), 1)
            else:
                with self.assertRaisesRegex(ValueError, "unresolved SettableAttribute 'Base'"):
                    self.objects(tech)

    def test_site_reference_namespaces(self):
        source = (Path("mod") / package.SITE).read_text()
        self.xml.write_text(source)
        self.assertEqual(data.check_xml(self.mod, None), 14)
        for old, error in (
            ('Variant="STRATEGIC_STRUCTURE_Supply_Depot_01"', "ObjectTypeClass"),
            ("<UpgradesTo>STRATEGIC_STRUCTURE_Supply_Depot_01", "ObjectTypeClass"),
            ("<entry>STRATEGIC_STRUCTURE_Supply_Depot_Staging", "ObjectTypeClass"),
            ("<entry>STRATEGIC_STRUCTURE_Supply_Depot_01", "ObjectTypeClass"),
            ("<Faction>Faction2_Strategic", "Faction"),
            ("<EncyclopediaDescriptionTextID>TEXT_V2_DEPOT_SITE_DESC", "text"),
            ("TECH_NODE_Storage_And_Preservation_1", "missing Modify target"),
        ):
            self.xml.write_text(source.replace(old, old.replace("_", "_BAD_", 1), 1))
            with self.subTest(old=old), self.assertRaisesRegex(ValueError, error):
                data.check_xml(self.mod, None)

    def test_invalid_records(self):
        for body, error in [
            ('<ObjectTypeClass Name="Base"/>', "Base"),
            ('<ObjectTypeClass Name="Bad" Modify=""/>', "Bad"),
            ('<ObjectTypeClass Name="Only" Variant="Missing"/>', "Missing"),
            ('<ObjectTypeClass Name="Only" Variant="Only"/>', "Only"),
            ('<ObjectTypeClass Name="A" Variant="B"/><ObjectTypeClass Name="B" Variant="A"/>', "cyclic"),
            ('<ObjectTypeClass Name="A"><Faction>Base</Faction></ObjectTypeClass>', "Faction"),
            ("<ObjectTypeClass/>", "Name"),
            ('<ObjectTypeClass Name="Invalid">', "mismatched"),
            ('<ObjectTypeClass Name="New"><EffectName>Base</EffectName></ObjectTypeClass>', "Base"),
            ('<ObjectTypeClass Name="New"><UnknownType>Base</UnknownType></ObjectTypeClass>', "UnknownType"),
            ('<ObjectTypeClass Name="New"><ObjectTypes/></ObjectTypeClass>', "ObjectTypes"),
            ('<ObjectTypeClass Name="New"><ObjectTypes>Missing</ObjectTypes></ObjectTypeClass>', "Missing"),
            ('<ObjectTypeClass Name="New" Classification="Typo"/>', "Typo"),
            (
                '<EffectTypeClass Name="New"><ComponentTypes><Entry type="Bad"/></ComponentTypes></EffectTypeClass>',
                "Bad",
            ),
        ]:
            with self.subTest(body=body), self.assertRaisesRegex(ValueError, rf"probe.xml:.*{error}"):
                self.objects(body)

    def test_cross_file_duplicate(self):
        (self.mod / "a.XML").write_text('<ObjectTypeList><ObjectTypeClass Name="Upper"/></ObjectTypeList>')
        with self.assertRaisesRegex(ValueError, "duplicate .*upper"):
            self.objects('<ObjectTypeClass Name="upper"/>')

    def test_project_script_and_text(self):
        script = self.script.with_suffix(".LUA")
        script.write_text("return true")
        (self.mod / "ignore.csv").mkdir()
        csv = self.mod / "words.csv"
        csv.write_text("TEXT ID,ENGLISH\nHERE,Hello\n", encoding="utf-16")
        self.xml.write_text("""<Instances><Instance Name="Local"><LuaMapScriptName>lua/Probe.lua</LuaMapScriptName>
<LocationNameTextID>HERE</LocationNameTextID></Instance></Instances>""")
        self.assertEqual(data.check_xml(self.mod, None), 2)
        labels = self.mod / "extra.tsv"
        labels.write_bytes(b"here\tHello\n")
        with self.assertRaisesRegex(ValueError, "duplicate text"):
            data.check_xml(self.mod, None)
        csv.unlink()
        self.assertEqual(data.check_xml(self.mod, None), 2)
        labels.unlink()
        with self.assertRaisesRegex(ValueError, "HERE"):
            data.check_xml(self.mod, None)
        script.unlink()
        self.script.mkdir()
        with self.assertRaisesRegex(ValueError, "Probe.lua"):
            data.check_xml(self.mod, None)

    def test_ai_personalities_and_difficulty_keys(self):
        ai = self.mod / "Data/luaversions/current/lua/AI/V2_BestAI_Tactical.lua"
        ai.parent.mkdir(parents=True, exist_ok=True)
        ai.write_text("return true\n")
        self.xml.write_text(
            '<AI_Personalities><AIPersonalityTypeClass name="Balanced">'
            "<LuaFilename>lua\\AI\\V2_BestAI_Tactical.lua</LuaFilename>"
            "<AvailableInSkirmish>True</AvailableInSkirmish><IsDeveloper>False</IsDeveloper>"
            "<Personality>Balanced</Personality></AIPersonalityTypeClass>"
            '<AIPersonalityTypeClass name="BalancedStrategic">'
            "<LuaFilename>lua\\AI\\TGWStrategicAI.lua</LuaFilename>"
            "<AvailableInSkirmish>False</AvailableInSkirmish><IsDeveloper>False</IsDeveloper>"
            "<Personality>Balanced</Personality></AIPersonalityTypeClass></AI_Personalities>"
        )
        self.assertEqual(data.check_xml(self.mod, None), 2)
        with self.assertRaisesRegex(ValueError, "TGWStrategicAI.lua"):
            data.check_xml(self.mod, self.stock)
        stock_ai = self.stock / "lua/lua/AI/TGWStrategicAI.lua"
        stock_ai.parent.mkdir(parents=True, exist_ok=True)
        stock_ai.write_text("return true\n")
        self.assertEqual(data.check_xml(self.mod, self.stock), 2)
        self.xml.write_text(
            '<AI_Personalities><AIPersonalityTypeClass name="Balanced" Variant="Other"/></AI_Personalities>'
        )
        with self.assertRaisesRegex(ValueError, "unsupported attributes"):
            data.check_xml(self.mod, None)
        self.xml.write_text(
            '<AI_Personalities><AIPersonalityTypeClass name="Balanced">'
            "<LuaFilename>lua\\AI\\Missing.lua</LuaFilename></AIPersonalityTypeClass></AI_Personalities>"
        )
        with self.assertRaisesRegex(ValueError, "Missing.lua"):
            data.check_xml(self.mod, None)
        self.xml.write_text(
            '<AI_Personalities><AIPersonalityTypeClass name="Dup"/>'
            '<AIPersonalityTypeClass name="dup"/></AI_Personalities>'
        )
        with self.assertRaisesRegex(ValueError, "missing/duplicate"):
            data.check_xml(self.mod, None)
        self.xml.write_text(
            "<GameConstants><GameConstantsClass><SkirmishDifficultyInfo>"
            "<Entry><Key>Normal</Key><Value><AIMaxHealthMultiplier>1.0</AIMaxHealthMultiplier></Value></Entry>"
            "</SkirmishDifficultyInfo></GameConstantsClass></GameConstants>"
        )
        self.assertEqual(data.check_xml(self.mod, None), 0)
        self.xml.write_text(
            "<GameConstants><GameConstantsClass><SkirmishDifficultyInfo>"
            "<Entry><Key>BogusTier</Key><Value/></Entry>"
            "</SkirmishDifficultyInfo></GameConstantsClass></GameConstants>"
        )
        with self.assertRaisesRegex(ValueError, "invalid difficulty Key"):
            data.check_xml(self.mod, None)
        self.xml.write_text(
            "<SurfaceEffects><SurfaceFXEventClass Name='V2_BadKey'>"
            "<Settings><Entry><Key>BogusSurface</Key><Value/></Entry></Settings>"
            "</SurfaceFXEventClass></SurfaceEffects>"
        )
        with self.assertRaisesRegex(ValueError, "invalid SurfaceFX Key"):
            data.check_xml(self.mod, None)
        self.xml.write_text(
            "<SurfaceEffects><SurfaceFXEventClass Name='V2_BadBlob'>"
            "<Settings><Entry><Key>DEFAULT</Key><Value>"
            "<TerrainBlob><BlobMaterial>Shadowblob_Does_Not_Exist</BlobMaterial></TerrainBlob>"
            "</Value></Entry></Settings></SurfaceFXEventClass></SurfaceEffects>"
        )
        with self.assertRaisesRegex(ValueError, "unresolved ShadowBlobMtl"):
            data.check_xml(self.mod, None)
        self.xml.write_text(
            "<ObjectTypeList><ObjectTypeClass Name='V2_BadEnv' Classification='Attachment'>"
            "<ActorAnimationComponent><AssetName>p_casepile_00.alo</AssetName>"
            "<EnvironmentAssetNames><Entry><Key>Monsoon</Key><Value>p_casepile_00.alo</Value></Entry>"
            "</EnvironmentAssetNames></ActorAnimationComponent></ObjectTypeClass></ObjectTypeList>"
        )
        with self.assertRaisesRegex(ValueError, "invalid EnvironmentAssetNames Key"):
            data.check_xml(self.mod, None)
        self.xml.write_text(
            "<ObjectTypeList><EffectTypeClass Name='V2_BadSfx'><Class>AlwaysEffectClass</Class>"
            "<ComponentTypes><Entry type='SurfaceFXEffectComponentTypeClass'>"
            "<SurfaceFXName>SURFACEFX_Does_Not_Exist</SurfaceFXName>"
            "</Entry></ComponentTypes></EffectTypeClass></ObjectTypeList>"
        )
        with self.assertRaisesRegex(ValueError, "unresolved SurfaceFXEventClass"):
            data.check_xml(self.mod, None)

    def lua(self, source):
        self.script.write_text(source)
        return data.check_lua(self.mod, self.stock, self.manual)

    def test_folded_module_names_are_unique_even_across_folders(self):
        alternate = self.script.parent / "Mechanics/probe.LUA"
        alternate.parent.mkdir()
        alternate.write_text("return {id='probe'}")
        with self.assertRaisesRegex(ValueError, "ambiguous Lua filename"):
            self.lua("return {}")
        alternate.rename(alternate.with_name("probeData.lua"))
        self.lua("return {}")

    def test_lexical_scope_exports_imports_and_manual(self):
        (self.script.parent / "Local.lua").write_text("return {}")
        count = self.lua("""--[=[ PGServer.NotThere() ]=]
local imported=require 'Local'
local Go = 'PGGame.Nope()' .. [==[Another_Missing()]==]
local function run(PGGame) PGGame:Fake() end
local function Mentioned_Timer() return 1 end
imported.Run(Go,Mentioned_Timer(),run)
local server=type(PGServer)=='table' and PGServer or {}
pcall(server['Go'])
server:Go()
PGServer.Go()
Known_Timer()
""")
        self.assertEqual(count, 2)

    def test_unknowns_are_errors(self):
        for source, symbol in [
            ("PGServer:Typo()", "PGServer.Typo"),
            ("(Hidden() and PGServer).Go()", "Hidden"),
            ("PGServer.Go = function() end", "PGServer.Go"),
            ("print(require)", "require"),
            ("PGGame.Go()", "PGGame.Go"),
            ("PGServer.Fake()", "Fake"),
            ("PGServer.Internal()", "Internal"),
            ("PGServer.Flag()", "Flag"),
            ("pcall(PGServer.Bad)", "Bad"),
            ('local m=PGServer; m["Typo"]()', "Typo"),
            ('local m=type(PGServer)=="table" and PGServer or {}; print(m.Bad)', "Bad"),
            ("local m=PGServer; m[key]()", "PGServer"),
            ("local m=PGServer; print(m)", "PGServer"),
            ("local m=PGServer; m={}; m.Go()", "PGServer"),
            ("local f=PGServer.Bad; f()", "Bad"),
            ("local function f() local PGServer = {} end; PGServer.Nope()", "Nope"),
            ("Mentioned_Timer()", "Mentioned_Timer"),
            ("do local function Local() end end; Local()", "Local"),
            ('require("Missing")', "Missing"),
            ("require(name)", "require"),
            ('pcall(require,"Missing")', "require"),
            ('local run=pcall; run(require,"Missing")', "require"),
            ("local r=require; r(name)", "require"),
            ("PGServer.Go(", "invalid Lua"),
        ]:
            with self.subTest(source=source), self.assertRaisesRegex(ValueError, rf"Probe.lua:.*{symbol}"):
                self.lua(source)

    def test_map_callbacks_need_matching_import_and_definition(self):
        module = "MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01"
        source = f'require("{module}")\nMain()'
        path = self.stock / "lua/lua/MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua"
        path.parent.mkdir(parents=True)
        path.write_text("function Main() end")
        self.assertEqual(self.lua(source), 0)
        with self.assertRaisesRegex(ValueError, "Main"):
            self.lua("Main()")
        with self.assertRaisesRegex(ValueError, "VictoryCPCheck"):
            self.lua(source + "\nVictoryCPCheck()")
        call = source + "\npcall(TGWStrategicEventManager.StartStrategicEvent,TGWStrategicEventManager,'CARD')"
        method = "function TGWStrategicEventManager:StartStrategicEvent(name) end"
        path.write_text("function Main() end\n" + method)
        with self.assertRaisesRegex(ValueError, "StartStrategicEvent"):
            self.lua(call)
        self.script.unlink()
        self.script = self.script.parent / "MapScripts/V2_Upkeep.lua"
        self.script.parent.mkdir()
        for prefix in ("local ", "local TGWStrategicEventManager={}\n"):
            with self.subTest(prefix=prefix), self.assertRaisesRegex(ValueError, "StartStrategicEvent"):
                path.write_text("function Main() end\n" + prefix + "TGWStrategicEventManager={}\n" + method)
                self.lua(call)
        path.write_text("function Main() end\n" + method)
        self.assertEqual(self.lua(call), 0)
        with self.assertRaisesRegex(ValueError, "StartStrategicEvent"):
            self.lua(call.splitlines()[-1])
        path.write_text("local function Main() end")
        with self.assertRaisesRegex(ValueError, "Main"):
            self.lua(source)

    def test_handover_getters_require_exact_entry_and_private_export(self):
        source = "return PGGame.Get_Trench_Occupied_By_Company(1)"
        self.check_reader_scope("Handover", source, "PGServer.Kill_Object(1)")

    def test_point_queries_are_scoped_to_the_joint_reader(self):
        source = "return PGGame.Collect_Trench_Objects_Connected_To_Point(1, 2, 0)"
        self.check_reader_scope("Joints", source, "PGGame.Get_Object_Owner_Player(1)")

    def test_private_projection_is_checked_without_loans_to_player_packages(self):
        folder = self.mod.parent / "return"
        folder.mkdir()
        entry = folder / "V2_Return.lua"
        self.script.write_text("return true")
        entry.write_text("return V2Engine.Get_Info")
        self.assertEqual(data.check_adapters(self.mod, folder, None, None), 1)
        self.assertEqual(data.check_lua(self.mod, None, None), 0)
        with self.assertRaisesRegex(ValueError, "TEST content"):
            package.player_only({str(entry): entry.read_bytes()})
        entry.write_text("return V2Engine.Set_Object_Health")
        with self.assertRaisesRegex(ValueError, "undocumented Lua"):
            data.check_adapters(self.mod, folder, None, None)
        path = self.script.parent / "MapScripts" / entry.name
        path.parent.mkdir()
        path.write_text("return true")
        with self.assertRaisesRegex(ValueError, "invalid private adapter"):
            data.check_adapters(self.mod, folder, None, None)

    def test_first_field_uses_only_its_stock_timer_and_read_bridge(self):
        path = self.script.parent / "MapScripts/V2_FirstField.lua"
        path.parent.mkdir()
        load = 'require("MapScripts.FAR_20x22_MAP_03")\n'
        timer = "function CTrenchPauseTimer() return V2Engine.Get_Trench_Links end"
        path.write_text(load + timer)
        self.assertEqual(data.check_lua(self.mod, None, None), 1)
        stock = self.stock / "lua/lua/MapScripts/FAR_20x22_MAP_03.lua"
        stock.parent.mkdir(parents=True)
        stock.write_text("local function CTrenchPauseTimer() end")
        with self.assertRaisesRegex(ValueError, "CTrenchPauseTimer"):
            data.check_lua(self.mod, self.stock, self.manual)
        stock.write_text("function CTrenchPauseTimer() end")
        self.assertEqual(data.check_lua(self.mod, self.stock, self.manual), 1)
        orders = self.script.parent / "MapScripts/V2_MarchOrders.lua"
        orders.write_text('require("MapScripts.V2_FirstField")\nfunction CTrenchPauseTimer() end\n')
        self.assertEqual(data.check_lua(self.mod, self.stock, self.manual), 1)
        orders.unlink()
        path.write_text(load + "function FillTrenchDataByInstance() end")
        with self.assertRaisesRegex(ValueError, "FillTrenchDataByInstance"):
            data.check_lua(self.mod, self.stock, self.manual)
        stock.write_text("function FillTrenchDataByInstance() end")
        self.assertEqual(data.check_lua(self.mod, self.stock, self.manual), 0)
        # Project the real entry as well; its shared Lua rules are local imports.
        folder = self.mod.parent / "field"
        folder.mkdir()
        (folder / path.name).write_bytes((package.ROOT / "tools/lua/return" / path.name).read_bytes())
        self.assertGreaterEqual(data.check_adapters(package.ROOT / "mod", folder, None, None), len(data.FIELD_LINK))
        for probe in (
            timer,
            "return V2Engine.Consume_Tactical_Return",
            "return V2Engine.Set_Object_Health",
            "V2Engine.Get_Object_Health = nil",
            'local f=PG_Import("Libs.FrameUpdate")',
            "return PGServer.Create_Object",
        ):
            path.write_text(probe)
            with self.subTest(probe=probe), self.assertRaisesRegex(ValueError, "V2_FirstField.lua:"):
                data.check_lua(self.mod, None, None)
        path.unlink()
        for probe in (load + timer, "return V2Engine.Get_Trench_Links", "return PGGame.Get_Object_X"):
            with self.subTest(probe=probe), self.assertRaisesRegex(ValueError, "Probe.lua:"):
                self.lua(probe)

    def test_only_first_field_can_read_verified_forts(self):
        path = self.script.parent / "MapScripts/V2_FirstField.lua"
        path.parent.mkdir()
        name = "TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_A_01"
        load = f'return require("{name}")'
        with self.assertRaisesRegex(ValueError, "unexpected fort"):
            self.lua(load)
        self.script.write_text("return true")
        path.write_text(load)
        with self.assertRaisesRegex(ValueError, "unresolved require"):
            data.check_lua(self.mod, self.stock, self.manual)
        fort = self.stock / "lua/lua" / Path(*name.split(".")).with_suffix(".lua")
        fort.parent.mkdir(parents=True)
        fort.write_text("return {}")
        self.assertEqual(data.check_lua(self.mod, self.stock, self.manual), 0)
        path.write_text(load.replace("A_01", "D_01"))
        with self.assertRaisesRegex(ValueError, "unresolved require"):
            data.check_lua(self.mod, None, None)

    def test_config_cannot_replace_a_registration(self):
        for tag in ("AdditionalGameObjectXMLFiles", "AdditionalInstancesXMLFiles"):
            root = data.ET.fromstring(f"<ModConfig><{tag}/><{tag}/></ModConfig>")
            with self.assertRaisesRegex(ValueError, "duplicate registration group"):
                list(data.references(root, "config"))

    def test_endless_probe_belongs_only_to_campaign_entries(self):
        folder = self.script.parent / "MapScripts"
        folder.mkdir()
        for script in ("V2_Bread", "V2_Guided_German", "V2_BreadCopy"):
            entry = folder / f"{script}.lua"
            entry.write_text("PGGame.Get_Campaign_Custom_Difficulty_Endless()")
            # A local exception cannot override a supplied API reference.
            with self.assertRaisesRegex(ValueError, "Endless"):
                data.check_lua(self.mod, self.stock, self.manual)
            if script == "V2_BreadCopy":
                with self.assertRaisesRegex(ValueError, "Endless"):
                    data.check_lua(self.mod, None, None)
            else:
                self.assertEqual(data.check_lua(self.mod, None, None), 1)
            entry.unlink()

    def test_bread_chain_has_one_source_of_main(self):
        folder = self.script.parent / "MapScripts"
        folder.mkdir()
        stock = self.stock / "lua/lua/MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua"
        stock.parent.mkdir(parents=True)
        stock.write_text("function Main() end")
        observer, launch, bread = (folder / f"V2_{part}.lua" for part in ("Return", "MarchLaunch", "Bread"))
        observer.write_text("require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')")
        launch.write_text("require('MapScripts.V2_Return')")
        bread.write_text("require('MapScripts.V2_MarchLaunch')\nMain()")
        self.assertEqual(data.check_lua(self.mod, self.stock, self.manual), 0)
        for path, replacement in (
            (stock, "local function Main() end"),
            (launch, ""),
            (bread, "Main()"),
            (observer, ""),
        ):
            source = path.read_text()
            path.write_text(replacement)
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, "Main"):
                data.check_lua(self.mod, self.stock, self.manual)
            path.write_text(source)
        guided = bread.rename(folder / "V2_Guided_German.lua")
        self.assertEqual(data.check_lua(self.mod, self.stock, self.manual), 0)
        guided.write_text("Main()")
        with self.assertRaisesRegex(ValueError, "Main"):
            data.check_lua(self.mod, self.stock, self.manual)
        guided.rename(bread)
        bread.write_text("require('MapScripts.V2_MarchLaunch')\nMain()")
        bread.rename(folder / "V2_Similar.lua")
        with self.assertRaisesRegex(ValueError, "Main"):
            data.check_lua(self.mod, self.stock, self.manual)

    def test_frost_requires_the_campaign_weather_callback(self):
        folder = self.script.parent / "MapScripts"
        folder.mkdir()
        cold = folder / "V2_Ground_Frost.lua"
        painted = folder / "V2_Ground_Painted.lua"
        cold.write_text("function Check_Weather() end")
        hook = "require('MapScripts.V2_Ground_Frost')"
        campaign = "require('MapScripts.FAR_20x22_MAP_03')"
        for script in (hook, hook + "\n" + campaign):
            painted.write_text(script)
            with self.subTest(script=script), self.assertRaisesRegex(ValueError, "no stock weather"):
                data.check_lua(self.mod, None, None)
        painted.write_text(campaign + "\n" + hook)
        self.assertEqual(data.check_lua(self.mod, None, None), 0)
        stock = self.stock / "lua/lua/MapScripts/FAR_20x22_MAP_03.lua"
        stock.parent.mkdir(parents=True)
        stock.write_text("local function Check_Weather() end")
        with self.assertRaisesRegex(ValueError, "no stock weather"):
            data.check_lua(self.mod, self.stock, self.manual)
        stock.write_text(cold.read_text())
        self.assertEqual(data.check_lua(self.mod, self.stock, self.manual), 0)
        painted.rename(folder / "V2_Similar.lua")
        with self.assertRaisesRegex(ValueError, "no stock weather"):
            data.check_lua(self.mod, self.stock, self.manual)

    def test_march_roles_cannot_loan_each_other_native_writes(self):
        folder = self.script.parent / "MapScripts"
        folder.mkdir()
        for role, field in [("Launch", "Set_Native_Recreate"), ("Orders", "Remove_Structure")]:
            path = folder / f"V2_March{role}.lua"
            path.write_text(f"return V2Engine.{field}, V2Engine.Get_Native_Recreate_Suppressed")
            self.assertEqual(data.check_lua(self.mod, None, None), 2)
            path.unlink()
            for name in ("FirstField", "Return", "MarchRules", "MarchOrders" if role == "Launch" else "MarchLaunch"):
                probe = folder / f"V2_{name}.lua"
                probe.write_text(f"return V2Engine.{field}")
                with self.subTest(probe=probe), self.assertRaisesRegex(ValueError, field):
                    data.check_lua(self.mod, None, None)
                probe.unlink()
        observer, orders = folder / "V2_FirstField.lua", folder / "V2_MarchOrders.lua"
        observer.write_text("require('MapScripts.FAR_20x22_MAP_03')")
        answer = "function ServerTacticalStrategicScriptEvent_Handler(data) end"
        orders.write_text(answer)
        with self.assertRaisesRegex(ValueError, "ServerTacticalStrategic"):
            data.check_lua(self.mod, None, None)
        orders.write_text("require('MapScripts.V2_FirstField')\n" + answer)
        self.assertEqual(data.check_lua(self.mod, None, None), 0)
        stock = self.stock / "lua/lua/MapScripts/FAR_20x22_MAP_03.lua"
        stock.parent.mkdir(parents=True)
        stock.write_text("local " + answer)
        with self.assertRaisesRegex(ValueError, "ServerTacticalStrategic"):
            data.check_lua(self.mod, self.stock, self.manual)
        stock.write_text(answer)
        self.assertEqual(data.check_lua(self.mod, self.stock, self.manual), 0)

    def test_return_bridge_is_named_and_local_to_the_entry(self):
        path = self.script.parent / "MapScripts/V2_Return.lua"
        path.parent.mkdir()
        load = 'local f = PG_Import("Libs.FrameUpdate")\n'
        call = "f.Register_Function(nil); return {Log=V2Engine.Log}"
        path.write_text(load + call)
        self.assertEqual(data.check_lua(self.mod, None, None), 2)
        lib = self.pglua / "Libs/FrameUpdate.lua"
        with self.assertRaisesRegex(ValueError, "missing frame library"):
            data.check_lua(self.mod, self.stock, self.manual)
        lib.write_text('local lib = {Register_Function=function() end, {"Register_Function"}}; return lib')
        self.assertEqual(data.check_lua(self.mod, self.stock, self.manual), 2)
        path.write_text(load + "f.Unregister_Function(nil)")
        with self.assertRaisesRegex(ValueError, "Unregister_Function"):
            data.check_lua(self.mod, self.stock, self.manual)
        for probe in (
            "local e=V2Engine; return e.KV_Get",
            "return V2Engine.KV_Clear",
            "return V2Engine[next({})]",
            "V2Engine.Log=nil",
            "return PG_Import",
            'local g=PG_Import; g("Libs.FrameUpdate")',
            'PG_Import("Libs.PGClient")',
            "PG_Import(tostring(1))",
            'PG_Import("Libs.FrameUpdate", 3)',
            load + "FrameUpdate.Register_Function(nil)",
            'return PG_Import("Libs.FrameUpdate")',
            'local function helper(v) return v end; helper(PG_Import("Libs.FrameUpdate"))',
            'local t={PG_Import("Libs.FrameUpdate")}',
            'V2_F=PG_Import("Libs.FrameUpdate"); V2_F.Remove_All()',
            'local a=PG_Import("Libs.FrameUpdate"); return a',
            'PG_Import("Libs.FrameUpdate").Remove_All()',
            load + "f.Remove_All()",
            load + "f.Register_Function=nil",
            load + "f[next({})]()",
        ):
            path.write_text(probe)
            with self.subTest(probe=probe), self.assertRaisesRegex(ValueError, "V2_Return.lua:"):
                data.check_lua(self.mod, None, None)
        path.unlink()
        for source in (load, "return V2Engine.KV_Get"):
            with self.assertRaisesRegex(ValueError, "Probe.lua:"):
                self.lua(source)

    def test_craters_require_exact_decoration_meshes_and_scoped_api(self):
        path = self.script.parent / "V2/Mechanics/cratersData.lua"
        path.parent.mkdir(parents=True)
        meshes = ["pr_ob_craterMesh_02", "pr_ob_craterMesh_04", "pr_ob_craterMesh_06"]
        source = "return {" + ",".join("{mesh='" + name + "'}" for name in meshes) + "}"
        path.write_text(source)
        props = self.stock / "xml/Objects/Props/Props_Test.xml"
        props.parent.mkdir(parents=True)
        body = "".join(f'<ObjectTypeClass Name="{name}" Classification="Decoration"/>' for name in meshes)
        props.write_text("<ObjectTypeList>" + body + "</ObjectTypeList>")
        self.check_reader_scope("Craters", "return PGServer.Create_Object", "return PGServer.Kill_Object")
        for wrong in ("'Firing_Trench_Basic'", "'pr_ob_craterMesh_06'", "dynamic"):
            path.write_text(source.replace("'pr_ob_craterMesh_04'", wrong))
            with self.assertRaisesRegex(ValueError, "invalid crater decoration"):
                data.check_lua(self.mod, None, None)
        path.write_text(source)
        props.write_text("<ObjectTypeList>" + body.replace("Decoration", "Building", 1) + "</ObjectTypeList>")
        with self.assertRaisesRegex(ValueError, "missing crater decoration"):
            data.check_lua(self.mod, self.stock, self.manual)

    def check_reader_scope(self, name, source, forbidden):
        self.script.write_text(source)
        with self.assertRaisesRegex(ValueError, "undocumented Lua"):
            data.check_lua(self.mod, None, None)
        path = self.script.parent / f"MapScripts/V2_{name}.lua"
        path.parent.mkdir()
        self.script.rename(path)
        self.assertEqual(data.check_lua(self.mod, None, None), 1)
        with self.assertRaisesRegex(ValueError, "undocumented Lua"):
            data.check_lua(self.mod, self.stock, self.manual)
        path.write_text(forbidden)
        with self.assertRaisesRegex(ValueError, "undocumented Lua"):
            data.check_lua(self.mod, None, None)

    def test_project_field_not_callable(self):
        self.script.write_text("if PG.IsLoad then PGGame.Get_Instance_Name() end")
        self.assertEqual(data.check_lua(self.mod, None, None), 1)
        for source in ("PG.IsLoad()", "local f=PG.IsLoad; f()", "pcall(PG.IsLoad)"):
            self.script.write_text(source)
            with self.subTest(source=source), self.assertRaisesRegex(ValueError, "PG.IsLoad"):
                data.check_lua(self.mod, None, None)

    def test_stock_xml_types_and_enum_directory(self):
        xml = self.stock / "xml"
        (xml / "Enum").mkdir()
        (xml / "Enum/values.xml").write_text("<0/>")
        (xml / "classes.xml").write_text("<ObjectClassifications><Key>Faction</Key></ObjectClassifications>")
        (xml / "types.xml").write_text("""<ObjectTypeList>
<ObjectTypeClass Name="Team" Classification="Faction"/>
<EffectTypeClass Name="Cost"><ComponentTypes><Entry type="Price"/></ComponentTypes></EffectTypeClass>
<EffectGeneratorTypeClass Name="Check"><GeneratorEntryTypes><Entry type="Trigger"/></GeneratorEntryTypes>
</EffectGeneratorTypeClass></ObjectTypeList>""")
        body = """<ObjectTypeClass Name="New" Classification="Faction"><Faction>Team</Faction></ObjectTypeClass>
<EffectTypeClass Name="Change"><ComponentTypes><Entry type="Price"/></ComponentTypes></EffectTypeClass>
<EffectGeneratorTypeClass Name="Start"><GeneratorEntryTypes><Entry type="Trigger"/></GeneratorEntryTypes>
</EffectGeneratorTypeClass>"""
        self.assertEqual(self.objects(body), 4)
        with self.assertRaisesRegex(ValueError, "ComponentTypes.*Trigger"):
            self.objects(body.replace("Price", "Trigger"))
        with self.assertRaisesRegex(ValueError, "GeneratorEntryTypes.*Price"):
            self.objects(body.replace("Trigger", "Price"))

    def test_private_sandbox_and_nonliteral_exports(self):
        sandbox = self.pglua / "Utils/Sandbox.lua"
        sandbox.parent.mkdir()
        sandbox.write_text("""local sandbox_accessible_globals
sandbox_accessible_globals = {PG=false}
sandbox_accessible_globals = {PG={"IsLoad", Nested={"Hidden"}, 1}}""")
        (self.pglua / "Libs/Extra.lua").write_text("""local lib = {[key]=function() end, {key}}
PG_Merge_Lib_Tables(lib)
return lib""")
        self.assertEqual(self.lua("return PG.IsLoad"), 0)
        for source, error in [
            ("PG.IsLoad()", "PG.IsLoad"),
            ("return PG.Hidden", "PG.Hidden"),
            ("local k='IsLoad'; return PG[k]", r"PG\.\?"),
            ("local k='Go'; PGServer[k]()", r"PGServer\.\?"),
        ]:
            with self.subTest(source=source), self.assertRaisesRegex(ValueError, rf"Probe.lua:.*{error}"):
                self.lua(source)
        sandbox.write_text('local sandbox_accessible_globals = {PG={"?"}}')
        with self.assertRaisesRegex(ValueError, r"Sandbox.lua:.*invalid API identifier.*\?"):
            self.lua("return PG.IsLoad")

    def test_shared_merge_in_same_and_later_batches(self):
        libs = self.pglua / "Libs"
        for root, target in [("PGGame", "Extra"), ("PGClient", "Bridge"), ("Bridge", "Extra")]:
            (libs / f"{root}.lua").write_text(
                f'local lib = {{}}\nPG_Merge_Lib_Tables(lib, PG_Require("Libs.{target}"))\nreturn lib'
            )
        self.assertEqual(self.lua("PGGame.Go(); PGServer.Go(); PGClient.Go(); Go()"), 4)

    def test_misc_forwarding_and_override(self):
        misc = self.pglua / "Design/Misc.lua"
        misc.parent.mkdir()
        misc.write_text('local lib = {Show=function() end, {"Show"}}; return lib')
        source = """local stock=Misc
Misc={}
for key,fn in pairs(stock) do Misc[key]=fn end
function Misc.Show() return stock.Show() end
Misc.Show()"""
        self.assertEqual(self.lua(source), 1)
        with self.assertRaisesRegex(ValueError, "Misc.Bad"):
            self.lua(source.replace("function Misc.Show", "function Misc.Bad"))
        with self.assertRaisesRegex(ValueError, "Misc"):
            self.lua(source.replace("Misc[key]=fn", "Misc[key]=key"))

    def test_mod_globals_belong_to_the_defining_script(self):
        self.assertEqual(self.lua("function V2_Run() end; V2_Run()"), 0)
        (self.script.parent / "Other.lua").write_text("function V2_Run() end")
        with self.assertRaisesRegex(ValueError, "Probe.lua:.*V2_Run"):
            self.lua("V2_Run()")

    def test_no_implicit_fallback(self):
        self.manual.unlink()
        with self.assertRaisesRegex(FileNotFoundError, "manual.txt"):
            self.lua("PGGame.Get_Instance_Name()")
        with self.assertRaisesRegex(ValueError, "missing .xml"):
            data.check_xml(self.mod, self.stock / "absent")
        with (
            patch.object(sys, "argv", ["game_data", "--project-only", "--stock", "src"]),
            contextlib.redirect_stderr(io.StringIO()),
            self.assertRaises(SystemExit) as failure,
        ):
            data.main()
        self.assertNotEqual(failure.exception.code, 0)

    def test_ai_strategic_entry_allowlist_and_pgai_library(self):
        stock_ai = self.stock / "lua/lua/AI/TGWStrategicAI.lua"
        stock_ai.parent.mkdir(parents=True, exist_ok=True)
        stock_ai.write_text("TGWStrategicAI = {}\nfunction InitializeAI() end\nfunction UpdateAI() end\n")
        pgai = self.pglua / "Libs/AI/PGAI.lua"
        pgai.parent.mkdir(parents=True, exist_ok=True)
        pgai.write_text(
            'local lib = {AIUtilStrategic_Build_Object=function() end, {"AIUtilStrategic_Build_Object"}}\nreturn lib\n'
        )
        entry = self.mod / "Data/luaversions/current/lua/AI/V2_BestAI_Strategic.lua"
        entry.parent.mkdir(parents=True, exist_ok=True)
        entry.write_text(
            "require('AI.TGWStrategicAI')\n"
            "V2_BestAI_StratState = type(V2_BestAI_StratState) == 'table' and V2_BestAI_StratState or {}\n"
            "function InitializeAI()\n"
            "    local ok = type(TGWStrategicAI) == 'table' and PGGame ~= nil\n"
            "    return ok and PGAI.AIUtilStrategic_Build_Object('X', 0)\n"
            "end\n"
        )
        self.assertGreaterEqual(data.check_lua(self.mod, None, self.manual), 1)
        self.assertGreaterEqual(data.check_lua(self.mod, self.stock, self.manual), 1)
        entry.write_text(entry.read_text() + "function V2_Bad() return PGAI.Unauthorized_Call() end\n")
        with self.assertRaisesRegex(ValueError, "Unauthorized_Call"):
            data.check_lua(self.mod, self.stock, self.manual)

    def test_xml_network_attribute_and_instance_variant_parity(self):
        (self.mod / "labels.tsv").write_bytes(b"TEXT_MAP\tMap\nTEXT_DESC\tDesc\n")
        (self.stock / "xml/Instances.xml").write_text(
            "<Instances>"
            '<Instance Name="Base_SimpleRTS_Skirmish_Instance"><IsSkirmishMap>true</IsSkirmishMap></Instance>'
            '<Instance Name="Base_SimpleRTS_Campaign_Region_Instance"/>'
            '<Instance Name="FAR_20x22_MAP_03" Variant="Base_SimpleRTS_Skirmish_Instance">'
            "<MapFileName>FAR_20x22_MAP_03.ted</MapFileName>"
            "<LocationNameTextID>TEXT_MAP</LocationNameTextID>"
            '<LocationDescriptionTextID network="client">TEXT_DESC</LocationDescriptionTextID>'
            '<MapFlagPosition network="client"><X>10</X><Y>20</Y></MapFlagPosition>'
            "</Instance>"
            "</Instances>"
        )
        (self.stock / "xml/factions.xml").write_text(
            "<ObjectTypeList>"
            '<ObjectTypeClass Name="Faction1" Classification="Faction"/>'
            '<ObjectTypeClass Name="Faction2" Classification="Faction"/>'
            "</ObjectTypeList>"
        )
        valid = (
            '<Instances><Instance Name="V2_TEST_MODSETTINGS" Variant="Base_SimpleRTS_Skirmish_Instance">'
            "<LocationNameTextID>TEXT_MAP</LocationNameTextID>"
            '<LocationDescriptionTextID network="client">TEXT_DESC</LocationDescriptionTextID>'
            "<MapFileName>FAR_20x22_MAP_04_1918.ted</MapFileName>"
            "<MPSkirmishAttackerFaction>Faction1</MPSkirmishAttackerFaction>"
            "<MPSkirmishDefenderFaction>Faction2</MPSkirmishDefenderFaction>"
            '<MapFlagPosition network="client"><X>187</X><Y>421</Y></MapFlagPosition>'
            "</Instance></Instances>"
        )
        self.xml.write_text(valid)
        self.assertEqual(data.check_xml(self.mod, None), 5)
        self.assertEqual(data.check_xml(self.mod, self.stock), 5)

        # P224b regression: missing network="client" on LocationDescriptionTextID or MapFlagPosition fails.
        for bad, pattern in (
            (
                valid.replace('<LocationDescriptionTextID network="client">', "<LocationDescriptionTextID>"),
                "LocationDescriptionTextID requires network='client'",
            ),
            (
                valid.replace(
                    '<LocationDescriptionTextID network="client">', '<LocationDescriptionTextID network="server">'
                ),
                "LocationDescriptionTextID requires network='client'",
            ),
            (
                valid.replace('<MapFlagPosition network="client">', "<MapFlagPosition>"),
                "MapFlagPosition requires network='client'",
            ),
            (
                valid.replace('Variant="Base_SimpleRTS_Skirmish_Instance"', 'Variant="FAR_20X22_MAP_03"'),
                "must inherit a stock skirmish base",
            ),
        ):
            self.xml.write_text(bad)
            for stock in (None, self.stock):
                with (
                    self.subTest(pattern=pattern, stock=stock is not None),
                    self.assertRaisesRegex(ValueError, pattern),
                ):
                    data.check_xml(self.mod, stock)

        # Concrete map Variant is also rejected for non-skirmish MapFileName instances in stock mode.
        self.xml.write_text(
            '<Instances><Instance Name="V2_CUSTOM_CAMPAIGN" Variant="FAR_20x22_MAP_03">'
            "<MapFileName>CUSTOM.ted</MapFileName>"
            "</Instance></Instances>"
        )
        with self.assertRaisesRegex(ValueError, "cannot inherit concrete map Variant"):
            data.check_xml(self.mod, self.stock)

        # Stock-derived never-network tag rejects invented network attribute.
        self.xml.write_text(valid.replace("<LocationNameTextID>", '<LocationNameTextID network="client">'))
        with self.assertRaisesRegex(ValueError, "LocationNameTextID has unexpected network='client'"):
            data.check_xml(self.mod, self.stock)

    def test_xml_parity_path_aware_unnamed_records_and_variant_chains(self):
        # 1. Parent-aware keying keeps ComponentTypes/Entry (network='server') separate from ObjectTypes/Entry.
        (self.stock / "xml/Effects.xml").write_text(
            "<ObjectTypeList>"
            '<ObjectTypeClass Name="TargetUnit"/>'
            '<EffectTypeClass Name="StockEffect"><Class>AlwaysEffectClass</Class>'
            "<ComponentTypes>"
            '<Entry Name="Comp" network="server" type="ModifyPlayerObjectPriceEffectComponentTypeClass">'
            "<ObjectTypes><Entry>TargetUnit</Entry></ObjectTypes>"
            "</Entry></ComponentTypes></EffectTypeClass>"
            "</ObjectTypeList>"
        )
        # 2. Unnamed root record (GameConstantsClass) is indexed for parity in both stock and project modes.
        (self.stock / "xml/GameConstants.xml").write_text(
            "<GameConstants><GameConstantsClass>"
            '<StrategicRegionEffectStatesToTextIDs network="client">'
            "<entry><state>Insignificant</state><text_id>TEXT_OK</text_id></entry>"
            "</StrategicRegionEffectStatesToTextIDs>"
            "</GameConstantsClass></GameConstants>"
        )
        # 3. Transitive Instance Variant chain propagates concrete map status.
        (self.stock / "xml/Instances.xml").write_text(
            "<Instances>"
            '<Instance Name="Base_SimpleRTS_Campaign_Region_Instance"/>'
            '<Instance Name="FAR_20x25_MAP_02_000_ALLIED_1916" Variant="Base_SimpleRTS_Campaign_Region_Instance">'
            "<MapFileName>FAR_20x25_MAP_02.ted</MapFileName></Instance>"
            '<Instance Name="FAR_ALIAS_MAP" Variant="FAR_20x25_MAP_02_000_ALLIED_1916"/>'
            "</Instances>"
        )
        (self.mod / "labels.tsv").write_bytes(b"TEXT_OK\tOk\n")

        # Missing network="server" on EffectTypeClass/ComponentTypes/Entry fails even though ObjectTypes/Entry has none.
        self.xml.write_text(
            "<ObjectTypeList>"
            '<EffectTypeClass Name="ModEffect"><Class>AlwaysEffectClass</Class>'
            "<ComponentTypes>"
            '<Entry Name="Comp" type="ModifyPlayerObjectPriceEffectComponentTypeClass">'
            "<ObjectTypes><Entry>TargetUnit</Entry></ObjectTypes>"
            "</Entry></ComponentTypes></EffectTypeClass></ObjectTypeList>"
        )
        with self.assertRaisesRegex(ValueError, "EffectTypeClass/ComponentTypes/Entry requires network='server'"):
            data.check_xml(self.mod, self.stock)

        # Unnamed GameConstantsClass enforces StrategicRegionEffectStatesToTextIDs network='client' in both modes.
        self.xml.write_text(
            "<GameConstants><GameConstantsClass>"
            '<StrategicRegionEffectStatesToTextIDs append="">'
            "<entry><state>Insignificant</state><text_id>TEXT_OK</text_id></entry>"
            "</StrategicRegionEffectStatesToTextIDs></GameConstantsClass></GameConstants>"
        )
        for stock in (None, self.stock):
            with (
                self.subTest(kind="game_constants", stock=stock is not None),
                self.assertRaisesRegex(ValueError, "StrategicRegionEffectStatesToTextIDs requires network='client'"),
            ):
                data.check_xml(self.mod, stock)

        # Transitive concrete Variant alias fails in stock mode; known stock concrete map fails in project mode.
        self.xml.write_text(
            '<Instances><Instance Name="V2_ALIAS_CHILD" Variant="FAR_ALIAS_MAP">'
            "<MapFileName>CUSTOM.ted</MapFileName></Instance></Instances>"
        )
        with self.assertRaisesRegex(ValueError, "cannot inherit concrete map Variant"):
            data.check_xml(self.mod, self.stock)
        self.xml.write_text(
            '<Instances><Instance Name="V2_PROJECT_CHILD" Variant="FAR_20x25_MAP_02_000_ALLIED_1916">'
            "<MapFileName>CUSTOM.ted</MapFileName></Instance></Instances>"
        )
        with self.assertRaisesRegex(ValueError, "cannot inherit concrete map Variant"):
            data.check_xml(self.mod, None)
