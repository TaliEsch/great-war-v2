-- Optional Over the Top (Workshop 2993435986) non-introspectable unit trait rows and
-- positive-only runtime detection metadata for Great War V2.
-- Zero dependency on Over the Top, zero OTT files/text copied. These rows are NEVER
-- registered unless `V2_AI_OTTUnitTraits.is_ott_active()` returns `true` at runtime.
-- Matches `V2UnitTraitSpec` in `unit_traitsData.lua` (`w/gemini-unit-traits`).

---@class V2OTTDetectProbe
---@field object_type string
---@field attribute string

---@class V2OTTUnitTraitsConfig
---@field detect_probe V2OTTDetectProbe
---@field company_keys table<string, boolean>
---@field ott_traits table<string, table>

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

    -- Non-introspectable traits for OTT's 4 Weapons Companies (registered in OTT's
    -- ModCompanyData as `INFANTRY_STORMTROOPER`, so `override_tracked = true` and explicit
    -- `storm = false, morale_hold = false` keep them in fire-support / overwatch instead of
    -- marching brittle, slow 60-man companies into close-range trench charges).
    ott_traits = {
        COMPANY_WEAPONS_GERMAN = {
            role = 'infantry',
            class = 'fire_support',
            wave_slot = 'overwatch',
            min_range = 2700,
            speed = 155,
            override_tracked = true,
            tags = {
                overwatch = true,
                suppression = true,
                brittle = true,
                mortar_standoff = true,
                storm = false,
                morale_hold = false,
            },
        },
        COMPANY_WEAPONS_BRITISH = {
            role = 'infantry',
            class = 'fire_support',
            wave_slot = 'overwatch',
            min_range = 2700,
            speed = 165,
            override_tracked = true,
            tags = {
                overwatch = true,
                suppression = true,
                brittle = true,
                mortar_standoff = true,
                storm = false,
                morale_hold = false,
            },
        },
        COMPANY_WEAPONS_FRENCH = {
            role = 'infantry',
            class = 'fire_support',
            wave_slot = 'overwatch',
            speed = 170,
            override_tracked = true,
            tags = {
                overwatch = true,
                suppression = true,
                brittle = true,
                storm = false,
                morale_hold = false,
            },
        },
        COMPANY_WEAPONS_AMERICAN = {
            role = 'infantry',
            class = 'fire_support',
            wave_slot = 'overwatch',
            speed = 180,
            override_tracked = true,
            tags = {
                overwatch = true,
                suppression = true,
                brittle = true,
                storm = false,
                morale_hold = false,
            },
        },
    },
}
