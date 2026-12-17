-- V2_TEST only. Command trenches are capture points. A return is not a kill receipt.
---@param side V2Side
---@param name string
local function identity(side, name)
    local ref = side.CTrenchObjRef
    local named = Get_Object_By_Name(name)
    if not ref or not named or Is_Object_Valid(ref) ~= true or Is_Object_Valid(named) ~= true then
        return
    end
    local id = Get_Object_ID(ref)
    if
        type(id) == 'number'
        and id > 0
        and id < math.huge
        and id == math.floor(id)
        and Get_Object_ID(named) == id
        and Get_Object_Name(ref) == name
        and Get_Capture_Point_Owning_Team(ref) == side.TeamRef
    then
        return id
    end
end

local function strike(a, b)
    local home = identity(a, 'PLAYER_COMMAND_TRENCH')
    local away = identity(b, 'GERMAN_COMMAND_TRNCH')
    if not home or not away or home == away or type(PGServer.Kill_Object) ~= 'function' then
        return 'blocked'
    end
    PGServer.Kill_Object(b.CTrenchObjRef)
    return 'requested'
end

return function(a, b)
    local ok, status = pcall(strike, a, b)
    local row = Phase01_ObjectiveObjects.Bonus_02.Obj
    if type(row) == 'string' and row:match('^designerTextListBoxrow%d+$') then
        Misc.ListBoxText_Set_Text(
            'designerTextListBox',
            row,
            'V2_TEST HQ ' .. (ok and status or 'unknown'),
            false
        )
    end
end
