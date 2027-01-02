-- One decision per confirmed request. No callback, transition or terrain write.
---@class V2DepthRule: V2Rule
local rule = { id = 'depth', version = 1, events = { depth_order = true, depth_progress = true } }

---@class V2DepthState: V2RuleState
---@field ground? string|false
---@field progress? V2DepthProgress

---@class V2DepthReading
---@field source string
---@field dest string
---@field attacker string
---@field defender string
---@field origin integer
---@field originMaximum integer
---@field stars integer
---@field maximum integer

---@class V2DepthFacts
---@field order V2DepthReading
---@field before? V2DepthReading
---@field settled? V2DepthReading
---@field continuous boolean
---@field grade? string

---@class V2DepthEvent: V2Event
---@field kind 'depth_order'
---@field result string
---@field payload V2DepthFacts

---@class V2DepthField: V2DepthSite
---@field newBorders? boolean
---@field frame? string
---@field defender string
---@field region integer
---@field depth integer
---@field maximum integer

---@class V2DepthProgress
---@field region? integer
---@field depth? integer
---@field holder? string
---@field reason? string

---@class V2DepthSnapshot
---@field instance? string
---@field previous? integer
---@field age? integer
---@field source? integer
---@field dest integer
---@field attacker string
---@field defender string
---@field origin? integer
---@field originMaximum? integer
---@field stars integer
---@field maximum integer

---@class V2DepthHistory
---@field confirmed boolean
---@field continuous boolean
---@field year integer
---@field before V2DepthSnapshot
---@field settled? V2DepthSnapshot

---@class V2DepthRequest: V2Event
---@field kind 'depth_progress'
---@field result string
---@field payload V2DepthHistory

---@param value integer
---@param maximum integer
---@return boolean
local function level(value, maximum)
    return type(value) == 'number' and value >= 1 and value <= maximum and value == math.floor(value)
end

---@param a string
---@param b string
---@return boolean
local function distinct(a, b)
    return type(a) == 'string' and a ~= '' and type(b) == 'string' and b ~= '' and a ~= b
end

---@param n number
---@return boolean
local function finite(n)
    return type(n) == 'number' and math.abs(n) < math.huge
end

-- The deployment heading shares the 38-character notice width. Leave room for “Defending ”.
---@param site V2DepthSite
---@return boolean
local function labelled(site)
    if site.stock then
        return site.title == nil
    end
    return type(site.title) == 'string' and site.title:match('%S') ~= nil and #site.title <= 28
end

-- Only original terrain and its regional aliases change with the front's age.
local function datedSurface(site)
    if site.stock or site.parent then
        return distinct(site.instance, site.late)
    end
    return site.late == nil
end

---@param site V2DepthSite
---@return boolean
local function anchored(site)
    return type(site) == 'table'
        and type(site.instance) == 'string'
        and site.instance ~= ''
        and labelled(site)
        and (site.stock == nil or type(site.stock) == 'boolean')
        and datedSurface(site)
        and finite(site.homeX)
        and finite(site.homeY)
        and finite(site.awayX)
        and finite(site.awayY)
end

local frames = {
    wide = true,
    standard = true,
    compact = true,
    panoramic = true,
    broad = true,
    inset = true,
    narrow = true,
}

---@param route V2DepthRoute
---@param region integer
---@return boolean
local function approach(route, region)
    -- Carry's numeric region IDs and the game's 1–5 star levels. Sparse deployments are valid.
    return type(route) == 'table'
        and level(region, 999)
        and level(route.source, 999)
        and route.source ~= region
        and level(route.originMaximum, 5)
        and level(route.maximum, 5)
        and level(route.year, 9999)
        and (route.frame == nil or frames[route.frame] == true)
        and distinct(route.attacker, route.defender)
        and type(route.sites) == 'table'
        and next(route.sites) ~= nil
end

local armies = { Faction1_Strategic = 'ALLIED', Faction2_Strategic = 'GERMAN' }

-- The engine names the army, not the human seat or the original map owner.
---@param faction string
---@return string?
function rule.army(faction)
    return armies[faction]
