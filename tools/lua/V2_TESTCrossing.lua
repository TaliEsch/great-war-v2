-- M3b alone. Do not change the global saved in June or mix this with RECREATE.
return function(link, tag)
    assert(link.Set_Native_Recreate(false, 32, 3) == true, 'Ornes refused')
    assert(link.Log('INFO', 'M3 requested Ornes ' .. tag) == true, 'missing request')
end
