-- Read-only view of one stock tactical commander. Its native handles never enter Store.
---@class V2PicketHost
---@field cfg table # same pilot data supplied to the core
---@field game table
---@field server table
---@field misc table
---@field manager table
---@field localPlayer fun(): any
---@field data fun(): table
---@field fresh fun(): boolean

local regular = 'COMPANY_INFANTRY_GERMAN'
local french = 'COMPANY_INFANTRY_FRENCH'
local firing = {}
for _, name in ipairs({ 'FIRING_TRENCH_BASIC', 'FIRING_TRENCH_ADVANCED', 'TRENCH_TRIANGLE_TEST' }) do
    firing[name] = true
    for i = 1, 5 do
        firing[name .. '_0' .. i] = true
    end
end

-- A battlefield disappearance is an ordinary refusal. Only malformed or
-- conflicting identities are fatal: signed native ID, 32767 reserved by SetupPGGlobals.
local function current(game, ref)
    if not ref or game.Is_Object_Valid(ref) ~= true then
        return nil
    end
    local n = game.Get_Object_ID(ref)
    assert(
        n > 0 and n ~= 32767 and n < 2147483648 and n == math.floor(n) and game.Get_Object_By_ID(n) == ref,
        'stale ID'
    )
    return n
end

local function id(game, ref)
    return (assert(current(game, ref), 'missing required identity'))
end

local function position(game, ref)
    -- Reject nonfinite values and sentinels well outside this 20x25 field.
    local x, y = game.Get_Object_X(ref), game.Get_Object_Y(ref)
    assert(math.abs(x) < 100000 and math.abs(y) < 100000, 'unknown position')
    return { x = x, y = y }
end

local function campaign(host)
    local game, server = host.game, host.server
    return host.fresh() == true
        and game.Get_Is_Campaign() == true
        and game.Get_Is_Human_Attacker() == true
        and string.upper(game.Get_Instance_Name()) == host.cfg.instance
        and server.Get_Current_Defender_Strategic_Region() == host.cfg.defender
        and server.Get_Current_Front_Age() == host.cfg.age
        and server.Get_Current_Front_Battle_Count() == host.cfg.battles
end

local function opponents(game, ai, human)
    local us, them = game.Get_Player_Team_ID(ai), game.Get_Player_Team_ID(human)
    return (us == 1 and them == 0) or (us == 0 and them == 1)
end

local function battle(host, data)
    return host.manager.GamePhaseStarted == true
        and data.GameplayStarted == true
        and data.GamePhase == 'GAME_PHASE_TACTICAL_BATTLE'
        and data.TutorialActive == false
        and data.IsNotHistorical == true
        and data.DefensiveStance == true
        and data.DefensiveStanceActive == true
        and data.AggressiveRallying == false
        and campaign(host)
end

local function assigned(host, data)
    local d = host.manager
    local managers = data.Managers
    return host.data() == data
        and d.GameplayData == data
        and managers.DefenseManager == d
        and managers.TrenchManager == d.TrenchManager
        and d.Assets == data.Assets
        and not managers.OffenseManager.FocusSpawnTarget
end

local function defending(host, data)
    local d, game, ai, human = host.manager, host.game, data.AIPlayer, data.HumanPlayer
    return battle(host, data)
        and assigned(host, data)
        and ai == host.localPlayer()
        and ai == d.Player
        and id(game, ai) ~= id(game, human)
        and opponents(game, ai, human)
        and game.Is_Player_Human(ai) == false
        and game.Is_Player_Human(human) == true
        and game.Get_Player_Faction(ai) == 'Faction2'
        and game.Get_Player_Faction(human) == 'Faction1'
        and data.MyHQTrench ~= nil
        and game.Get_Object_By_Name(host.cfg.headquarters) == data.MyHQTrench
end

-- A sighting is not a prediction. Only the same two regulars can establish a push.
-- Other visible infantry or armour can veto a diversion but never start one.
local ground = { INFANTRY = true, INFANTRY_STORMTROOPER = true, TANK = true, TANK_LIGHT = true }
local function sightings(host, data, earlier)
    local game, seen, refs = host.game, {}, {}
    for ref, spotted in pairs(data.SpottedEnemyCompanies) do
        if
            spotted == true
            and game.Is_Object_Valid(ref) == true
            and game.Get_Object_Owner_Player(ref) == data.HumanPlayer
            and game.Is_Object_In_State(ref, 'IsInBrush') == false
        then
            local kind = game.Get_Object_Type_Name(ref)
            if ground[data.ObjectsToTrack[kind]] and host.misc.IsViable(ref) == true then
                local pos = position(game, ref)
                if host.server.Can_See_Position(data.AIPlayer, pos.x, pos.y) == true then
                    local key = id(game, ref)
                    assert(not seen[key], 'duplicate sighting')
                    seen[key] = pos
                    if kind == french and host.misc.IsCompanyInTrench(ref) == false then
                        refs[key] = ref
                        if earlier and earlier.refs[key] == ref then
                            pos.prior = earlier.seen[key]
                        end
                    end
                end
            end
        end
    end
    return seen, refs
