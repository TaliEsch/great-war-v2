-- Actual entry points with synthetic engine bindings, never a simulated selector verdict.
local dir,source = arg[1] or 'mod/Data/luaversions/current/lua/',arg[2]
local load,_,restricted = assert(loadfile('tools/lua/harness.lua'))()(source)
local stock='MapScripts.FAR_20x22_MAP_03'
local function trial(entry,raw,count,age,defender,fault)
    local env = restricted and restricted:new():get_sandbox_env() or setmetatable({}, {__index=_G})
    local called,imports,lines=0,{},{}
    local function emit(...) lines[#lines+1]=table.concat({...},' ') end
    env.Get_Instance_Name=function() return raw end
    env.PGServer={Get_Current_Defender_Strategic_Region=function() return defender end,
        Get_Current_Front_Battle_Count=function() return count end,
        Get_Current_Front_Age=function() if fault=='read' then error('offline') end; return age end}
    env.Misc={ListBoxText_Set_Text=function(group,row,text,use_id)
                if fault=='hud' then error('offline') end
                emit(group,row,text,tostring(use_id)) end,
        ListBoxText_Add_Text=function(group,text,use_id) emit(group,text,tostring(use_id)) end,
        ListBoxText_Set_Hidden=function(group,hidden) emit(group,tostring(hidden)) end}
    env.require=function(key)
        assert(not imports[key]); imports[key]=true
        if key==stock then
            env.SetObjectiveText=function(value)
                assert(value==17 and #lines==0)
                called=called+1
                env.MapData={CurrentModeStringCheck=fault=='skirmish' and 'SKIRMISH' or 'CAMPAIGN'}
                env.Phase01_ObjectiveObjects={Bonus_01={Obj=23}}
            end
            return true
        end
        assert(key=='MapScripts.V2_Front')
        return load(dir..'MapScripts/V2_Front.lua',env)
    end
    load(dir..'MapScripts/V2_Front'..entry..'.lua',env)
    raw='NORMALIZED_AFTER_LOAD'
    env.SetObjectiveText(17)
    assert(imports[stock] and called==1)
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
print('Deep Front: two entry tags, contradictory engine reports, unknowns and HUD fallback (offline)')
