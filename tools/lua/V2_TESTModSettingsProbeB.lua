-- TEST-only skirmish server probe (never shipped in normal player builds).
require('MapScripts.FAR_20x22_MAP_03')

local Server = require('ModSettings.Server')

local probe_b_spec = {
    mod_id = 'probe_b',
    title = 'Probe B Server',
    version = '0.1',
    order = 200,
    settings = {
        {
            key = 'flag',
            label = 'Server Probe Flag',
            tooltip = 'Probe B boolean synced over server RPC',
            type = 'bool',
            default = false,
            scope = 'session',
        },
    },
}

V2_TESTProbeBStockCommon = Main_Common

function Main_Common()
    if type(V2_TESTProbeBStockCommon) == 'function' then
        V2_TESTProbeBStockCommon()
    end
    Server.rebind()
    Server.register(probe_b_spec)
end
