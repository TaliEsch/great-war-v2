-- Keep the temporary sector packet separate from both bounded census strings.
---@param claims string
return function(claims)
    local link = V2Engine
    assert(link and link.KV_Set('c3.paint', claims) == true and link.KV_Get('c3.paint') == claims, 'lost paint')
end