end

local function member(asset, ref)
    local found
    for _, v in pairs(asset.List) do
        if v.gameReference == ref then
            assert(not found, 'duplicate company')
            found = v
        end
    end
    return found
end

local function ready(host, ref)
    local game = host.game
    local health, morale = game.Get_Company_Max_Health(ref), game.Get_Company_Max_Morale(ref)
    return host.misc.IsViable(ref) == true
        and host.misc.IsCompanyInCombat(ref) == false
        and host.misc.IsCompanyInTrench(ref) == false
        and game.Is_Object_In_State(ref, 'UnderSuppression') == false
        and game.Is_Object_In_State(ref, 'InGasAttack') == false
        and health > 0
        and morale > 0
        and game.Get_Company_Health(ref) >= health * host.cfg.fit
        and game.Get_Company_Morale(ref) >= morale * host.cfg.fit
end

local function initialOrder(host, ticket, order)
    return order
        and order.GameplayData == ticket.data
        and order.TrenchManager == host.manager.TrenchManager
        and order.CompanyType == 'INFANTRY'
        and order.Company == ticket.ref
        and order.Player == ticket.data.AIPlayer
        and order.Trench == ticket.anchor
        and order.Target == ticket.anchor
        and current(host.game, ticket.anchor) == ticket.anchorId
end

local function initialState(host, ticket, b)
    local data, ref = ticket.data, ticket.ref
    local order, combat = b.Behaviors[1], b.Behaviors[2]
    return b.Stage == 1
        and #b.Behaviors == 2
        and b.Units == ref
        and b.State == 'STATE_SPAWN'
        and not b.inDangerState
        and initialOrder(host, ticket, order)
        and combat
        and combat.Company == ref
        and combat.GameplayData == data
        and combat.CompanyType == 'INFANTRY'
        and combat.OffenseManager == data.Managers.OffenseManager
        and combat.DefensiveMode == true
        and combat.TrenchManager == order.TrenchManager
end

local function attacking(data, ref)
    -- OffenseManager keys manual attacks by list entry, not native handle.
    for row in pairs(data.ManualAttackCompanies) do
        if row.gameReference == ref then
            return true
        end
    end
    return false
end

local function free(host, data, ref)
    local prior, assets = data.CompanyPreviousActions[ref], data.Assets
    return prior
        and not prior.isAttacking
        and not prior.isAfraid
        and not prior.approachTrench
        and not member(assets.AttackForce, ref)
        and not member(assets.RallyForce, ref)
        and not attacking(data, ref)
        and not host.manager.TrenchManager.Companies[ref]
end

local function sameDuty(data, ticket, row)
    local duty = member(data.Assets.DefensiveCompanies, ticket.ref)
    return duty
        and duty ~= row
        and duty.id == ticket.id
        and duty.GameplayData == data
        and row.behaviors ~= nil
        and duty.behaviors == row.behaviors
end

local function available(host, ticket, row)
    local data, ref, game = ticket.data, ticket.ref, host.game
    if
        row.gameReference ~= ref
        or row.id ~= ticket.id
        or row.GameplayData ~= data
        or not defending(host, data)
        or current(game, ref) ~= ticket.id
        or game.Get_Object_Owner_Player(ref) ~= data.AIPlayer
        or game.Get_Object_Type_Name(ref) ~= regular
        or not ready(host, ref)
    then
        return false
    end
    return sameDuty(data, ticket, row) and free(host, data, ref) and initialState(host, ticket, row.behaviors)
end

local function owned(game, data, ref)
    return game.Get_Object_Owner_Player(ref) == data.AIPlayer
        and game.Get_Capture_Point_Owning_Team(ref) == game.Get_Player_Team_ID(data.AIPlayer)
        and game.Is_Object_In_State(ref, 'EnemyCaptureInProgress') == false
end

local function guarded(game, data, hq)
    return owned(game, data, hq)
        and game.Get_Trench_Occupation(hq, data.AIPlayer) == 2
        and game.Get_Trench_Occupation(hq, data.HumanPlayer) == 0
end

local function vacancy(host, data, ref, entry)
    local game = host.game
    local slots = entry.TrenchInfo.MaxOccupation
    return firing[game.Get_Object_Type_Name(ref)]
        and game.Get_Object_Owner_Player(ref) == data.AIPlayer
        and host.misc.IsViable(ref, true) == true
        and game.Is_Object_In_State(ref, 'CanGarrison') == true
        and game.Is_Object_In_State(ref, 'DangerTrench') == false
        and entry.TrenchInfo.IsDangerous == 0
        and slots >= 1
        and slots == game.Get_Trench_Max_Occupation(ref)
        and data.TrenchMaximumGarrisonAmount >= 1
        and game.Get_Trench_Occupation(ref, data.AIPlayer) == 0
        and game.Get_Trench_Occupation(ref, data.HumanPlayer) == 0
        and not next(entry.Players[data.AIPlayer])
        and not next(entry.Players[data.HumanPlayer])