end

local function stockOpening(site, route, depth)
    local side = rule.army(route.attacker)
    return site.stock == true
        and site.parent == nil
        and depth == 1
        and side ~= nil
        and type(site.early) == 'string'
        and site.early:match('^FAR_%d+X%d+_MAP_%d%d_000_' .. side .. '$') ~= nil
        and site.instance == site.early .. '_1916'
        and site.late == site.early .. '_1918'
end

local function approachAlias(site, route, depth)
    -- The parent names the south bank, not the army crossing into the region.
    if not rule.army(route.attacker) or depth ~= 1 or route.maximum < 4 or site.stock then
        return false
    end
    if type(site.parent) ~= 'string' or site.homeY * site.awayY >= 0 then
        return false
    end
    local side = site.homeY < 0 and 'ALLIED' or 'GERMAN'
    local family = site.parent:match('^(.-)_000_' .. side .. '_191[56]$')
    local alias = site.instance:match('^(V2_[A-Z_]+_D0_APPROACH)_1916$')
    return alias ~= nil
        and site.early == alias .. '_1914'
        and site.late == alias .. '_1918'
        and family ~= nil
        and (family:match('^FAR_%d+X%d+_MAP_%d%d$') ~= nil or family:match('^FAR_%d+X%d+_MAP_%d%d_V1$') ~= nil)
end

-- A native parent supplies the original templates, never a second route.
---@param site V2DepthSite
---@param route V2DepthRoute
---@param depth integer
---@return boolean
local function fits(site, route, depth)
    if not anchored(site) then
        return false
    end
    if site.early ~= nil and site.parent == nil then
        return stockOpening(site, route, depth)
    end
    if site.parent == nil then
        return true
    end
    return approachAlias(site, route, depth)
end

-- GameConstants.xml:2863–2902, Instances.xml:13148–13226. The stock
-- surface changes with battle age, never the campaign or the saved key.
rule.dates = { weight = 11, early = 11, middle = 36 }
local function surface(site, age, previous)
    if not (site.stock or site.parent) or age == nil and previous == nil then
        return site.instance
    end
    local knownAge = level(age, 999) or site.early and age == 0
    if not (knownAge and finite(previous) and level(previous + 1, 10000)) then
        return nil
    end
    local effective = age + rule.dates.weight * previous
    if effective > rule.dates.middle then
        return site.late
    elseif effective > rule.dates.early then
        return site.instance
    end
    return site.early -- The original two-date pilot still declines the undated surface.
end

-- Identity, not permission to select a replacement. Includes the opening stock field.
---@param cfg V2DepthData
---@param region integer
---@param depth integer
---@param age? integer # Omit both numbers for a geographic lookup only.
---@param previous? integer
---@return V2DepthField?
---@return string?
function rule.field(cfg, region, depth, age, previous)
    if type(cfg.routes) ~= 'table' or type(cfg.sites) ~= 'table' then
        return nil, 'missing routes'
    end
    local route = cfg.routes[region]
    if not approach(route, region) or not level(depth, route.maximum) then
        return nil, 'unsupported approach'
    end
    local name = route.sites[depth]
    local site = cfg.sites[name]
    if type(name) ~= 'string' or not fits(site, route, depth) then
        return nil, 'unmapped depth'
    end
    local leaf = surface(site, age, previous)
    if not leaf then
        return nil, 'unsupported battle age'
    end
    return {
        instance = leaf,
        early = site.early,
        newBorders = cfg.newBorders,
        frame = route.frame,
        defender = route.defender,
        region = region,
        depth = depth,
        maximum = route.maximum,
        homeX = site.homeX,
        homeY = site.homeY,
        awayX = site.awayX,
        awayY = site.awayY,
    }
end

