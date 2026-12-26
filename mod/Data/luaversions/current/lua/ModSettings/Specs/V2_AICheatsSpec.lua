-- Mod Settings specification for Great War V2 AI Cheats (`mod_id = 'v2_ai_cheats'`).
-- Plain-English labels and tooltips; fits inside V2_ModSettingsUI's non-scrolling row budget
-- (1 header + 8 rows). Pure data module imported by `ModSettings/Specs/Index.lua` (client UI)
-- and `ModSettings/AICheatsBridge.lua` (server VMs).

return {
    mod_id = 'v2_ai_cheats',
    title = 'AI Cheats',
    version = '1.0',
    order = 10,
    settings = {
        {
            key = 'gold_bonus',
            label = 'AI Extra Gold Income',
            tooltip = 'Bonus Gold the AI earns each turn. Difficulty Default leaves base game levels untouched '
                .. '(Off Recruit-Soldier, +10% Veteran, +50% Elite).',
            type = 'enum',
            default = 'preset',
            scope = 'campaign',
            choices = {
                { id = 'preset', label = 'Difficulty Default' },
                { id = 'off', label = 'Off (Fair)' },
                { id = '10', label = '+10%' },
                { id = '25', label = '+25%' },
                { id = '50', label = '+50%' },
            },
        },
        {
            key = 'supply_bonus',
            label = 'AI Extra Supply',
            tooltip = 'Adjusts AI campaign Gold-to-Supply conversion and battle Supply. Difficulty Default '
                .. 'leaves base game levels untouched and extra battle Supply Off.',
            type = 'enum',
            default = 'preset',
            scope = 'campaign',
            choices = {
                { id = 'preset', label = 'Difficulty Default' },
                { id = 'off', label = 'Off (Fair)' },
                { id = '25', label = '+25% (Campaign & Battle)' },
                { id = '50', label = '+50% (Campaign & Battle)' },
            },
        },
        {
            key = 'health_bonus',
            label = 'AI Unit Health',
            tooltip = 'Extra max health for AI units in tactical battles. Difficulty Default leaves base game '
                .. 'levels untouched (Off Recruit-Soldier, +25% Veteran, +50% Elite).',
            type = 'enum',
            default = 'preset',
            scope = 'campaign',
            choices = {
                { id = 'preset', label = 'Difficulty Default' },
                { id = 'off', label = 'Off (Fair)' },
                { id = '25', label = '+25%' },
                { id = '50', label = '+50%' },
            },
        },
        {
            key = 'damage_bonus',
            label = 'AI Unit Damage',
            tooltip = 'Extra weapon damage for AI units in tactical battles. Difficulty Default leaves base '
                .. 'game levels untouched (Off Recruit-Veteran, +50% Elite).',
            type = 'enum',
            default = 'preset',
            scope = 'campaign',
            choices = {
                { id = 'preset', label = 'Difficulty Default' },
                { id = 'off', label = 'Off (Fair)' },
                { id = '25', label = '+25%' },
                { id = '50', label = '+50%' },
            },
        },
        {
            key = 'free_vision',
            label = 'AI Sees Through Fog',
            tooltip = 'Lets the AI spot all your units in battle without scouting. Off by default on every difficulty.',
            type = 'bool',
            default = false,
            scope = 'campaign',
        },
        {
            key = 'free_tech',
            label = 'AI Free Tech Grants',
            tooltip = 'Gives the AI the base game free starting and era technologies without spending '
                .. 'Research Points. Off by default.',
            type = 'bool',
            default = false,
            scope = 'campaign',
        },
        {
            key = 'relaxed_limits',
            label = 'AI Higher Build Limits',
            tooltip = 'Raises AI per-turn structure cap (2 to 4), front support stack (3 to 5), '
                .. 'max battle tanks (4 to 8), and max assault wave (12 to 15). Off by default.',
            type = 'bool',
            default = false,
            scope = 'campaign',
        },
        {
            key = 'fast_reinforce',
            label = 'AI Faster Reinforcements',
            tooltip = 'Halves AI battle reinforcement delay (5s to 2.5s) and enables 2-company bursts. Off by default.',
            type = 'bool',
            default = false,
            scope = 'campaign',
        },
    },
}
