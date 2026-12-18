-- TEST only. Neither InitializeAI's return nor a queued setup timer is Live.
if require('AI.TGWAI') ~= true or type(InitializeAI) ~= 'function' then
    return
end

function V2_EntryRead()
    local state = AIData
    if not state or state.GameplayStarted ~= true or state.GamePhase ~= 'GAME_PHASE_TACTICAL_BATTLE' then
        return nil
    end
    if state ~= EventManager.GameplayData or type(state.AllMyArtillery) ~= 'table' or state.TutorialActive then
        return nil
    end
    if PGGame.Get_Is_Campaign() ~= true or PGGame.Get_Is_Human_Attacker() ~= true then
        return nil
    end
    return state.AIPlayer, state.HumanPlayer, '', 'M1-T'
end

require('AI.V2_TESTEntry')
