-- Private shadow only. Keep the tactical entry and its timers entirely stock.
local seen = {}
local function mark(stage)
    if not seen[stage] then
        seen[stage] = true
        require('AI.V2_TEST_' .. stage)
    end
end

if require('AI.TGWAI') ~= true or type(InitializeAI) ~= 'function' then
    mark('delegate_failed')
    return
end

local function count(items)
    local n = 0
    for _ in pairs(items) do
        n = n + 1
    end
    return n
end

local function text(stage, ticket, decision)
    if not ticket then
        return 'HQ ' .. stage, '-'
    end
    local first = 'HQ ' .. stage .. ' #' .. ticket.id .. ' -' .. ticket.debit
    if decision then
        first = first .. ' A' .. (ticket.actual or '?') .. ' R' .. (ticket.reserved or '?')
    end
    local second = 'S' .. count(ticket.refs)
    if decision then
        second = second .. '/' .. count(ticket.event.contacts)
        if decision.trench then
            second = second .. ' L' .. decision.point .. ' T' .. decision.trench .. ' +' .. decision.margin
        else
            second = second .. ' ' .. decision.reason
        end
    end
    return first, second
end

local function display(first, second)
    local group = 'designerTextListBox'
    for i, row in ipairs({ first, second }) do
        Misc.ListBoxText_Set_Text(group, group .. 'row' .. i, row, false)
    end
    Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
end

local function report(stage, ticket, decision)
    local label = stage == 'stock' and decision.reason or stage
    pcall(mark, (string.gsub(label, '-', '_')))
    local first, second = text(stage, ticket, decision)
    pcall(PGServer.Console_Log, first .. ' ' .. second)
    if ticket then
        pcall(display, first, second)
    end
end

local function fresh()
    return PG ~= nil and not PG.IsLoad
end

local function install()
    local cfg = require('V2.Mechanics.blockData')
    local util = require('V2.Util')
    ---@type V2Runtime
    local rt = {
        config = util.copy(require('V2.Config')),
        util = util,
        store = require('V2.Store'),
        core = require('V2.Core'),
        log = require('V2.Log'),
        hooks = require('V2.Hooks'),
        modules = { { rule = require('V2.Mechanics.block'), data = cfg } },
    }
    rt.config.enabled = true
    local reader = require('V2.Picket').reader({
        cfg = cfg,
        game = PGGame,
        server = PGServer,
        misc = Misc,
        manager = DefenseManager,
        data = function()
            return AIData
        end,
        localPlayer = PGAI.Get_Local_Player,
        fresh = fresh,
    }, report)
    local opening = reader.opening
    reader.opening = function()
        local before = opening()
        pcall(mark, before and 'eligible' or 'excluded')
        return before
    end
    require('V2.Reserve').install(rt, DefenseManager, reader, false)
end

if not fresh() then
    mark('load')
elseif pcall(install) then
    mark('ready')
else
    mark('install_failed')
end
