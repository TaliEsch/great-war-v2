-- Candidate object types only. Native prices live in docs/designs/crises.md.
return {
    side = 'Faction1_Strategic',
    year = 1916,
    month = 10,
    max_currency = 9999999,
    max_will = 999,
    supply_floor = 500,
    resources_floor = 1000,
    ballot = {
        object_type = 'V2_CRISES_AUS_BALLOT',
        cause = 'overseas_service',
        supply_cost = 200,
        resources_cost = 100,
        supply_gain = 0,
    },
    relief = {
        object_type = 'V2_CRISES_AUS_RELIEF',
        cause = 'stores_after_ballot',
        supply_cost = 200,
        resources_cost = 0,
        supply_gain = 100,
        will_gain = 5,
    },
}
