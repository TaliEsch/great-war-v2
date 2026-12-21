-- No prices or native UI in these doubles. Pin exactly one lock on the buying town.
return function(trial, confirm)
    local town, control = 'STRATEGIC_REGION_34', 'STRATEGIC_REGION_8'
    local function site(a, b)
        return { ObjectType = 'STRATEGIC_STRUCTURE_Supply_Depot_01', Source = a, Dest = b, Count = 1 }
    end
    local function build(send, data)
        send('strategic_built', data or site(town, town))
    end
    local function run()
        local e, send, tick, reload, calls, markers, snapshot = trial({ commission = true })
        build(send, site(town, control))
        confirm(
            markers[#markers - 1]
                == 'V2 depot address ' .. town .. ' ' .. control .. ' STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01'
        )
        build(send, site('', ''))
        build(send, site(nil, control))
        build(send, site(town, '?'))
        build(send, site('', 'STRATEGIC_REGION_999'))
        local other = site(town, town)
        other.Count = 2
        build(send, other)
        other.Count, other.ObjectType = 1, 'STRATEGIC_STRUCTURE_V2_Supply_Depot_01_Ready'
        build(send, other)
        confirm(#calls == 0 and not next(e.V2_State.active))
        build(send)
        confirm(calls[1] == 'add:' .. town and e.V2_State.active[town].confirmed)
        confirm(markers[#markers] == 'V2 depot add ' .. town .. ' confirmed=true')
        local saved = snapshot()
        reload()
        tick()
        build(send, site('', town))
        confirm(#calls == 1 and e.V2_State.active[town].expires == 6)
        send('ownership', { RegionID = 8 })
        confirm(#calls == 1)
        tick()
        confirm(#calls == 2 and calls[2] == 'remove:' .. town and not next(e.V2_State.active))
        tick()
        confirm(#calls == 2)
        return saved
    end
    local function restored(saved)
        local e, send, tick, _, calls = trial({ commission = true, restore = saved })
        confirm(#calls == 0 and e.V2_State.active[town].expires == 6)
        tick()
        build(send, site(control, ''))
        confirm(calls[1] == 'add:' .. control)
        send('ownership', { RegionID = 34 })
        confirm(calls[2] == 'remove:' .. town and not e.V2_State.active[town])
        tick()
        confirm(#calls == 2 and e.V2_State.active[control].expires == 7)
        tick()
        confirm(calls[3] == 'remove:' .. control and not next(e.V2_State.active))
        saved.state.active[town].expires = 7
        local rt = e.V2_LoadRuntime()
        confirm(not pcall(rt.store.start, rt, 4, saved.state, true))
    end
    local function lost_owner()
        local e, send, tick, _, calls = trial({ commission = true })
        build(send)
        send('ownership', {})
        confirm(e.V2_State.slots.commission.disabled)
        build(send, site(control, ''))
        tick(6)
        confirm(#calls == 2 and calls[2] == 'remove:' .. town)
    end
    lost_owner()
    restored(run())
    trial({ commission = true, fail = 'strategic_built' })
    local e, send, tick, _, calls = trial({
        commission = true,
        reply = function()
            return false
        end,
    })
    build(send)
    tick(7)
    confirm(not next(e.V2_State.active) and #calls == 1)
end
