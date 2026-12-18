-- TEST only. Wait for the stock opening, including its own weather calculation.
if require('AI.TGWStrategicAI') ~= true or type(InitializeAI) ~= 'function' then
    return
end

function V2_EntryRead()
    local state = TGWStrategicAI
    -- 3: CAMPAIGN_STRATEGIC_ALLIES_01; 18: May 1916 opening round; 11: FACTION1_STRATEGIC.
    if
        state.CampaignNumber ~= 3
        or state.StartingTurn ~= 18
        or state.GameRound ~= 18
        or state.TutorialActive
    then
        return nil
    end
    if not (state.Precipitation > 0 and state.Precipitation < math.huge) then
        return nil
    end
    return state.AIPlayer, PGGame.Get_First_Player_Of_Faction(11), '_Strategic', 'M1-S'
end

require('AI.V2_TESTEntry')