end

-- Check actual occupied posts and incoming defenders. Never call the stock
-- trench selector just to ask: it can evict an existing reservation.
local function posts(host, event, ticket)
    local game, data, manager = host.game, ticket.data, host.manager.TrenchManager
    local reserved = {}
    for _, target in pairs(manager.Companies) do
        reserved[target] = true
    end
    ticket.posts = {}
    for ref, entry in pairs(manager.Trenches) do
        if game.Is_Object_Valid(ref) == true and game.Get_Object_Owner_Player(ref) == data.AIPlayer then
            if not reserved[ref] and vacancy(host, data, ref, entry) then
                local key = id(game, ref)
                event.vacancies[key] = position(game, ref)
                ticket.posts[key] = ref
            elseif
                reserved[ref]
                or game.Get_Trench_Occupation(ref, data.AIPlayer) > 0
                or next(entry.Players[data.AIPlayer])
            then
                local post = position(game, ref)
                for key, point in pairs(event.lanes) do
                    local x, y = post.x - point.x, post.y - point.y
                    if x * x + y * y <= host.cfg.cover * host.cfg.cover then
                        event.covered[key] = true
                    end
                end
            end
        end
    end
end

local picket = {}
---@param host V2PicketHost
---@param report fun(stage:string,ticket?:table,decision?:V2BlockState,company?:table)
---@return V2ReserveProbe
function picket.reader(host, report)
    local game = host.game
    -- The order chosen by the manager can differ from both the recommendation
    -- and the eventual reservation. Report these separately, not as arrival.
    local function receipt(stage, ticket, decision, row)
        if row and decision then
            local b = row.behaviors
            local dest = b.Behaviors[1] and b.Behaviors[1].Target
            local booked = host.manager.TrenchManager.Companies[ticket.ref]
            ticket.actual = current(game, dest)
            ticket.reserved = current(game, booked)
        end
        report(stage, ticket, decision, row)
    end
    local function opening()
        local data = host.data()
        if not defending(host, data) then
            return nil
        end
        local count = data.AvailableReinforcements[regular]
        if not count or count < 1 then
            return nil
        end
        local seen, refs = sightings(host, data)
        local balance = game.Get_Player_Currency(data.AIPlayer)
        return { data = data, count = count, balance = balance, seen = seen, refs = refs }
    end
    local function paid(ticket, ref)
        local data = ticket.data
        if
            not defending(host, data)
            or game.Is_Object_Valid(ref) ~= true
            or game.Get_Object_Type_Name(ref) ~= regular
            or game.Get_Object_Owner_Player(ref) ~= data.AIPlayer
            or data.AvailableReinforcements[regular] ~= ticket.count - 1
        then
            return nil
        end
        local after = game.Get_Player_Currency(data.AIPlayer)
        if not (after >= 0 and after < ticket.balance and ticket.balance < math.huge) then
            return nil
        end
        ticket.debit = ticket.balance - after
        ticket.anchor = host.manager.SpawnTarget
        ticket.anchorId = current(game, ticket.anchor)
        if not ticket.anchorId then
            return nil
        end
        ticket.ref, ticket.id = ref, id(game, ref)
        return ticket
    end
    local function sample(ticket, row)
        if not available(host, ticket, row) then
            return nil
        end
        local data = ticket.data
        local hq = data.MyHQTrench
        id(game, hq)
        local event = {
            kind = 'block_allocate',
            round = 0,
            company = ticket.id,
            reserve = position(game, ticket.ref),
            hq = position(game, hq),
            guarded = guarded(game, data, hq),
            lanes = {},
            covered = {},
            contacts = sightings(host, data, ticket),
            vacancies = {},
        }
        for _, ref in pairs(data.MyControlPoints) do
            if ref ~= hq then
                local key = id(game, ref)
                event.lanes[key] = position(game, ref)
                event.covered[key] = false
                if not owned(game, data, ref) then
                    event.guarded = false
                end
            end
        end
        posts(host, event, ticket)
        ticket.event = event
        return event
    end
    local function target(ticket, row, result)
        local ref = ticket.posts[result.trench]
        if
            not ref
            or result.company ~= ticket.id
            or not available(host, ticket, row)
            or current(game, ref) ~= result.trench
        then
            return nil
        end
        local manager = host.manager.TrenchManager
        for _, dest in pairs(manager.Companies) do
            if dest == ref then
                return nil
            end
        end
        local post = manager.Trenches[ref]
        if post and vacancy(host, ticket.data, ref, post) then
            return ref
        end
        return nil
    end
    return { opening = opening, paid = paid, sample = sample, target = target, report = receipt }
end
return picket
