-- Actual entry points with synthetic engine bindings, never a simulated selector verdict.
local dir,source = arg[1] or 'mod/Data/luaversions/current/lua/',arg[2]
local load,sandbox,restricted = assert(loadfile('tools/lua/harness.lua'))()(source)
local stock='MapScripts.FAR_20x22_MAP_03'
local function trial(entry,raw,count,age,defender,fault)
    local env = restricted and restricted:new():get_sandbox_env() or setmetatable({}, {__index=_G})
    local called,imports,lines=0,{},{}
    local function emit(...) lines[#lines+1]=table.concat({...},' ') end
    env.Get_Instance_Name=function() return raw end
    env.PGServer={Get_Current_Defender_Strategic_Region=function() return defender end,
        Get_Current_Front_Battle_Count=function() return count end,
        Get_Current_Front_Age=function() if fault=='read' then error('offline') end; return age end}
    if fault=='server' then env.PGServer=nil end
    env.Misc={ListBoxText_Set_Text=function(group,row,text,use_id)
                if fault=='hud' then error('offline') end
                emit(group,row,text,tostring(use_id)) end,
        ListBoxText_Add_Text=function(group,text,use_id) emit(group,text,tostring(use_id)); return 24 end,
        ListBoxText_Set_Hidden=function(group,hidden) emit(group,tostring(hidden)) end}
    env.require=function(key)
        assert(not imports[key]); imports[key]=true
        if key==stock then
            env.SetObjectiveText=function(value)
                assert(value==17 and (#lines==0 or called==1))
                called=called+1
                env.MapData={CurrentModeStringCheck=fault=='skirmish' and 'SKIRMISH' or 'CAMPAIGN'}
                env.Phase01_ObjectiveObjects={Bonus_01={Obj=23}}
                return 42,nil,17
            end
            return true
        end
        assert(key=='MapScripts.V2_Front')
        return load(dir..'MapScripts/V2_Front.lua',env)
    end
    load(dir..'MapScripts/V2_Front'..entry..'.lua',env)
    raw='NORMALIZED_AFTER_LOAD'
    local a,b,c=env.SetObjectiveText(17)
    assert(imports[stock] and called==1 and a==42 and b==nil and c==17)
    if fault=='repeat' then
        env.SetObjectiveText(17)
        assert(called==2 and #lines==6 and lines[1]==lines[4] and lines[3]==lines[6])
    end
    return lines
end
for _,entry in ipairs({'A','B'}) do
    -- Deliberate contradictions: a witness is not allowed to manufacture a match.
    for _,n in ipairs({0,1}) do
        for _,year in ipairs({'1916','1918'}) do
            local id='FAR_20x25_MAP_02_000_ALLIED_'..year
            local lines=trial(entry,id,n,17,32)
            assert(lines[1]=='designerTextListBox 23 DF '..entry..'  R32  N'..n..'  Age17 false')
            assert(lines[2]=='designerTextListBox '..id..' false' and lines[3]=='designerTextGroup false')
            assert(#lines==3)
        end
    end
end
local bad=trial('B',nil,-1,17,-1,'read')
assert(bad[1]=='designerTextListBox 23 DF B  R?  N?  Age? false' and bad[2]=='designerTextListBox ? false')
assert(#trial('A','FAR_MAP_I_NORMAL_SIDE_A',0,17,32,'skirmish')==0)
assert(#trial('A','FAR_MAP_I_NORMAL_SIDE_A',0,17,32,'hud')==0)
local absent=trial('A','RAW',0,17,32,'server')
assert(absent[1]=='designerTextListBox 23 DF A  R?  N?  Age? false' and absent[2]=='designerTextListBox RAW false')
assert(trial('B','RAW',1,18,32,'repeat')[5]=='designerTextListBox 24 RAW false')

-- Private packaging: let the shipped field itself import the bindings, create
-- MapData and allocate the objective rows. Only the native calls are doubles.
if source then
    local host=sandbox()
    local env=restricted:new():get_sandbox_env()
    local function noop() end
    local id='FAR_20x25_MAP_02_000_ALLIED_1916'
    local rows,hidden={},nil
    local misc=host.PG_Import('Design.Misc')
    misc.ListBoxText_Add_Text=function(_,text) rows[#rows+1]=text; return #rows end
    misc.ListBoxText_Set_Text=function(_,row,text) assert(rows[row]); rows[row]=text end
    misc.ListBoxText_Set_Hidden=function(_,flag) hidden=flag end
    misc.ConvertSectoTimeFormatString=function() return 'timer' end
    misc.TextControl_Set_Hidden,misc.Control_Begin_Flash=noop,noop
    host.PG_Import('Design.InstanceInfo').GetTxtTagInstance=function() return 'name' end
    local server=host.PG_Import('Libs.PGServer')
    server.Get_Current_Defender_Strategic_Region=function() return 32 end
    server.Get_Current_Front_Battle_Count=function() return 0 end
    server.Get_Current_Front_Age=function() return 17 end
    env.PG_Import,env.print=host.PG_Import,noop
    env.Get_Object_By_Name=noop
    env.Get_Instance_Name=function() return id end
    env.Get_Is_Human_Attacker=function() return true end
    env.Localize,env.Replace_Tokens=tostring,tostring
    env.require=function(key)
        if key==stock then return load(source..'lua/MapScripts/FAR_20x22_MAP_03.lua',env) end
        assert(key=='MapScripts.V2_Front')
        return load(dir..'MapScripts/V2_Front.lua',env)
    end
    load(dir..'MapScripts/V2_FrontA.lua',env)
    assert(env.Misc==misc and env.PGServer==server)
    env.MapData.CurrentModeStringCheck='CAMPAIGN'
    env.MapData.SideAInfo.CPoints={CPointsMax=3,CPointsOwned=1}
    env.SetObjectiveText()
    assert(rows[env.Phase01_ObjectiveObjects.Bonus_01.Obj]=='DF A  R32  N0  Age17')
    assert(hidden==false and #rows==4 and rows[4]==id)
end
print('Deep Front: two entry tags, contradictory engine reports, unknowns and HUD fallback (offline)')
