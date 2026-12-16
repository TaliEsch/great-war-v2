-- Boundary fixture only. Give the shipped Lua a fresh *table* for each
-- low-level handle and let it decide when to intern the public object.
local _, confirm = dofile('tools/lua/harness.lua')
return function(host, modules, provide, api, refs, start)
    local pg, c, serial = {}, {}, 1000
    modules['Libs.C.CPGGame'] = pg
    modules['Libs.C.PGGame.CObjectManipulation'] = c
    local new = modules['Utils.PGType'].Create_CType
    local byID, ids, reclaimed = {}, {}, {}
    modules['Utils.PGType'].Create_CType = function(kind, ...)
        if kind ~= 'CObjectRef' then
            return new(kind, ...)
        end
        return {
            new = function(_, raw)
                return { PGType = kind, raw = raw }
            end,
        }
    end
    local unwrap = host.PG_Get_CObject
    host.PG_Get_CObject = function(obj)
        if obj.PGType == 'CObjectRef' then
            return obj.raw
        end
        return unwrap(obj)
    end
    local str = modules['Libs.PGGame.String']
    function str.Clear_CString(out)
        out.value = nil
    end
    local function handle(row)
        if row == nil then
            return
        end
        if not ids[row] then
            serial = serial + 17
            ids[row], byID[serial] = serial, row
        end
        return { row = row, id = ids[row] }
    end
    local function live(raw)
        confirm(not raw.deleted)
        return raw.row
    end
    function pg.LuaUtils_Delete_Object_Ref(raw)
        live(raw)
        raw.deleted = true
        reclaimed[raw.id] = (reclaimed[raw.id] or 0) + 1
    end
    local lookup, valid = api.Get_Object_By_Name, api.Is_Object_Valid
    local playerID, team = api.Get_Object_ID, api.Get_Capture_Point_Owning_Team
    function c.LuaAPI_Get_Object_By_Name(name)
        return handle(lookup(name))
    end
    function c.LuaAPI_Get_Object_By_ID(id)
        return handle(byID[id])
    end
    function c.LuaAPI_Get_Object_ID(raw)
        live(raw)
        return raw.id
    end
    function c.LuaAPI_Is_Object_Valid(raw)
        return valid(live(raw))
    end
    function c.LuaAPI_Get_Object_X(raw)
        return live(raw).easting
    end
    function c.LuaAPI_Get_Object_Y(raw)
        return live(raw).northing
    end
    function c.LuaAPI_Get_Object_Name(raw, out)
        local row = live(raw)
        out.value = row == refs.CAPTURE_POINT_ALLIED_01_000 and start.badName and 'WRONG_000' or row.name
    end
    function c.LuaAPI_Capture_Point_Get_Current_Owning_Team_ID(raw)
        return team(live(raw)) or math.huge
    end
    local defs = provide('Utils.ObjectDefs')
    local object = provide('Libs.PGGame.ObjectManipulation')
    for _, key in ipairs({
        'Get_Object_By_Name',
        'Get_Object_Name',
        'Is_Object_Valid',
        'Get_Object_X',
        'Get_Object_Y',
        'Get_Capture_Point_Owning_Team',
    }) do
        api[key] = confirm(object[key])
    end
    function api.Get_Object_ID(obj)
        if type(obj) == 'number' then
            return playerID(obj)
        end
        return object.Get_Object_ID(obj)
    end
    -- The bridge's player enumeration and event queue use persistent fixture
    -- rows. Only wrapped objects should cross into map Lua, including signals.
    local values, register = api.ObjectSet_Values, api.Register_Object_Signal
    function api.ObjectSet_Values(set)
        local nextItem = values(set)
        return function()
            local row = nextItem()
            if type(row) ~= 'table' then
                return row
            end
            return defs.Create_ObjectRef_Wrapper(handle(row))
        end
    end
    function api.Register_Object_Signal(obj, key, cb)
        local row = live(obj.raw)
        confirm(obj == object.Get_Object_By_Name(row.name) and obj == object.Get_Object_By_ID(ids[row]))
        register(row, key, cb)
    end
    function start.eventObject(row)
        local id = confirm(ids[row])
        confirm(reclaimed[id])
        local obj = defs.Create_ObjectRef_Wrapper(handle(row))
        confirm(obj == defs.Get_ObjectRef(id) and obj == object.Get_Object_By_Name(row.name))
        return obj
    end
end
