-- Pre-battle fortification adapter: disables free Supplement cheats and ensures >= 4 comm trenches.
local M = {}

local function is_comm_type(gd, object_type)
    return type(gd) == 'table'
        and type(gd.ObjectsToTrack) == 'table'
        and object_type ~= nil
        and gd.ObjectsToTrack[object_type] == 'COMM'
end

local function is_anchor_object(ctx, gd, obj)
    if not ctx.misc or not ctx.misc.IsObjectValid(obj) then
        return false
    end
    local name = ctx.game.Get_Object_Type_Name(obj)
    local kind = gd.ObjectsToTrack and gd.ObjectsToTrack[name]
    if kind == 'TRENCH' or kind == 'COMM' then
        return true
    end
    return ctx.game.Get_Object_Classification(obj) == 'Building'
        and ctx.game.Is_Object_In_State(obj, 'CanGarrison') == true
        and ctx.game.Get_Object_Owner_Player(obj) == gd.AIPlayer
end

local function has_comm_mapping(gd)
    if type(gd) ~= 'table' or type(gd.ObjectsToTrack) ~= 'table' then
        return false
    end
    for _, kind in pairs(gd.ObjectsToTrack) do
        if kind == 'COMM' then
            return true
        end
    end
    return false
end

local function has_nearby_anchor(ctx, gd, asset)
    if not ctx.misc or type(ctx.misc.GetObjectsInRadius) ~= 'function' then
        return true, true
    end
    local pos = asset.Position
    if type(pos) ~= 'table' then
        return false, true
    end
    local radius = gd.Distance_CommunicationsTrench or 600
    local found = ctx.misc.GetObjectsInRadius({ x = pos.X, y = pos.Y }, radius)
    if type(found) ~= 'table' then
        return false, false
    end
    for _, obj in pairs(found) do
        if is_anchor_object(ctx, gd, obj) then
            return true, true
        end
    end
    return false, true
end

local function resolve_base(pbm, asset)
    return type(pbm.GetBaseObjectType) == 'function' and pbm:GetBaseObjectType(asset) or asset
end

---Count existing built COMM trenches using stock PreBattleManager:FindExistingObject on layout entries.
---@param pbm table
---@param saved_layout table[]
---@param gd table
---@return integer
function M.count_existing_comms(pbm, saved_layout, gd)
    if type(pbm.FindExistingObject) ~= 'function' then
        return 0
    end
    local count = 0
    for i = 1, #saved_layout do
        local base = resolve_base(pbm, saved_layout[i])
        if
            type(base) == 'table'
            and is_comm_type(gd, base.ObjectType)
            and pbm:FindExistingObject(base) ~= nil
        then
            count = count + 1
        end
    end
    return count
end

---Zero all 4 stock free-Supply supplement fields in GameplayData.
---@param gd table?
function M.zero_supplements(gd)
    if type(gd) ~= 'table' then
        return
    end
    gd.Currency_CampaignMinimumSupplement = 0
    gd.Currency_SpurPurchaseMinimumSupplement = 0
    gd.Currency_TrenchPurchaseMinimumSupplement = 0
    gd.Currency_CommunicationsTrenchPurchaseMinimumSupplement = 0
end

---Return true only when all 4 stock free-Supply supplement fields are strictly zero.
---@param gd table?
---@return boolean
function M.supplements_zero(gd)
    return type(gd) == 'table'
        and gd.Currency_CampaignMinimumSupplement == 0
        and gd.Currency_SpurPurchaseMinimumSupplement == 0
        and gd.Currency_TrenchPurchaseMinimumSupplement == 0
        and gd.Currency_CommunicationsTrenchPurchaseMinimumSupplement == 0
end

local function snapshot_layout(layout)
    local out = {}
    if type(layout) ~= 'table' then
        return out
    end
    for _, asset in pairs(layout) do
        if type(asset) == 'table' then
            out[#out + 1] = asset
        end
    end
    return out
end

local function can_top_up_comms(pbm, gd)
    return type(pbm.FindExistingObject) == 'function'
        and type(pbm.SpawnAsset) == 'function'
        and type(pbm.Purchase) == 'function'
        and has_comm_mapping(gd)
end

local function build_extra_comms(ctx, pbm, player, remaining, saved_layout, gd, built, target_comm)
    if not can_top_up_comms(pbm, gd) then
        return remaining, built, false
    end
    local supply = remaining
    local count = built
    local had_failure = false
    for i = 1, #saved_layout do
        if count >= target_comm or supply < 1 then
            break
        end
        local base = resolve_base(pbm, saved_layout[i])
        if type(base) == 'table' and is_comm_type(gd, base.ObjectType) then
            local anchored, query_ok = has_nearby_anchor(ctx, gd, base)
            if not query_ok then
                had_failure = true
            elseif anchored and not pbm:FindExistingObject(base) then
                ctx.spawn_attempted = true
                local obj, _, reimbursement = pbm:SpawnAsset(player, base, false)
                if obj then
                    supply = pbm:Purchase(obj, supply, reimbursement or 0)
                    count = count + 1
                else
                    had_failure = true
                end
            end
        end
    end
    local exhausted = count >= target_comm or supply < 1 or not had_failure
    return supply, count, exhausted
end

---Run stock trench purchase once with supplements zeroed, then top up comm trenches to target_comm.
---Returns `(spent, built, exhausted)` where `exhausted` is true when target_comm was reached or no
---further anchored affordable comm slot could be built with remaining pre-battle Supply.
---@param ctx table
---@param pbm table
---@param orig_purchase fun(self: table, player: any, supply: number, layout: table): number?
---@param player any
---@param supply number
---@param layout table
---@param gd table
---@param target_comm integer
---@return number?, integer, boolean
function M.run(ctx, pbm, orig_purchase, player, supply, layout, gd, target_comm)
    M.zero_supplements(gd)
    local saved_layout = snapshot_layout(layout)
    ctx.spawn_attempted = true
    local ok, spent = pcall(orig_purchase, pbm, player, supply, layout)
    if not ok or type(spent) ~= 'number' then
        return nil, 0, false
    end
    local remaining = math.max(0, math.floor(supply) - spent)
    local built = M.count_existing_comms(pbm, saved_layout, gd)
    local exhausted = built >= target_comm or remaining < 1
    if not exhausted then
        local after_supply, after_built, done =
            build_extra_comms(ctx, pbm, player, remaining, saved_layout, gd, built, target_comm)
        spent = math.floor(supply) - after_supply
        built = after_built
        exhausted = done
    end
    return spent, built, exhausted
end

return M
