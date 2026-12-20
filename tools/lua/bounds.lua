-- Offline controls. Optional stock Lua root adds the restricted VM and public
-- TGWUtils wrapper; native results are always synthetic.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local source = arg and arg[1]
local load, sandbox, restricted, host = host_fixture(source)
local env = restricted and restricted:new():get_sandbox_env() or sandbox()
local read = load('tools/lua/V2_TESTBounds.lua', env)
local name = 'Get_Map_Playable_Boundary_Coordinates'
local api = {}
confirm(type(read) == 'function' and read() == '?')
env.PGGame = api
confirm(read() == '?')
api[name] = true
confirm(read() == '?')

local calls, nargs, result = 0, 0, nil
api[name] = function(...)
    calls, nargs = calls + 1, select('#', ...)
    return result
end
local function check(value, expected)
    result = value
    local before = calls
    local row = read()
    confirm(calls == before + 1 and nargs == 0, 'expected one no-argument query')
    confirm(row == (expected or '?'), 'unexpected bounds: ' .. tostring(row))
end

local function box(left, right, bottom, top)
    return { MinX = left, MaxX = right, MinY = bottom, MaxY = top }
end
local vale = box(-12440, 12440, -14400, 3200)
check(vale, 'X-12440:12440 Y-14400:3200')
check(nil)
check(box(-12440, 12440, -3200, 14400), 'X-12440:12440 Y-3200:14400')
check(box(-12440, 12440, -15540, 15540), 'X-12440:12440 Y-15540:15540')
check(box(-13660, 13660, -16760, 16760), 'X-13660:13660 Y-16760:16760')
check(box(-7, -6, -0.0, 13), 'X-7:-6 Y0:13')
check(false)
check('X-7:-6 Y0:13')
check({ -7, -6, 0, 13 })
check(setmetatable({}, { __index = vale }))
local extra = box(-1, 2, -3, 4)
extra.MaxZ = 5
check(extra)

for key, n in pairs(vale) do
    local rect = box(vale.MinX, vale.MaxX, vale.MinY, vale.MaxY)
    rect[key] = nil
    check(rect)
    for _, invalid in ipairs({ false, tostring(n), {}, n + 0.01, 0 / 0, math.huge, -math.huge }) do
        rect[key] = invalid
        check(rect)
    end
end
check(box(-13661, 1, 2, 3))
confirm(read('Map02') == 'X-13661:1 Y2:3' and read(true) == '?')
check(box(-14900, 14900, -16760, 16760))
confirm(read('Map02') == 'X-14900:14900 Y-16760:16760')
check(box(-14901, 14900, -16760, 16760))
confirm(read('Map02') == '?')
check(box(0, 13661, 2, 3))
check(box(0, 1, -16761, 3))
check(box(0, 1, 2, 16761))
check(box(1, 1, 2, 3))
check(box(2, 1, 2, 3))
check(box(0, 1, 2, 2))
check(box(0, 1, 3, 2))
api[name] = function()
    return vale, 'failed'
end
confirm(read() == '?')
api[name] = function()
    error('not in map')
end
confirm(read() == '?')
api[name] = function()
    return vale
end
confirm(read() == 'X-12440:12440 Y-14400:3200', 'no stale error')

if source then
    local function noop() end
    local guard = host.PG_Require('Utils.UniqueGuard')
    guard.Get_Stored_Value, guard.Store_Value = noop, noop
    host.PG_Require('Utils.TypeChecker').Register_Type_Validation = noop
    local token = {}
    host.PG_Require('Libs.C.PGGame.CTGWUtils')['LuaAPI_' .. name] = function(...)
        confirm(select('#', ...) == 0)
        return token
    end
    host.PG_Require('Utils.CLuaValue').Unpack_And_Clean_Raw_CValue = function(raw)
        confirm(raw == token)
        return 19, 31, -87, -23
    end
    local stock = load(source .. 'pglua/Libs/PGGame/TGWUtils.lua', host)
    local public = {}
    for _, key in ipairs(stock[1]) do
        public[key] = stock[key]
    end
    env.PGGame = public
    confirm(read() == 'X19:31 Y-87:-23', 'stock public wrapper and field order')
end
