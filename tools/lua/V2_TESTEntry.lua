-- Private AI VM only. These callbacks must not capture locals: the host indexes
-- named globals before dispatch. No saved-game observation and no policy hooks.
if V2_EntryStock or type(V2_EntryRead) ~= 'function' or type(InitializeAI) ~= 'function' then
    return
end
V2_EntryStock = InitializeAI

function V2_EntryCheck()
    if not PG or PG.IsLoad or V2_EntryFrames <= 0 then
        return false
    end
    V2_EntryFrames = V2_EntryFrames - 1
    local ai, human, suffix, token = V2_EntryRead()
    if not ai then
        return nil
    end
    if not human or ai == human or ai ~= PGAI.Get_Local_Player() then
        return false
    end
    if PGGame.Is_Object_Valid(ai) ~= true or PGGame.Is_Object_Valid(human) ~= true then
        return false
    end
    if PGGame.Is_Player_Human(ai) ~= false or PGGame.Is_Player_Human(human) ~= true then
        return false
    end
    if
        PGGame.Get_Player_Faction(ai) ~= 'Faction2' .. suffix
        or PGGame.Get_Player_Faction(human) ~= 'Faction1' .. suffix
    then
        return false
    end
    return true, human, token
end

function V2_EntryFrame()
    if V2_EntryFrames == nil then
        return
    end
    local ok, ready, human, token = pcall(V2_EntryCheck)
    if ok and ready == nil and V2_EntryFrames > 0 then
        return
    end
    V2_EntryFrames = nil
    local removed = pcall(V2_EntryStop)
    if removed and ok and ready then
        pcall(V2_EntryShow, human, token)
    end
end

function V2_EntryStop()
    PG_Import('Libs.FrameUpdate').Unregister_Function(V2_EntryFrame)
end

function V2_EntryShow(human, token)
    PG_Import('Libs.Client.ClientObjectivesDisplay').Add_Objective(human, 'V2_TEST_' .. token, token)
end

function V2_EntryArm()
    if V2_EntrySpent then
        return
    end
    V2_EntrySpent = true
    if PG and not PG.IsLoad then
        -- Never start the frame service. Setup.lua normally installs its own callback.
        local frames = PG_Import('Libs.FrameUpdate')
        if not next(frames.Get_Registered_Funcs()) then
            return
        end
        -- Frames, not seconds. Leave time for deployment.
        V2_EntryFrames = 120000
        frames.Register_Function(V2_EntryFrame)
    end
end

function V2_EntryAfter(...)
    pcall(V2_EntryArm)
    return ...
end

function InitializeAI(...)
    return V2_EntryAfter(V2_EntryStock(...))
end
