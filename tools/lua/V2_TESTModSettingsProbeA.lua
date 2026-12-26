-- TEST-only front-end probe (packaged as ModSettings/Specs/Index.lua in TEST kits only).
local spec = {
    mod_id = 'probe_a',
    title = 'Probe A Settings',
    version = '0.1',
    order = 100,
    settings = {
        {
            key = 'timer',
            label = 'Relief Timer (s)',
            tooltip = 'Probe A integer slider with range 30..300',
            type = 'int',
            default = 90,
            min = 30,
            max = 300,
            step = 15,
            scope = 'session',
        },
        {
            key = 'mode',
            label = 'Probe Mode',
            tooltip = 'Probe A enum selector',
            type = 'enum',
            default = 'normal',
            choices = {
                { id = 'quiet', label = 'Quiet' },
                { id = 'normal', label = 'Normal' },
                { id = 'strict', label = 'Strict' },
            },
            scope = 'session',
        },
    },
}

if type(ModSettings) == 'table' and type(ModSettings.Register) == 'function' then
    ModSettings.Register(spec)
    ModSettings.Set('probe_a', 'timer', 999)
    ModSettings.Set('probe_a', 'timer', 90)
else
    ModSettingsPending = ModSettingsPending or {}
    ModSettingsPending[#ModSettingsPending + 1] = spec
end

return spec
