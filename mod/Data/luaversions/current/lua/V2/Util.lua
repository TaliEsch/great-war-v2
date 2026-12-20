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
        -- P111b: the save writer has only 253 payload bytes per string. Keep the stricter
        -- V2 budget for both keys and values; never truncate or split inside a reducer.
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

return util