-- A campaign panel already names the region. Only offer the distinct place
-- beneath it, never the stock opening, a depth code or an assumed first field.
---@param cfg V2DepthData
---@param region integer
---@param depth integer
---@param maximum integer
---@return string?
function rule.preview(cfg, region, depth, maximum)
    if not (cfg.fixedBanks and cfg.newBorders) then
        return nil
    end
    local field = rule.field(cfg, region, depth)
    if not field or field.maximum ~= maximum then
        return nil
    end
    local site = cfg.sites[cfg.routes[region].sites[depth]]
    local name = site.title and site.title:match('^[^:]+: ([^:]+)$')
    return name
end

-- Only a surveyed fixed opening can identify a previous appearance. Never
-- use this to accept an unexpected name on the current battle or settlement.
---@param cfg V2DepthData
---@param field V2CarryData
---@param previous string
---@return boolean
function rule.same_opening(cfg, field, previous)
    if not field.early or field.age == nil or field.previous == nil then
        return false
    end
    local map = rule.field(cfg, field.region, field.depth, field.age, field.previous)
    if
        not map
        or map.early ~= field.early
        or map.instance ~= field.instance
        or map.defender ~= field.defender
    then
        return false
    end
    local site = cfg.sites[cfg.routes[field.region].sites[field.depth]]
    return previous == site.early or previous == site.instance or previous == site.late
end

---@param snapshot V2DepthSnapshot
---@param route V2DepthRoute
---@return boolean
local function known(snapshot, route)
    return snapshot.source == route.source
        and snapshot.attacker == route.attacker
        and snapshot.originMaximum == route.originMaximum
        and snapshot.maximum == route.maximum
        and level(snapshot.origin, route.originMaximum)
        and level(snapshot.stars, route.maximum)
end

-- One lost star cedes the disputed layer, one recovered star takes that same layer back.
-- No reading here asks for damage, new works or an archive, including auto-resolve.
---@param mode string
---@param before V2DepthSnapshot
---@param after V2DepthSnapshot
---@return integer?
---@return string?
local function layer(mode, before, after)
    local depth = before.maximum - before.stars + 1
    if after.defender ~= before.defender then
        return nil
    elseif mode == 'quiet' and after.stars == before.stars + 1 then
        return depth - 1, before.defender
    elseif mode == 'battle' or mode == 'auto' then
        if after.stars == before.stars then
            return depth, before.defender
        elseif after.stars == before.stars - 1 then
            return depth, before.attacker
        end
    end
    return nil
end

---@param mode string
---@param before V2DepthSnapshot
---@param after V2DepthSnapshot?
---@param cfg V2DepthData
---@return V2DepthProgress
local function settled(mode, before, after, cfg)
    local route = cfg.routes[before.dest]
    if type(after) ~= 'table' or after.dest ~= before.dest or not known(after, route) then
        return { reason = 'unconfirmed settlement' }
    end
    if mode ~= 'quiet' and after.origin ~= before.origin then
        return { reason = 'source changed during battle' }
    end
    -- Only a confirmed holder change on the last star ends the approach. Never ask for another map.
    if (mode == 'battle' or mode == 'auto') and after.defender == before.attacker and before.stars == 1 then
        return { region = before.dest, holder = before.attacker }
    end
    local depth, holder = layer(mode, before, after)
    if not depth or not rule.field(cfg, before.dest, depth) then
        return { reason = 'unsupported transition' }
    end
    return { region = before.dest, depth = depth, holder = holder }
end

---@param value table
---@return integer
local function size(value)
    local count = 0
    for _ in pairs(value) do
        count = count + 1
    end
    return count
end

-- Two visited leaves, not strategic source readings. Bind the later
-- counter and both region-specific map names. Never turn this weaker
-- evidence into an order, a quiet month, a hold or an ownership flip.
local function observed(snapshot, route, cfg)
    if not (type(snapshot) == 'table' and size(snapshot) == 8 and level(snapshot.stars, route.maximum)) then
        return false
    end
    local depth = route.maximum - snapshot.stars + 1
    local field = rule.field(cfg, snapshot.dest, depth, snapshot.age, snapshot.previous)
    return field
        and field.instance == snapshot.instance
        and snapshot.maximum == route.maximum
        and snapshot.defender == route.defender
        and snapshot.attacker == route.attacker
        and level(snapshot.age, 999)
        and finite(snapshot.previous)
        and snapshot.previous == math.floor(snapshot.previous)
        and level(snapshot.previous + 1, 10000)
