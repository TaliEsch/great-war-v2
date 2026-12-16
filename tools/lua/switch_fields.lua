-- Shared library/cache, fresh sandbox for each selection. Do not fire a timer
-- into the next environment: the engine's real teardown remains unverified.
local _, confirm = dofile('tools/lua/harness.lua')
return function(host, modules, provide, reads, signals, advance, probe)
    local order = probe.sequence
    local frame = 0
    modules['Libs.FrameUpdate'] = {
        Register_Function = function(fn)
            confirm(type(fn) == 'function')
            frame = frame + 1
        end,
    }
    local index = provide('Utils.SaveLoad.Functions')
    provide('Utils.Sandbox')
    local timers = modules['Libs.Timers']
    local base = { V2_BELLEAU = 'FAR_20X22_MAP_04_1917', V2_CAMBRAI = 'FAR_20X22_MAP_05_1918' }
    local envs = {}
    local function verify(old)
        local g, job = old.g, old.job
        local ordinary = job == FIELD_STEM
        confirm(g.MapData == old.data and g.Start == old.start and g.GamePhaseStarted_Handler == old.phase)
        confirm(g.InstanceInfo.GetTxtTagInstance() == 'TEXT_' .. job)
        confirm(g.MapData.ShowInstanceNameTimer == ordinary and g.MapData.InstanceName == 'Default')
        if ordinary then
            confirm(not g.InstanceInfo.GetBaseInstance)
        else
            confirm(g.InstanceInfo.GetBaseInstance() == base[job])
        end
        local orig = g.PG_Import('Design.Misc')
        confirm((g.Misc == orig) == ordinary and g.Misc == old.misc)
        for _, key in ipairs({ 'ListBoxText_Add_Text', 'ListBoxText_Set_Text' }) do
            confirm(orig[key] == modules['Design.Misc'][key] and (g.Misc[key] == orig[key]) == ordinary)
        end
        for _, fn in ipairs({
            g.Main,
            g.Start,
            g.GamePhaseStarted_Handler,
            g.SetObjectiveText,
            g.FillTrenchDataByInstance,
        }) do
            confirm(index.Get_Indexed_Function(assert(index.Get_Function_Index(fn))) == fn)
        end
    end
    local function check_start(i, g)
        confirm(advance(0) == 0 and not next(signals))
        host.PG_Run_Main()
        confirm(frame == i and signals.GamePhaseStarted == g.GamePhaseStarted_Handler)
        signals.GamePhaseStarted = nil
        confirm(not next(signals) and advance(0) == 1)
        local _, t = next(timers.Get_Registered_Timers())
        assert(t, 'missing frame timer')
        confirm(t.Timeout == 1 and not t.Recurring and t.Data.self.func == g.Start)
        timers.Stop_Timer(t.TimerRef)
        confirm(advance(0) == 0)
        for _, old in ipairs(envs) do
            verify(old)
        end
    end
    for i, job in ipairs(order) do
        probe.current = job
        host.PG_Initialize_Sandbox(V2_SCRIPTS .. job .. '.lua')
        local sandbox = host.PG.Sandbox
        local g = sandbox:get_sandbox_env()
        confirm(g.Get_Instance_Name() == job)
        confirm(not host.PG.IsLoad and not g.io and not g.os)
        local libs = sandbox:get_loaded_user_libs()
        confirm(libs[host.PG_User_String('MapScripts.FAR_20x22_MAP_03')] == true)
        local install = libs[host.PG_User_String('MapScripts.V2_Field')]
        confirm(type(install) == (job == FIELD_STEM and 'nil' or 'function'))
        for _, old in ipairs(envs) do
            confirm(g ~= old.g and old.data ~= g.MapData and old.phase ~= g.GamePhaseStarted_Handler)
            confirm(old.start ~= g.Start and old.misc ~= g.Misc and old.libs ~= libs)
        end
        envs[i] = {
            g = g,
            job = job,
            start = g.Start,
            phase = g.GamePhaseStarted_Handler,
            data = g.MapData,
            misc = g.Misc,
            libs = libs,
        }
        check_start(i, g)
    end
    confirm(#reads == 2 and reads[1] ~= reads[2])
    confirm(reads[1] == (order[1] == FIELD_STEM and 'FAR_20x22_MAP_03' or 'V2_Field'))
end
