-- Native lobby settings are inputs, not claims that each combination is on the UI.
-- Keep faction/player unchanged; flip ownership and actual TeamRefs together.
local _, confirm = dofile('tools/lua/harness.lua')
local weather = {
    [0] = {
        'rain/summer',
        'StrategicWeatherSeasonSummer',
        'RegionEventRainySeason',
        'TacticalMovementSpeedDecrease',
        'TacticalArtilleryDamageReduced',
        'TacticalRainAircraftLockout',
    },
    [1] = { 'standard/summer', 'StrategicWeatherSeasonSummer' },
    [2] = { 'standard/fall', 'StrategicWeatherSeasonFall' },
    [3] = { false, 'StrategicWeatherSeasonWinter', 'RegionEventBlizzard', 'BlizzardFOWRevealRangeDecrease' },
}
local function options(t, season, minutes, swapped)
    local rule = confirm(weather[season])
    t.settings = { map_weather_index = season, match_time_minutes = minutes }
    t.seconds = minutes > 0 and minutes * 60 or 1200
    if swapped then
        t.team = { 1, 0, 2 }
    end
    local credit = t.credit
    local calls, states = {}, { {}, {} }
    function t.credit(api, seat)
        credit(api, seat)
        function api.Set_Map_Environment(kind, trees)
            calls[#calls + 1] = kind .. '/' .. trees
        end
        function api.Add_Object_State(id, key)
            local seen = confirm(states[id])
            seen[#seen + 1] = key
        end
    end
    function t.result()
        confirm(#calls == (rule[1] and 1 or 0) and (calls[1] or false) == rule[1])
        for _, player in ipairs(states) do
            confirm(table.concat(player, ':') == table.concat(rule, ':', 2))
        end
    end
end
return function(make, run)
    for seat = 1, 2 do
        for season = 0, 3 do
            for _, minutes in ipairs({ -1, 0, 10, 30 }) do
                for _, swap in ipairs({ false, true }) do
                    -- Both players win across these controls; positive timers reach expiry.
                    local reply = minutes == -1 and 'accept' or minutes == 0 and 'decline' or 'refuse'
                    local t = make(reply)
                    options(t, season, minutes, swap)
                    run(t, seat, reply)
                end
            end
        end
    end
end