end

local function leaves(before, after)
    return before.instance ~= nil or type(after) == 'table' and after.instance ~= nil
end

local function movement(facts, route, cfg, result)
    if result ~= 'battle' or facts.year ~= route.year then
        return { reason = 'not a tactical pair' }
    end
    local a, b = facts.before, facts.settled
    if
        observed(a, route, cfg)
        and observed(b, route, cfg)
        and a.dest == b.dest
        and b.previous == a.previous + 1
        and b.age >= a.age
        and a.stars == b.stars + 1
        and a.instance ~= b.instance
    then
        return { region = a.dest, depth = route.maximum - a.stars + 1, holder = route.attacker }
    end
    return { reason = 'unconfirmed next leaf' }
end

-- The caller binds one confirmed native reading (or pair) to this exact order, including
-- after reload. Neither a score nor a previous lookup supplies missing progress.
---@param event V2DepthRequest
---@param cfg V2DepthData
---@return V2DepthProgress
local function progress(event, cfg)
    local facts = event.payload
    if type(facts) ~= 'table' or facts.confirmed ~= true or facts.continuous ~= true then
        return { reason = 'history gap' }
    end
    local before = facts.before
    local route = type(before) == 'table' and cfg.routes[before.dest]
    if route and leaves(before, facts.settled) then
        return movement(facts, route, cfg, event.result)
    end
    if
        not route
        or facts.year ~= route.year
        or before.defender ~= route.defender
        or not known(before, route)
    then
        return { reason = 'unconfirmed approach' }
    end
    if event.result ~= 'order' then
        return settled(event.result, before, facts.settled, cfg)
    end
    if facts.settled ~= nil then
        return { reason = 'already settled' }
    end
    local depth = before.maximum - before.stars + 1
    local field, reason = rule.field(cfg, before.dest, depth)
    if not field then
        return { reason = reason }
    end
    if cfg.sites[route.sites[depth]].stock then
        return { reason = 'stock opening' }
    end
    return { region = before.dest, depth = depth }
end

---@param value V2DepthProgress
---@param cfg V2DepthData
---@return boolean
local function valid_progress(value, cfg)
    if type(value) ~= 'table' then
        return false
    end
    local count = size(value)
    if value.reason ~= nil then
        return count == 1 and type(value.reason) == 'string' and value.reason ~= ''
    end
    local route = cfg.routes[value.region]
    if not route then
        return false
    elseif value.depth == nil then
        return count == 2 and value.holder == route.attacker
    elseif not rule.field(cfg, value.region, value.depth) then
        return false
    elseif value.holder == nil then
        return count == 2 and not cfg.sites[route.sites[value.depth]].stock
    end
    return count == 3 and (value.holder == route.attacker or value.holder == route.defender)
end

---@param cfg V2DepthData
---@return boolean
local function mapped(cfg)
    if type(cfg.routes) ~= 'table' or not next(cfg.routes) or type(cfg.sites) ~= 'table' then
        return false
    end
    for name, site in pairs(cfg.sites) do
        if type(name) ~= 'string' or name == '' or not anchored(site) then
            return false
        end
    end
    for region, route in pairs(cfg.routes) do
        if not approach(route, region) then
            return false
        end
        for depth, name in pairs(route.sites) do
            if not level(depth, route.maximum) or not fits(cfg.sites[name], route, depth) then
                return false
            end
        end
    end
    return true
end

-- Missing configuration and missing readings must never compare equal.
---@param cfg V2DepthData
---@param util V2Util
---@return boolean
local function configured(cfg, util)
    -- Build 17044257: 1–5 levels on owned regions. A target needs at least two for a return.
    return mapped(cfg)
        and type(cfg.ground) == 'table'
        and distinct(cfg.ground[1], cfg.ground[2])
        and distinct(cfg.source, cfg.dest)
        and distinct(cfg.attacker, cfg.defender)
        and distinct(cfg.loss, cfg.victory)
        and util.integer(cfg.originMaximum, 1, 5)
        and util.integer(cfg.origin, 1, cfg.originMaximum)
        and util.integer(cfg.levels, 2, 5)
