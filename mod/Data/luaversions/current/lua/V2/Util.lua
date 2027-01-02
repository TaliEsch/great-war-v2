---@class V2Util
local util = {}

---@param n number?
---@param low integer
---@param high integer
---@return boolean
function util.integer(n, low, high)
    return type(n) == 'number' and n >= low and n <= high and n == math.floor(n)
end

-- One traversal bounds both serialized data and work. Reject aliases, even acyclic ones.
---@generic T
---@param value T?
---@return T
function util.copy(value)
    local seen, left = {}, 2048
    local function visit(x, depth)
        left = left - 1
        assert(left >= 0 and depth <= 10, 'state exceeds size or nesting budget')
        if type(x) == 'table' then
            assert(not seen[x], 'aliased or cyclic state')
            seen[x] = true
            local out = {}
            for k, v in pairs(x) do
                assert(type(k) == 'string' or type(k) == 'number', 'unsupported state key')
                out[visit(k, depth + 1)] = visit(v, depth + 1)
            end
            return out
        end
        -- A large string can crash autosave. Reject oversized keys and values rather than truncate.
        if type(x) == 'string' then
            assert(#x <= 128 and not string.find(x, '%z'), 'unsafe save string')
            return x
        end
        assert(
            type(x) == 'boolean' or (type(x) == 'number' and math.abs(x) < math.huge),
            'unsupported state value'
        )
        return x
    end
    return visit(value, 0)
end

-- Zero file-scope upvalues on exported Util functions (SaveLoad serialization contract).
---@param link table
---@param prefix string
---@param from_idx integer?
---@param max_buckets integer?
function util.kv_clear_buckets(link, prefix, from_idx, max_buckets)
    if type(link) ~= 'table' or type(link.KV_Get) ~= 'function' or type(link.KV_Del) ~= 'function' then
        return
    end
    local start, limit = from_idx or 1, max_buckets or 512
    for i = start, limit do
        local key = prefix .. '.b' .. tostring(i)
        local ok_g, val, why_g = pcall(link.KV_Get, key)
        if not ok_g or why_g ~= nil or type(val) ~= 'string' then
            if not max_buckets then
                break
            end
        else
            pcall(link.KV_Del, key)
        end
    end
end

---Publish packed `<prefix>.b1..bN` KV buckets while preserving `spare_slots` free entries.
---Reuses contiguous existing buckets in place at zero net-new slot cost and cleans up tails.
---@param link table
---@param prefix string
---@param wires string[]
---@param max_buckets integer?
---@param spare_slots integer
---@return integer
function util.kv_publish_buckets(link, prefix, wires, max_buckets, spare_slots)
    local function kv_get(name)
        if type(link) ~= 'table' or type(link.KV_Get) ~= 'function' then
            return nil
        end
        local ok, val, why = pcall(link.KV_Get, name)
        if not ok or why ~= nil or type(val) ~= 'string' then
            return nil
        end
        return val
    end
    local function kv_put(name, text)
        if type(link) ~= 'table' or type(link.KV_Set) ~= 'function' then
            return false
        end
        local ok, wrote, why = pcall(link.KV_Set, name, text)
        if not ok or wrote ~= true or why ~= nil then
            return false
        end
        return kv_get(name) == text
    end
    local function kv_del(name)
        if type(link) ~= 'table' or type(link.KV_Del) ~= 'function' then
            return false
        end
        local ok, removed, why = pcall(link.KV_Del, name)
        if not ok or type(removed) ~= 'boolean' or why ~= nil then
            return false
        end
        return kv_get(name) == nil
    end
    local function clear_from(from_idx, upper)
        local limit = upper or 512
        for i = from_idx, limit do
            local key = prefix .. '.b' .. tostring(i)
            if kv_get(key) ~= nil then
                kv_del(key)
            elseif not upper then
                break
            end
        end
    end
    local function probe_free(limit)
        local probe = prefix .. '._r'
        local created, stuck = {}, 0
        for i = 1, limit do
            local pkey = probe .. tostring(i)
            if kv_put(pkey, '1') then
                created[#created + 1] = pkey
            else
                if kv_get(pkey) ~= nil and not kv_del(pkey) then
                    stuck = stuck + 1
                end
                break
            end
        end
        for i = #created, 1, -1 do
            if not kv_del(created[i]) then
                stuck = stuck + 1
            end
        end
        return #created, stuck
    end
    local function plan_budget(want, keep_existing)
        local free_slots, stuck = probe_free(spare_slots + (want - keep_existing))
        local usable = free_slots - stuck
        if usable < spare_slots then
            local deficit = spare_slots - usable
            for i = keep_existing, 1, -1 do
                keep_existing = i - 1
                if kv_del(prefix .. '.b' .. tostring(i)) then
                    deficit = deficit - 1
                    if deficit == 0 then
                        break
                    end
                end
            end
            if deficit > 0 then
                return 0, 0
            end
            return keep_existing, keep_existing
        end
        return math.min(want, keep_existing + (usable - spare_slots)), keep_existing
    end
    local want = max_buckets and math.min(#wires, max_buckets) or #wires
    if want == 0 then
        clear_from(1, max_buckets)
        return 0
    end
    local keep_existing = 0
    for i = 1, want do
        if kv_get(prefix .. '.b' .. tostring(i)) ~= nil then
            keep_existing = i
        else
            break
        end
    end
    clear_from(keep_existing + 1, max_buckets)
    local target, active = plan_budget(want, keep_existing)
    local written = 0
    for i = 1, target do
        if kv_put(prefix .. '.b' .. tostring(i), wires[i]) then
            written = i
        else
            clear_from(i, math.max(i, active))
            break
        end
    end
    return written
end

return util
