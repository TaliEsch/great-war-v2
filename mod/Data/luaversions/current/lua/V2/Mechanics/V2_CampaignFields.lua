-- Apply only to a fresh depth table. The old trials keep their own route.
-- Native 19:1 is d0, not the three-star 1916 opening. Both armies visit
-- the same ground. F1 is Allied, F2 German; centres follow flag order.
---@param data V2DepthData
---@return V2DepthData
return function(data)
    data.routes[19].sites = { 'verduna', 'verdunb', 'verdunc', 'verdund' }
    data.sites.verduna = {
        title = 'Ville-devant-Chaumont',
        instance = 'V2_VERDUN_D0_VILLE_DEVANT_CHAUMONT_1916',
        homeX = 8180,
        homeY = -10780,
        awayX = 5780,
        awayY = 12420,
        relief = {
            F1 = { { -8620, -6780 }, { -1420, -4380 }, { 7700, -3580 } },
            F2 = { { -7660, 4420 }, { 20, 4420 }, { 6260, 3620 } },
        },
    }
    data.sites.verdunb = {
        title = 'Bois des Caures',
        instance = 'V2_VERDUN_D1_BOIS_DES_CAURES_1916',
        homeX = -5740,
        homeY = -11580,
        awayX = 8180,
        awayY = 11620,
        relief = {
            F1 = { { -6220, -5980 }, { 7700, -3580 } },
            F2 = { { -10540, 4420 }, { 7220, 3620 } },
        },
    }
    data.sites.verdunc = {
        title = 'Beaumont',
        instance = 'V2_VERDUN_D2_BEAUMONT_1916',
        homeX = -6700,
        homeY = -11580,
        awayX = -5740,
        awayY = 10820,
        relief = {
            F1 = { { -6700, -6780 }, { -1420, -4380 }, { 3860, -3580 } },
            F2 = { { -7180, 3620 }, { -460, 5220 }, { 7220, 3620 } },
        },
    }
    data.sites.verdund = {
        title = 'Louvemont',
        instance = 'V2_VERDUN_D3_LOUVEMONT_1916',
        homeX = 4340,
        homeY = -12380,
        awayX = -6700,
        awayY = 10820,
        relief = {
            F1 = { { -4300, -4380 }, { 6740, -5180 } },
            F2 = { { -4300, 3620 }, { 2900, 2820 } },
        },
    }
    -- Strategic_Regions.xml: Nancy (2) → Metz (4), Château-Thierry (4) → Meaux (3).
    -- Metz retains its stock opening. Both attacks run north, but at Meaux
    -- it is the German army that approaches from the south.
    data.routes[20] = {
        source = 13,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 4,
        year = 1916,
        sites = { [2] = 'metzb', [3] = 'metzc', [4] = 'metzd' },
    }
    data.routes[91] = {
        source = 16,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 4,
        maximum = 3,
        year = 1916,
        sites = { 'meauxa', 'meauxb', 'meauxc' },
    }
    data.sites.metzb = {
        title = 'Vionville',
        instance = 'V2_METZ_D1_VIONVILLE_FLAVIGNY_1916',
        homeX = -1420,
        homeY = -10780,
        awayX = 5300,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 8660, -3580 } },
            F2 = { { -2380, 5220 }, { 8180, 6820 } },
        },
    }
    data.sites.metzc = {
        title = 'Rezonville',
        instance = 'V2_METZ_D2_REZONVILLE_1916',
        homeX = 5300,
        homeY = -10780,
        awayX = -6220,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -5180 }, { -1420, -4380 }, { 8660, -3580 } },
            F2 = { { -9580, 4420 }, { -3340, 6820 }, { 4340, 5220 } },
        },
    }
    data.sites.metzd = {
        title = 'Gravelotte',
        instance = 'V2_METZ_D3_REZONVILLE_GRAVELOTTE_1916',
        homeX = -6220,
        homeY = -10780,
        awayX = 1940,
        awayY = 12420,
        relief = {
            F1 = { { -8140, -2780 }, { -460, -4380 } },
            F2 = { { -5260, 5220 }, { 3380, 5220 } },
        },
    }
    data.sites.meauxa = {
        title = 'Trocy-en-Multien',
        instance = 'V2_MEAUX_D0_TROCY_EN_MULTIEN_1916',
        homeX = -9100,
        homeY = 11620,
        awayX = -8140,
        awayY = -12380,
        relief = {
            F1 = { { -460, 3620 }, { 5300, 3620 }, { 8660, 9220 } },
            F2 = { { -6700, -5180 }, { 1460, -4380 }, { 7220, -4380 } },
        },
    }
    data.sites.meauxb = {
        title = 'Etrepilly',
        instance = 'V2_MEAUX_D1_ETREPILLY_THEROUANNE_1916',
        homeX = 7220,
        homeY = 11620,
        awayX = -9100,
        awayY = -10780,
        relief = {
            F1 = { { -7180, 5220 }, { 4340, 3620 } },
            F2 = { { -8620, -3580 }, { 6740, -3580 } },
        },
    }
    data.sites.meauxc = {
        title = 'Barcy-Chambry',
        instance = 'V2_MEAUX_D2_BARCY_CHAMBRY_1916',
        homeX = -5740,
        homeY = 12420,
        awayX = 7220,
        awayY = -10780,
        relief = {
            F1 = { { -5260, 3620 }, { 1940, 4420 }, { 8660, 7620 } },
            F2 = { { -6700, -3580 }, { -1420, -5980 }, { 9620, -3580 } },
        },
    }
    return data
end
