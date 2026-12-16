-- Offline negative controls. The tactical VM must not fabricate strategic fields.
local load = assert(loadfile('tools/lua/harness.lua'))()()
local text, calls, added = nil, 0, 0
local env = setmetatable({}, { __index = _G })
env.MapData = {
    CurrentModeStringCheck = 'SKIRMISH',
    SideAInfo = { PlayerRef = 'left' },
    SideBInfo = {
        PlayerRef = 'right',
    },
}
env.SetObjectiveText = function(n)
    calls = calls + 1
    return n, nil, 4
end
env.Misc = {
    ListBoxText_Add_Text = function(_, line)
        added = added + 1
        text = line
        return 6
    end,
    ListBoxText_Set_Text = function(_, row, line)
        assert(row == 6)
        text = line
    end,
}
load('tools/lua/V2_TESTState.lua', env)
local function refresh()
    local n = calls + 1
    local x, y, z = env.SetObjectiveText(n)
    assert(calls == n and x == n and y == nil and z == 4)
end
refresh()
assert(not text)
env.MapData.CurrentModeStringCheck = 'CAMPAIGN'
refresh()
assert(text == 'V2_TEST T? Y? M? local A/B ?/?')
env.PGGame = {
    Get_Campaign_Game_Round = function()
        return 18
    end,
    Get_Campaign_Date_Year = function()
        return 1916
    end,
    Get_Campaign_Date_Month = function()
        return 0
    end,
    Get_Player_Supply = function(player)
        if player == 'left' then
            return 0
        end
        return 991
    end,
}
refresh()
assert(text == 'V2_TEST T18 Y1916 M0 local A/B 0/991')
env.PGGame.Get_Campaign_Game_Round = function()
    return -1
end
env.PGGame.Get_Campaign_Date_Year = function()
    return '1916'
end
env.PGGame.Get_Campaign_Date_Month = function()
    return 5.5
end
env.PGGame.Get_Player_Supply = function()
    error('not available')
end
refresh()
assert(text == 'V2_TEST T? Y? M? local A/B ?/?' and added == 1)
env.PGGame.Get_Campaign_Game_Round = function()
    return 10000
end
env.PGGame.Get_Campaign_Date_Year = function()
    return 1913
end
env.PGGame.Get_Campaign_Date_Month = function()
    return 13
end
env.PGGame.Get_Player_Supply = function()
    return 1000000
end
env.MapData.SideBInfo = nil
refresh()
assert(text == 'V2_TEST T? Y? M? local A/B ?/?', 'out-of-range snapshot')
env.PGGame.Get_Player_Supply = function()
    return 999999
end
refresh()
assert(text == 'V2_TEST T? Y? M? local A/B 999999/?', 'missing side was not unknown')
local wrapped = env.SetObjectiveText
for _, raises in ipairs({ false, true }) do
    local tries = 0
    env.SetObjectiveText = function(n)
        calls = calls + 1
        return n, nil, 4
    end
    env.Misc.ListBoxText_Add_Text = function()
        tries = tries + 1
        if raises then
            error('HUD unavailable')
        end
        return nil
    end
    load('tools/lua/V2_TESTState.lua', env)
    refresh()
    refresh()
    assert(tries == 1, 'failed first row must not retry')
end
env.SetObjectiveText = wrapped
env.Misc = nil
refresh()
print('TEST state: independent bounds, unknowns, single row, stock forwarding')
