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
    return data
end
