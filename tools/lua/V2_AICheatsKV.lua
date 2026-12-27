-- Isolated reviewed KV adapter for AI Cheat settings (`ModSettings/AICheatsKV.lua`).
-- Strictly scoped to the single key `'v2.ai_cheats'` on `V2Engine.KV_Get` / `V2Engine.KV_Set`
-- plus read-only `V2Engine.Is_Tactical_Return` (never consumes the flag).
-- Fails closed silently when `V2Engine` is absent (no-DLL runs) or returns an error/non-string
-- so stock AI remains 100% unchanged when off or unreadable.

local M = {}

local ALLOWED_KEY = 'v2.ai_cheats'

---@param key string
---@return string?
function M.get(key)
    if key ~= ALLOWED_KEY then
        return nil
    end
    if type(V2Engine) ~= 'table' or type(V2Engine.KV_Get) ~= 'function' then
        return nil
    end
    local ok, raw = pcall(V2Engine.KV_Get, key)
    if ok and type(raw) == 'string' then
        return raw
    end
    return nil
end

---@param key string
---@param val string
---@return boolean
function M.set(key, val)
    if key ~= ALLOWED_KEY or type(val) ~= 'string' then
        return false
    end
    if type(V2Engine) ~= 'table' or type(V2Engine.KV_Set) ~= 'function' then
        return false
    end
    local ok, res = pcall(V2Engine.KV_Set, key, val)
    return ok and res == true
end

---@return boolean?
function M.is_tactical_return()
    if type(V2Engine) ~= 'table' or type(V2Engine.Is_Tactical_Return) ~= 'function' then
        return nil
    end
    local ok, res = pcall(V2Engine.Is_Tactical_Return)
    if ok and type(res) == 'boolean' then
        return res
    end
    return nil
end

return M
