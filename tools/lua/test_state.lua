-- Offline negative controls. The tactical VM must not fabricate strategic fields.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local load = host_fixture()
local text, calls, added = nil, 0, 0
local env = setmetatable({}, { __index = getfenv(0) })
env.MapData = {
    CurrentModeStringCheck = 'SKIRMISH',
    SideAInfo = { PlayerRef = 'left' },
    SideBInfo = {
        PlayerRef = 'right',
    },
}
local function stock(n)
    calls = calls + 1
    return n, nil, 4
end
env.SetObjectiveText = stock
env.Misc = {
    ListBoxText_Add_Text = function(_, line)
        added = added + 1
        text = line
        return 6
    end,
    ListBoxText_Set_Text = function(_, row, line)
        confirm(row == 6)
        text = line
    end,
}
load('tools/lua/V2_TESTState.lua', env)
local function refresh()
    local n = calls + 1
    local x, y, z = env.SetObjectiveText(n)
    confirm(calls == n and x == n and y == nil and z == 4)
end
refresh()
confirm(not text)
env.MapData.CurrentModeStringCheck = 'CAMPAIGN'
refresh()
confirm(text == 'V2_TEST T? Y? M? local A/B ?/?')
---@type integer, integer|string, number, integer?
local turn, year, month, supply = 18, 1916, 0, 0
env.PGGame = {
    Get_Campaign_Game_Round = function()
        return turn
    end,
    Get_Campaign_Date_Year = function()
        return year
    end,
    Get_Campaign_Date_Month = function()
        return month
    end,
    Get_Player_Supply = function(player)
        if supply == nil then
            error('not available')
        end
        if supply == 0 and player ~= 'left' then
            return 991
        end
        return supply
    end,
}
refresh()
confirm(text == 'V2_TEST T18 Y1916 M0 local A/B 0/991')
turn, year, month, supply = -1, '1916', 5.5, nil
refresh()
confirm(text == 'V2_TEST T? Y? M? local A/B ?/?' and added == 1)
turn, year, month, supply = 10000, 1913, 13, 1000000
env.MapData.SideBInfo = nil
refresh()
confirm(text == 'V2_TEST T? Y? M? local A/B ?/?', 'out-of-range snapshot')
supply = 999999
refresh()
confirm(text == 'V2_TEST T? Y? M? local A/B 999999/?', 'missing side was not unknown')
local wrapped = env.SetObjectiveText
for _, raises in ipairs({ false, true }) do
    local tries = 0
    env.SetObjectiveText = stock
    local function unavailable()
        tries = tries + 1
        if raises then
            error('HUD unavailable')
        end
        return nil
    end
    env.Misc.ListBoxText_Add_Text = unavailable
    load('tools/lua/V2_TESTState.lua', env)
    refresh()
    refresh()
    confirm(tries == 1, 'failed first row must not retry')
end
env.SetObjectiveText = wrapped
env.Misc = nil
refresh()
print('TEST state: independent bounds, unknowns, single row, stock forwarding')
