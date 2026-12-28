-- Build 17044257: fresh Allied May 1916, after the two opening reports.
return {
    opening = 'CAMPAIGN_STRATEGIC_ALLIES_01',
    reports = { 'EVENT_CAMPAIGN_INTRO_F1_1916', 'EVENT_SYS_INCREASE_RESEARCH_GRANT' },
    -- Optional runtime match when Over the Top replaces the stock Allied 1916 intro.
    intro_alt = 'OTT_CAMPAIGN_INTRO',
    round = 18,
    month = 5,
    year = 1916,
    gold = 6000,
    supply = 2000,
    card = 'EVENT_V2_AMIENS_BREAD',
    carts = 'EVENT_V2_AMIENS_CARTS',
    stores = 'EVENT_V2_AMIENS_STORES',
}
