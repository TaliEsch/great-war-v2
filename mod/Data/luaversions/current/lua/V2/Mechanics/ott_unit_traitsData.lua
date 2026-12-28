-- Optional Over the Top (Workshop 2993435986) non-introspectable unit trait rows and
-- positive-only runtime detection metadata for Great War V2.
-- Zero dependency on Over the Top, zero OTT files/text copied. These rows are NEVER
-- registered unless `V2_AI_OTTUnitTraits.is_ott_active()` returns `true` at runtime.
-- Matches `V2UnitTraitSpec` in `unit_traitsData.lua`.

---@class V2OTTDetectProbe
---@field object_type string
---@field attribute string

---@class V2OTTUnitTraitsConfig
---@field detect_probe V2OTTDetectProbe
---@field company_keys table<string, boolean>
---@field ott_traits table<string, table>

local function fire_support_spec()
    -- OTT registers its 4 Weapons Companies in ModCompanyData as `INFANTRY_STORMTROOPER`;
    -- `override_tracked = true` and explicit `storm = false, morale_hold = false` keep them
    -- in fire-support overwatch instead of charging trenches as assault infantry.
    return {
        role = 'infantry',
        class = 'fire_support',
        wave_slot = 'overwatch',
        override_tracked = true,
        tags = {
            overwatch = true,
            storm = false,
            morale_hold = false,
        },
    }
end

---@type V2OTTUnitTraitsConfig
return {
    -- Strictly positive (> 0) engine attribute probe: returns fallback 0 when OTT is absent,
    -- 30 when Over the Top is active (never uses pop-cap or >= 0 count checks).
    detect_probe = {
        object_type = 'COMPANY_Weapons_German',
        attribute = 'TACTICALPRICE',
    },

    -- Exact uppercase company keys registered by Over the Top in stock-loaded `ModCompanyData`.
    company_keys = {
        COMPANY_WEAPONS_GERMAN = true,
        COMPANY_WEAPONS_BRITISH = true,
        COMPANY_WEAPONS_FRENCH = true,
        COMPANY_WEAPONS_AMERICAN = true,
    },

    ott_traits = {
        COMPANY_WEAPONS_GERMAN = fire_support_spec(),
        COMPANY_WEAPONS_BRITISH = fire_support_spec(),
        COMPANY_WEAPONS_FRENCH = fire_support_spec(),
        COMPANY_WEAPONS_AMERICAN = fire_support_spec(),
    },
}