end

-- A depth decision concerns one destination, even when the source is also
-- mapped. Never pass the whole static atlas through Store or Core as state.
---@param cfg V2DepthData
---@param region integer
---@param util V2Util
---@return V2DepthData
function rule.for_region(cfg, region, util)
    local route = assert(cfg.routes[region], 'unknown destination')
    local scope = {
        source = cfg.source,
        dest = cfg.dest,
        attacker = cfg.attacker,
        defender = cfg.defender,
        origin = cfg.origin,
        originMaximum = cfg.originMaximum,
        levels = cfg.levels,
        loss = cfg.loss,
        victory = cfg.victory,
        ground = cfg.ground,
        newBorders = cfg.newBorders,
        fixedBanks = cfg.fixedBanks,
        routes = { [region] = route },
        sites = {},
    }
    for _, name in pairs(route.sites) do
        scope.sites[name] = assert(cfg.sites[name], 'missing destination site')
    end
    return util.copy(scope)
end

---@param state V2DepthState
---@param cfg V2DepthData
---@param round integer
---@param util V2Util
---@return boolean
function rule.valid(state, cfg, round, util)
    if round ~= 0 or type(state) ~= 'table' or not configured(cfg, util) then
        return false
    end
    local key = next(state)
    if key == 'progress' then
        return next(state, key) == nil and valid_progress(state.progress, cfg)
    end
    return key == nil
        or key == 'ground'
            and next(state, key) == nil
            and (state.ground == false or state.ground == cfg.ground[1] or state.ground == cfg.ground[2])
end

---@param reading V2DepthReading?
---@param cfg V2DepthData
---@return boolean
local function matched(reading, cfg)
    return type(reading) == 'table'
        and reading.source == cfg.source
        and reading.dest == cfg.dest
        and reading.attacker == cfg.attacker
        and reading.defender == cfg.defender
        and reading.origin == cfg.origin
        and reading.originMaximum == cfg.originMaximum
        and reading.maximum == cfg.levels
end

-- Start at full strength. The first return needs the same uninterrupted order history
-- as E11/E27. A quiet recovery, isolated star reading or another approach cannot supply it.
---@param facts V2DepthFacts
---@param cfg V2DepthData
---@return string?
local function returning(facts, cfg)
    if not matched(facts.before, cfg) or not matched(facts.settled, cfg) then
        return nil
    end
    local stars = facts.order.stars
    if facts.before.stars ~= cfg.levels or facts.settled.stars ~= stars then
        return nil
    end
    if stars == cfg.levels and (facts.grade == cfg.loss or facts.grade == cfg.victory) then
        return cfg.ground[1]
    elseif stars == cfg.levels - 1 and facts.grade == cfg.victory then
        return cfg.ground[2]
    end
    return nil
end

---@param event V2DepthEvent
---@param cfg V2DepthData
---@return string?
local function decide(event, cfg)
    local facts = event.payload
    if type(facts) ~= 'table' or facts.continuous ~= true or not matched(facts.order, cfg) then
        return nil
    end
    if event.result == 'opening' then
        if
            facts.before == nil
            and facts.settled == nil
            and facts.grade == nil
            and facts.order.stars == cfg.levels
        then
            return cfg.ground[1]
        end
    elseif event.result == 'return' then
        return returning(facts, cfg)
    end
    return nil
end

---@param state V2DepthState
---@param event V2DepthEvent|V2DepthRequest
---@param cfg V2DepthData
---@return V2DepthState
---@return V2RegionIntent[]
function rule.step(state, event, cfg)
    if next(state) then
        return state, {}
    elseif event.kind == 'depth_progress' then
        state.progress = progress(event, cfg)
    elseif event.kind == 'depth_order' then
        -- A gap closes this order. A late snapshot must not turn it into an advance.
        state.ground = decide(event, cfg) or false
    end
    return state, {}
end

return rule
