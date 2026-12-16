-- The engine has already selected a leaf. Never infer its identity from count.
require('MapScripts.FAR_20x22_MAP_03')

local function read_number(getter)
    local ok, n = pcall(getter)
    if ok and type(n) == 'number' and n >= 0 and n <= 999999 and n == math.floor(n) then
        return tostring(n)
    end
    return '?'
end

local function show(entry, instance, rows)
    if MapData.CurrentModeStringCheck ~= 'CAMPAIGN' then
        return
    end
    local row = Phase01_ObjectiveObjects.Bonus_01.Obj
    if not row then
        return
    end
    local server = type(PGServer) == 'table' and PGServer or {}
    local text = 'DF '
        .. entry
        .. '  R'
        .. read_number(server.Get_Current_Defender_Strategic_Region)
        .. '  N'
        .. read_number(server.Get_Current_Front_Battle_Count)
        .. '  Age'
        .. read_number(server.Get_Current_Front_Age)
    Misc.ListBoxText_Set_Text('designerTextListBox', row, text, false)
    if rows.id then
        Misc.ListBoxText_Set_Text('designerTextListBox', rows.id, instance, false)
    elseif not rows.attempted then
        rows.attempted = true
        rows.id = Misc.ListBoxText_Add_Text('designerTextListBox', instance, false)
    end
    Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
end

return function(entry)
    local ok, id = pcall(Get_Instance_Name)
    if not ok or type(id) ~= 'string' or #id > 80 or not string.match(id, '^[%w_]+$') then
        id = '?'
    end
    local stock, rows = SetObjectiveText, {}
    local function after_stock(...)
        -- Display failure must never replace or interrupt stock setup.
        pcall(show, entry, id, rows)
        return ...
    end
    function SetObjectiveText(...)
        return after_stock(stock(...))
    end
end
