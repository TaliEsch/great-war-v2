-- One fixed synthetic decision window. Only the first direction has draft UI.
return {
    start = 19,
    price = 50,
    floor = 500,
    max_supply = 9999999,
    fee = 100,
    reduction = 75,
    control = { source = 'STRATEGIC_REGION_19', dest = 'STRATEGIC_REGION_20' },
    plans = {
        V2_preparation_19_32_r19 = {
            source = 'STRATEGIC_REGION_19',
            dest = 'STRATEGIC_REGION_32',
            side = 'Faction1_Strategic',
            opponent = 'Faction2_Strategic',
        },
        V2_preparation_32_19_r19 = {
            source = 'STRATEGIC_REGION_32',
            dest = 'STRATEGIC_REGION_19',
            side = 'Faction2_Strategic',
            opponent = 'Faction1_Strategic',
        },
    },
}
