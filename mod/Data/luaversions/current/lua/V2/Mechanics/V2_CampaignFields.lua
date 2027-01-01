-- Apply only to a fresh depth table. The old trials keep their own route.
-- Native 19:1 is d0, not the three-star 1916 opening. Both armies visit
-- the same ground. F1 is Allied, F2 German; centres follow flag order.
---@param data V2DepthData
---@return V2DepthData
return function(data)
    -- Use the campaign name, then a distinct battlefield after a colon.
    -- Keep the region intact; shorten only the battlefield to fit 28 bytes.
    -- A newly exposed approach starts at age zero, even to an old battlefield.
    data.newBorders = true
    data.fixedBanks = true
    -- Every border into Thionville uses this family, including a newly opened front.
    data.sites.opening.early = 'FAR_20X25_MAP_02_000_ALLIED'
    data.sites.bezonvaux.title = 'Thionville: Bezonvaux'
    data.sites.ornes.title = 'Thionville: Ornes'
    data.routes[19].sites = { 'verduna', 'verdunb', 'verdunc', 'verdund' }
    data.sites.verduna = {
        title = 'Verdun: Ville-dvt-Chaumont',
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
        title = 'Verdun: Bois des Caures',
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
        title = 'Verdun: Beaumont',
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
        title = 'Verdun: Louvemont',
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
    -- Both attacks run north, but at Meaux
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
        title = 'Metz: Vionville',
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
        title = 'Metz: Rezonville',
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
        title = 'Metz: Gravelotte',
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
        title = 'Meaux: Trocy-en-Multien',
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
        title = 'Meaux: Étrépilly',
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
        title = 'Meaux: Barcy-Chambry',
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
    -- Rethel → Château-Thierry, Laon → Soissons, Verdun → Stenay,
    -- Villers-Bretonneux → Péronne. Each has a fixed stock approach.
    -- All four advances run north; only the first two are German.
    data.routes[16] = {
        source = 62,
        frame = 'compact',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 4,
        year = 1916,
        sites = { [2] = 'chateauthierryb', [3] = 'chateauthierryc', [4] = 'chateauthierryd' },
    }
    data.sites.chateauthierryb = {
        title = 'Château-Thierry: Monthiers',
        instance = 'V2_CHATEAU_THIERRY_D1_MONTHIERS_HILL193_1916',
        homeX = -9580,
        homeY = 10820,
        awayX = 1460,
        awayY = -9180,
        relief = {
            F1 = { { -4300, 8420 }, { 7220, 5220 } },
            F2 = { { -3820, -3580 }, { 6740, -3580 } },
        },
    }
    data.sites.chateauthierryc = {
        title = 'Château-Thierry: Givry',
        instance = 'V2_CHATEAU_THIERRY_D2_CLIGNON_BELLEAU_1916',
        homeX = 6260,
        homeY = 10020,
        awayX = -9580,
        awayY = -8380,
        relief = {
            F1 = { { -7660, 4420 }, { 4340, 5220 }, { 10100, 6820 } },
            F2 = { { -8140, -2780 }, { 500, -4380 }, { 6260, -4380 } },
        },
    }
    data.sites.chateauthierryd = {
        title = 'Château-Thierry: Belleau',
        instance = 'V2_CHATEAU_THIERRY_D3_BOIS_DE_BELLEAU_LUCY_1916',
        homeX = -4300,
        homeY = 10020,
        awayX = 6260,
        awayY = -9180,
        relief = {
            F1 = { { -2860, 4420 }, { 7220, 5220 } },
            F2 = { { -3340, -2780 }, { 1460, -2780 } },
        },
    }
    data.routes[23] = {
        source = 39,
        frame = 'wide',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 4,
        year = 1916,
        sites = { [2] = 'soissonsb', [3] = 'soissonsc', [4] = 'soissonsd' },
    }
    data.sites.soissonsb = {
        title = 'Soissons: Pargny',
        instance = 'V2_SOISSONS_D1_CHAVIGNON_PARGNY_1916',
        homeX = -5740,
        homeY = 12420,
        awayX = 9620,
        awayY = -9980,
        relief = {
            F1 = { { -7660, 7620 }, { 1460, 3620 } },
            F2 = { { -8140, -5980 }, { 7220, -4380 } },
        },
    }
    data.sites.soissonsc = {
        title = 'Soissons: Chemin des Dames',
        instance = 'V2_SOISSONS_D2_CHEMIN_DES_DAMES_1916',
        homeX = -5740,
        homeY = 12420,
        awayX = -5740,
        awayY = -9980,
        relief = {
            F1 = { { -5260, 3620 }, { 3860, 4420 } },
            F2 = { { -8620, -3580 }, { 5780, -3580 } },
        },
    }
    data.sites.soissonsd = {
        title = 'Soissons: Aizy-Jouy',
        instance = 'V2_SOISSONS_D3_AIZY_JOUY_1916',
        homeX = -9100,
        homeY = 13220,
        awayX = -5740,
        awayY = -9980,
        relief = {
            F1 = { { -9580, 6020 }, { -2860, 4420 }, { 9140, 6820 } },
            F2 = { { -10060, -4380 }, { -1420, -4380 }, { 8180, -4380 } },
        },
    }
    data.routes[32].sites[4] = 'thionvilled'
    data.sites.thionvilled = {
        title = 'Thionville: Grémilly',
        instance = 'V2_THIONVILLE_D3_GREMILLY_AZANNES_1916',
        homeX = 6740,
        homeY = -9980,
        awayX = 20,
        awayY = 12420,
        relief = {
            F1 = { { -2860, -3580 }, { 1460, -5980 } },
            F2 = { { -7180, 3620 }, { -940, 6020 } },
        },
    }
    data.routes[33] = {
        source = 19,
        frame = 'wide',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 4,
        maximum = 4,
        year = 1916,
        sites = { [2] = 'stenayb', [3] = 'stenayc', [4] = 'stenayd' },
    }
    data.sites.stenayb = {
        title = 'Stenay: Chassogne',
        instance = 'V2_STENAY_D1_CHASSOGNE_1916',
        homeX = 2420,
        homeY = -9180,
        awayX = -8620,
        awayY = 12420,
        relief = {
            F1 = { { -10540, -3580 }, { 8660, -3580 } },
            F2 = { { -8620, 4420 }, { 3380, 6820 } },
        },
    }
    data.sites.stenayc = {
        title = 'Stenay: Villers-devant-Dun',
        instance = 'V2_STENAY_D2_VILLERS_1916',
        homeX = -8620,
        homeY = -9980,
        awayX = 6260,
        awayY = 11620,
        relief = {
            F1 = { { -2860, -3580 }, { 8660, -3580 } },
            F2 = { { -8140, 5220 }, { 500, 3620 } },
        },
    }
    data.sites.stenayd = {
        title = 'Stenay: Bois de Tailly',
        instance = 'V2_STENAY_D3_TAILLY_1916',
        homeX = 6260,
        homeY = -10780,
        awayX = 7220,
        awayY = 13220,
        relief = {
            F1 = { { -9100, -5980 }, { -940, -3580 }, { 8180, -4380 } },
            F2 = { { -10540, 6020 }, { -3340, 8420 }, { 7700, 4420 } },
        },
    }
    data.routes[40] = {
        source = 37,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 4,
        year = 1916,
        sites = { [2] = 'peronneb', [3] = 'peronnec', [4] = 'peronned' },
    }
    data.sites.peronneb = {
        title = 'Péronne: Hardécourt',
        instance = 'V2_PERONNE_D1_HARDECOURT_1916',
        homeX = 5780,
        homeY = -9980,
        awayX = -2380,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 1940, -3580 } },
            F2 = { { -6700, 6020 }, { 5780, 4420 } },
        },
    }
    data.sites.peronnec = {
        title = 'Péronne: Maurepas',
        instance = 'V2_PERONNE_D2_MAUREPAS_1916',
        homeX = -2380,
        homeY = -10780,
        awayX = 7700,
        awayY = 12420,
        relief = {
            F1 = { { -3820, -3580 }, { 8180, -5980 } },
            F2 = { { -6220, 10020 }, { 7700, 4420 } },
        },
    }
    data.sites.peronned = {
        title = 'Péronne: Combles',
        instance = 'V2_PERONNE_D3_COMBLES_1916',
        homeX = 7700,
        homeY = -9980,
        awayX = -7660,
        awayY = 12420,
        relief = {
            F1 = { { -5260, -4380 }, { 2420, -2780 }, { 8660, -5180 } },
            F2 = { { -5740, 4420 }, { 500, 8420 }, { 8180, 8420 } },
        },
    }
    -- At four stars keep the dated stock field whose northern command
    -- opens the next slice. Reserve centres follow the actual template
    -- banks, not the English labels embedded in the terrain regions.
    data.routes[16].sites[1] = 'chateauthierrya'
    data.sites.chateauthierrya = {
        title = 'Château-Thierry',
        instance = 'V2_CHATEAU_THIERRY_D0_APPROACH_1916',
        early = 'V2_CHATEAU_THIERRY_D0_APPROACH_1914',
        late = 'V2_CHATEAU_THIERRY_D0_APPROACH_1918',
        parent = 'FAR_20X22_MAP_03_000_GERMAN_1916',
        homeX = 1460,
        homeY = 10020,
        awayX = -2860,
        awayY = -11580,
        relief = {
            F1 = { { -9100, 6820 }, { 6740, 4420 } },
            F2 = { { -8140, -9180 }, { 6740, -5180 } },
        },
    }
    data.routes[20].sites[1] = 'metza'
    data.sites.metza = {
        title = 'Metz',
        instance = 'V2_METZ_D0_APPROACH_1916',
        early = 'V2_METZ_D0_APPROACH_1914',
        late = 'V2_METZ_D0_APPROACH_1918',
        parent = 'FAR_20X25_MAP_06_000_ALLIED_1916',
        homeX = -8620,
        homeY = -9980,
        awayX = -1420,
        awayY = 11620,
        relief = {
            F1 = { { -3340, -10780 }, { 6260, -5980 } },
            F2 = { { 8180, 6820 }, { -7660, 6020 } },
        },
    }
    data.routes[23].sites[1] = 'soissonsa'
    data.sites.soissonsa = {
        title = 'Soissons',
        instance = 'V2_SOISSONS_D0_APPROACH_1916',
        early = 'V2_SOISSONS_D0_APPROACH_1914',
        late = 'V2_SOISSONS_D0_APPROACH_1918',
        parent = 'FAR_20X25_MAP_03_V1_000_GERMAN_1916',
        homeX = 9620,
        homeY = 12420,
        awayX = -7180,
        awayY = -12380,
        relief = {
            -- Both north templates offer the same narrow shoulder. Two Basics would overlap.
            F1 = { { 8180, 3620 } },
            F2 = { { 6740, -8380 }, { 8660, -9980 } },
        },
    }
    data.routes[33].sites[1] = 'stenaya'
    data.sites.stenaya = {
        title = 'Stenay',
        instance = 'V2_STENAY_D0_APPROACH_1916',
        early = 'V2_STENAY_D0_APPROACH_1914',
        late = 'V2_STENAY_D0_APPROACH_1918',
        parent = 'FAR_22X25_MAP_01_000_ALLIED_1916',
        homeX = -2860,
        homeY = -13180,
        awayX = 2420,
        awayY = 13220,
        relief = {
            F1 = { { -9100, -9180 }, { 500, -5980 }, { 7700, -8380 } },
            F2 = { { -10540, 7620 }, { -1900, 6020 }, { 4820, 4420 } },
        },
    }
    data.routes[40].sites[1] = 'peronnea'
    data.sites.peronnea = {
        title = 'Péronne',
        instance = 'V2_PERONNE_D0_APPROACH_1916',
        early = 'V2_PERONNE_D0_APPROACH_1914',
        late = 'V2_PERONNE_D0_APPROACH_1918',
        parent = 'FAR_20X25_MAP_01_000_ALLIED_1916',
        homeX = 500,
        homeY = -13980,
        awayX = 5780,
        awayY = 12420,
        relief = {
            F1 = { { -6220, -10780 }, { -3820, -11580 } },
            F2 = { { -7660, 7620 }, { 2420, 5220 } },
        },
    }
    -- New first fields. F2 advances north from the valley or road approach.
    -- The source is a possible order, not a starting owner check. Hazebrouck
    -- must change hands before the Germans can attack from there.
    data.routes[14] = {
        source = 33,
        frame = 'wide',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 4,
        maximum = 2,
        year = 1916,
        sites = { 'saintemenehoulda', 'saintemenehouldb' },
    }
    data.sites.saintemenehoulda = {
        title = 'Sainte-Menehould: Cheppy',
        instance = 'V2_SAINTE_MENEHOULD_D0_CHEPPY_1916',
        homeX = 4340,
        homeY = 10020,
        awayX = -6700,
        awayY = -11580,
        relief = {
            F1 = { { -7660, 4420 }, { 6260, 3620 } },
            F2 = { { -6700, -3580 }, { 5780, -5180 } },
        },
    }
    data.sites.saintemenehouldb = {
        title = 'Sainte-Menehould: Vauquois',
        instance = 'V2_SAINTE_MENEHOULD_D1_VAUQUOIS_1916',
        homeX = -7180,
        homeY = 11620,
        awayX = 4340,
        awayY = -12380,
        relief = {
            F1 = { { 500, 3620 }, { 9620, 4420 } },
            F2 = { { -7660, -3580 }, { 9620, -3580 } },
        },
    }
    data.routes[24] = {
        source = 38,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 3,
        year = 1916,
        sites = { 'compiegnea', 'compiegneb', 'compiegnec' },
    }
    data.sites.compiegnea = {
        title = 'Compiègne: Dives',
        instance = 'V2_COMPIEGNE_D0_DIVES_THIESCOURT_1916',
        homeX = 7220,
        homeY = 11620,
        awayX = -5260,
        awayY = -12380,
        relief = {
            F1 = { { -8140, 3620 }, { -2860, 6020 }, { 4820, 4420 } },
            F2 = { { -6700, -3580 }, { 980, -3580 }, { 5300, -4380 } },
        },
    }
    data.sites.compiegneb = {
        title = 'Compiègne: Thiescourt',
        instance = 'V2_COMPIEGNE_D1_THIESCOURT_HEIGHTS_1916',
        homeX = -5260,
        homeY = 11620,
        awayX = 7220,
        awayY = -10780,
        relief = {
            F1 = { { -5260, 5220 }, { 4340, 3620 } },
            F2 = { { -4780, -3580 }, { 980, -3580 } },
        },
    }
    data.sites.compiegnec = {
        title = 'Compiègne: Ridge 171',
        instance = 'V2_COMPIEGNE_D2_THIESCOURT_CREST_1916',
        homeX = 7220,
        homeY = 11620,
        awayX = -5260,
        awayY = -10780,
        relief = {
            F1 = { { -7660, 4420 }, { -940, 6020 }, { 5300, 5220 } },
            F2 = { { -9580, -3580 }, { 980, -3580 }, { 4820, -3580 } },
        },
    }
    data.routes[37] = {
        source = 40,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 4,
        maximum = 3,
        year = 1916,
        sites = { 'villersbretonneuxa', 'villersbretonneuxb', 'villersbretonneuxc' },
    }
    data.sites.villersbretonneuxa = {
        title = 'Villers-Bretonneux: Sart',
        instance = 'V2_VILLERS_BRETONNEUX_D0_BOIS_DU_SART_1916',
        homeX = -4300,
        homeY = 11620,
        awayX = -1420,
        awayY = -12380,
        relief = {
            F1 = { { -8140, 6820 }, { -2380, 3620 }, { 9140, 6820 } },
            F2 = { { -6700, -3580 }, { 20, -3580 }, { 9620, -6780 } },
        },
    }
    data.sites.villersbretonneuxb = {
        title = 'Villers-Bretonneux: Bayonv.',
        instance = 'V2_VILLERS_BRETONNEUX_D1_BAYONVILLERS_1916',
        homeX = 6740,
        homeY = 10820,
        awayX = -4300,
        awayY = -10780,
        relief = {
            F1 = { { -4780, 4420 }, { 8180, 5220 } },
            F2 = { { -5740, -3580 }, { 4820, -3580 } },
        },
    }
    data.sites.villersbretonneuxc = {
        title = 'Villers-Bretonneux: Lamotte',
        instance = 'V2_VILLERS_BRETONNEUX_D2_LAMOTTE_EN_SANTERRE_1916',
        homeX = -8140,
        homeY = 11620,
        awayX = 6740,
        awayY = -11580,
        relief = {
            F1 = { { -8620, 4420 }, { -940, 6020 }, { 8180, 5220 } },
            F2 = { { -7660, -3580 }, { -1420, -5980 }, { 5300, -4380 } },
        },
    }
    data.routes[105] = {
        source = 57,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'labuissierea', 'labuissiereb' },
    }
    data.sites.labuissierea = {
        title = 'Labuissière: Loos',
        instance = 'V2_LABUISSIERE_D0_LOOS_EN_GOHELLE_1916',
        homeX = -7180,
        homeY = 11620,
        awayX = 2420,
        awayY = -12380,
        relief = {
            F1 = { { -5260, 3620 }, { 980, 6020 }, { 7220, 3620 } },
            F2 = { { -7660, -3580 }, { -940, -3580 }, { 7700, -3580 } },
        },
    }
    data.sites.labuissiereb = {
        title = 'Labuissière: Crassier',
        instance = 'V2_LABUISSIERE_D1_DOUBLE_CRASSIER_1916',
        homeX = 8660,
        homeY = 12420,
        awayX = -7180,
        awayY = -10780,
        relief = {
            F1 = { { -5740, 6020 }, { 2420, 3620 } },
            F2 = { { -4780, -3580 }, { 5780, -3580 } },
        },
    }
    -- German approach from Lille. On crossing the ridge the captured HQ
    -- changes army, but the firing banks still belong to their physical end.
    data.routes[57] = {
        source = 43,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 3,
        year = 1916,
        sites = { 'hazebroucka', 'hazebrouckb', 'hazebrouckc' },
    }
    data.sites.hazebroucka = {
        title = 'Hazebrouck: Wulvergem',
        instance = 'V2_HAZEBROUCK_D0_WULVERGEM_1916',
        homeX = -4300,
        homeY = 11620,
        awayX = 500,
        awayY = -12380,
        relief = {
            F1 = { { -7660, 4420 }, { -1420, 5220 }, { 8180, 3620 } },
            F2 = { { -8140, -5980 }, { 1460, -5980 }, { 5300, -4380 } },
        },
    }
    data.sites.hazebrouckb = {
        title = 'Hazebrouck: Kemmelberg',
        instance = 'V2_HAZEBROUCK_D1_KEMMELBERG_1916',
        homeX = -6220,
        homeY = 11620,
        awayX = -4300,
        awayY = -10780,
        relief = {
            F1 = { { -9580, 7620 }, { 5780, 7620 } },
            F2 = { { -5260, -5980 }, { 8660, -3580 } },
        },
    }
    data.sites.hazebrouckc = {
        title = 'Hazebrouck: Loker',
        instance = 'V2_HAZEBROUCK_D2_LOKER_1916',
        homeX = 3380,
        homeY = 11620,
        awayX = -6220,
        awayY = -10780,
        relief = {
            F1 = { { -7660, 4420 }, { 2420, 6820 } },
            F2 = { { -4780, -3580 }, { 3380, -5980 } },
        },
    }
    -- The French approach from Verdun uses the wider Longwy valley.
    data.routes[85] = {
        source = 19,
        frame = 'wide',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 4,
        maximum = 2,
        year = 1916,
        sites = { 'longwya', 'longwyb' },
    }
    data.sites.longwya = {
        title = 'Longwy: Beuveille',
        instance = 'V2_LONGWY_D0_BEUVEILLE_DONCOURT_1916',
        homeX = 500,
        homeY = -10780,
        awayX = -4300,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 5780, -3580 } },
            F2 = { { -8140, 3620 }, { 980, 4420 } },
        },
    }
    data.sites.longwyb = {
        title = 'Longwy: La Caure',
        instance = 'V2_LONGWY_D1_LA_CAURE_PRAUCOURT_1916',
        homeX = -4300,
        homeY = -10780,
        awayX = -9100,
        awayY = 13220,
        relief = {
            F1 = { { -8620, -3580 }, { -1900, -3580 } },
            F2 = { { -7660, 6020 }, { 4820, 4420 } },
        },
    }
    -- Attackers start in the south on these five approaches. Châlons
    -- and Vouziers face one another, each with its own line and two stars.
    data.routes[15] = {
        source = 62,
        frame = 'wide',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'chatillonsurmarnea', 'chatillonsurmarneb' },
    }
    data.sites.chatillonsurmarnea = {
        title = 'Châtillon-sur-Marne: Signal',
        instance = 'V2_CHATILLON_SUR_MARNE_D0_JONQUERY_1916',
        homeX = -3340,
        homeY = 11620,
        awayX = 1460,
        awayY = -12380,
        relief = {
            F1 = { { -7660, 4420 }, { 8660, 6020 } },
            F2 = { { -5740, -3580 }, { 4340, -2780 } },
        },
    }
    data.sites.chatillonsurmarneb = {
        title = 'Châtillon-sur-Marne: Hollow',
        instance = 'V2_CHATILLON_SUR_MARNE_D1_CUISLES_1916',
        homeX = 5780,
        homeY = 12420,
        awayX = -3340,
        awayY = -10780,
        relief = {
            F1 = { { -2380, 5220 }, { 8180, 3620 } },
            F2 = { { -5740, -3580 }, { 3860, -3580 } },
        },
    }
    data.routes[21] = {
        source = 104,
        frame = 'wide',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'vouziersa', 'vouziersb' },
    }
    data.sites.vouziersa = {
        title = 'Vouziers: Marvaux',
        instance = 'V2_VOUZIERS_D0_MARVAUX_1916',
        homeX = 500,
        homeY = -12380,
        awayX = -2380,
        awayY = 11620,
        relief = {
            F1 = { { -7180, -4380 }, { 5780, -3580 } },
            F2 = { { -6220, 3620 }, { 7700, 4420 } },
        },
    }
    data.sites.vouziersb = {
        title = 'Vouziers: Monthois',
        instance = 'V2_VOUZIERS_D1_MONTHOIS_1916',
        homeX = -2380,
        homeY = -10780,
        awayX = -460,
        awayY = 11620,
        relief = {
            F1 = { { -9580, -3580 }, { 6740, -3580 } },
            F2 = { { -7180, 3620 }, { 7220, 5220 } },
        },
    }
    data.routes[41] = {
        source = 43,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'arrasa', 'arrasb' },
    }
    data.sites.arrasa = {
        title = 'Arras: Vimy Ridge',
        instance = 'V2_ARRAS_D0_VIMY_RIDGE_1916',
        homeX = 1460,
        homeY = 11620,
        awayX = -460,
        awayY = -12380,
        relief = {
            F1 = { { -6220, 3620 }, { 5300, 3620 } },
            F2 = { { -9580, -3580 }, { 5780, -3580 } },
        },
    }
    data.sites.arrasb = {
        title = 'Arras: Béthune road',
        instance = 'V2_ARRAS_D1_BETHUNE_ROAD_1916',
        homeX = 3380,
        homeY = 13220,
        awayX = 1460,
        awayY = -10780,
        relief = {
            F1 = { { -6220, 3620 }, { 5300, 3620 } },
            F2 = { { -7660, -3580 }, { 6740, -3580 } },
        },
    }
    data.routes[43] = {
        source = 57,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'lillea', 'lilleb' },
    }
    data.sites.lillea = {
        title = 'Lille: Fauquissart',
        instance = 'V2_LILLE_D0_FAUQUISSART_1916',
        homeX = -3820,
        homeY = -13180,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -7660, -3580 }, { 4820, -3580 } },
            F2 = { { -6700, 4420 }, { 2420, 3620 } },
        },
    }
    data.sites.lilleb = {
        title = 'Lille: Fromelles',
        instance = 'V2_LILLE_D1_FROMELLES_1916',
        homeX = 1460,
        homeY = -10780,
        awayX = 5300,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 9620, -3580 } },
            F2 = { { -7180, 3620 }, { 8180, 3620 } },
        },
    }
    data.routes[104] = {
        source = 21,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'chalonsenchampagnea', 'chalonsenchampagneb' },
    }
    data.sites.chalonsenchampagnea = {
        title = 'Châlons-sur-Marne: Hurlus',
        instance = 'V2_CHALONS_EN_CHAMPAGNE_D0_PERTHES_1916',
        homeX = 3380,
        homeY = 11620,
        awayX = -7180,
        awayY = -12380,
        relief = {
            F1 = { { -7180, 3620 }, { 6740, 4420 } },
            F2 = { { -8140, -4380 }, { 3860, -3580 } },
        },
    }
    data.sites.chalonsenchampagneb = {
        title = 'Châlons-sur-Marne: Roman Rd',
        instance = 'V2_CHALONS_EN_CHAMPAGNE_D1_CHAUSSEE_1916',
        homeX = 4340,
        homeY = 13220,
        awayX = 3380,
        awayY = -10780,
        relief = {
            F1 = { { -5260, 5220 }, { 8180, 3620 } },
            F2 = { { -6700, -3580 }, { 5780, -3580 } },
        },
    }
    -- The captured post becomes the southern HQ. Only Bar-le-Duc faces a German advance.
    data.routes[38] = {
        source = 24,
        frame = 'wide',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'noyona', 'noyonb' },
    }
    data.sites.noyona = {
        title = 'Noyon: Pimprez',
        instance = 'V2_NOYON_D0_PIMPREZ_1916',
        homeX = 1460,
        homeY = -12380,
        awayX = -1420,
        awayY = 11620,
        relief = {
            F1 = { { -8620, -3580 }, { 8660, -3580 } },
            F2 = { { -4300, 5220 }, { 5300, 3620 } },
        },
    }
    data.sites.noyonb = {
        title = 'Noyon: Ourscamps',
        instance = 'V2_NOYON_D1_OURSCAMPS_1916',
        homeX = -1420,
        homeY = -10780,
        awayX = 4340,
        awayY = 11620,
        relief = {
            F1 = { { -8620, -3580 }, { 4820, -3580 } },
            F2 = { { -7180, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[61] = {
        source = 56,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'ghenta', 'ghentb' },
    }
    data.sites.ghenta = {
        title = 'Ghent: Aarsele',
        instance = 'V2_GHENT_D0_AARSELE_1916',
        homeX = -3340,
        homeY = -12380,
        awayX = 3380,
        awayY = 11620,
        relief = {
            F1 = { { -3820, -3580 }, { 5780, -3580 } },
            F2 = { { -6220, 3620 }, { 4340, 3620 } },
        },
    }
    data.sites.ghentb = {
        title = 'Ghent: Vinkt',
        instance = 'V2_GHENT_D1_VINKT_1916',
        homeX = 3380,
        homeY = -10780,
        awayX = -4300,
        awayY = 11620,
        relief = {
            F1 = { { -7660, -3580 }, { 6740, -3580 } },
            F2 = { { -5260, 3620 }, { 7220, 3620 } },
        },
    }
    data.routes[62] = {
        source = 15,
        frame = 'compact',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'rethela', 'rethelb' },
    }
    data.sites.rethela = {
        title = 'Rethel: Bergnicourt',
        instance = 'V2_RETHEL_D0_BERGNICOURT_1916',
        homeX = 3380,
        homeY = -10780,
        awayX = -4300,
        awayY = 10020,
        relief = {
            F1 = { { -8620, -3580 }, { 7700, -3580 } },
            F2 = { { -7180, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.rethelb = {
        title = 'Rethel: Garenne Saint-Loup',
        instance = 'V2_RETHEL_D1_GARENNE_ST_LOUP_1916',
        homeX = -4300,
        homeY = -9180,
        awayX = 4340,
        awayY = 11620,
        relief = {
            F1 = { { -9580, -3580 }, { 4820, -3580 } },
            F2 = { { -6220, 3620 }, { 7220, 3620 } },
        },
    }
    data.routes[88] = {
        source = 20,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 4,
        maximum = 2,
        year = 1916,
        sites = { 'barleduca', 'barleducb' },
    }
    data.sites.barleduca = {
        title = 'Bar-le-Duc: Belrain',
        instance = 'V2_BAR_LE_DUC_D0_BELRAIN_1916',
        homeX = 3380,
        homeY = 11620,
        awayX = -460,
        awayY = -12380,
        relief = {
            F1 = { { -1420, 3620 }, { 8180, 3620 } },
            F2 = { { -6700, -3580 }, { 8660, -3580 } },
        },
    }
    data.sites.barleducb = {
        title = 'Bar-le-Duc: Rumont',
        instance = 'V2_BAR_LE_DUC_D1_RUMONT_1916',
        homeX = -2860,
        homeY = 12420,
        awayX = 3380,
        awayY = -10780,
        relief = {
            F1 = { { -7180, 3620 }, { 6740, 4420 } },
            F2 = { { -4780, -3580 }, { 7700, -3580 } },
        },
    }
    data.routes[100] = {
        source = 13,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'morhangea', 'morhangeb' },
    }
    data.sites.morhangea = {
        title = 'Morhange: Burlioncourt',
        instance = 'V2_MORHANGE_D0_BURLIONCOURT_1916',
        homeX = 1460,
        homeY = -12380,
        awayX = -2380,
        awayY = 11620,
        relief = {
            F1 = { { -4780, -3580 }, { 3860, -3580 } },
            F2 = { { -7180, 3620 }, { 8180, 3620 } },
        },
    }
    data.sites.morhangeb = {
        title = 'Morhange: Petite Seille',
        instance = 'V2_MORHANGE_D1_HABOUDANGE_1916',
        homeX = -2380,
        homeY = -10780,
        awayX = 20,
        awayY = 12420,
        relief = {
            F1 = { { -5740, -3580 }, { 4820, -3580 } },
            F2 = { { -6220, 3620 }, { 5780, 4420 } },
        },
    }
    -- The captured post becomes the southern HQ. Only Montmirail faces a German advance.
    data.routes[29] = {
        source = 20,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 4,
        maximum = 2,
        year = 1916,
        sites = { 'stavolda', 'stavoldb' },
    }
    data.sites.stavolda = {
        title = 'Saint-Avold: Créhange',
        instance = 'V2_ST_AVOLD_D0_CREHANGE_1916',
        homeX = 1460,
        homeY = -12380,
        awayX = 3380,
        awayY = 11620,
        relief = {
            F1 = { { -8620, -3580 }, { 5300, -2780 } },
            F2 = { { -7660, 4420 }, { 5780, 4420 } },
        },
    }
    data.sites.stavoldb = {
        title = 'Saint-Avold: Faulquemont',
        instance = 'V2_ST_AVOLD_D1_FAULQUEMONT_1916',
        homeX = 3380,
        homeY = -10780,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -7660, -3580 }, { 4340, -4380 } },
            F2 = { { -5260, 3620 }, { 2420, 3620 } },
        },
    }
    data.routes[134] = {
        source = 16,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 4,
        maximum = 2,
        year = 1916,
        sites = { 'montmiraila', 'montmirailb' },
    }
    data.sites.montmiraila = {
        title = 'Montmirail: Artonges',
        instance = 'V2_MONTMIRAIL_D0_ARTONGES_1916',
        homeX = 2420,
        homeY = 11620,
        awayX = -4300,
        awayY = -12380,
        relief = {
            F1 = { { -6220, 3620 }, { 5300, 3620 } },
            F2 = { { -4780, -3580 }, { 3860, -3580 } },
        },
    }
    data.sites.montmirailb = {
        title = 'Montmirail: Rouge Fossé',
        instance = 'V2_MONTMIRAIL_D1_ROUGE_FOSSE_1916',
        homeX = -1420,
        homeY = 11620,
        awayX = 2420,
        awayY = -10780,
        relief = {
            F1 = { { -6220, 3620 }, { 7700, 4420 } },
            F2 = { { -7660, -3580 }, { 8180, -5980 } },
        },
    }
    data.routes[153] = {
        source = 110,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'strasbourga', 'strasbourgb' },
    }
    data.sites.strasbourga = {
        title = 'Strasbourg: Balbronn',
        instance = 'V2_STRASBOURG_D0_BALBRONN_1916',
        homeX = -3340,
        homeY = -12380,
        awayX = 3380,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 9620, -3580 } },
            F2 = { { -8140, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.strasbourgb = {
        title = 'Strasbourg: Scharrachberg',
        instance = 'V2_STRASBOURG_D1_IRMSTETT_1916',
        homeX = 3380,
        homeY = -10780,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -7660, -3580 }, { 3860, -3580 } },
            F2 = { { -6220, 3620 }, { 4340, 3620 } },
        },
    }
    data.routes[154] = {
        source = 155,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'freiburga', 'freiburgb' },
    }
    data.sites.freiburga = {
        title = 'Freiburg: Hardtle',
        instance = 'V2_FREIBURG_D0_HARDTLE_1916',
        homeX = -1420,
        homeY = -12380,
        awayX = 2420,
        awayY = 11620,
        relief = {
            F1 = { { -8620, -3580 }, { 2900, -3580 } },
            F2 = { { -3340, 3620 }, { 5300, 3620 } },
        },
    }
    data.sites.freiburgb = {
        title = 'Freiburg: Tuniberg',
        instance = 'V2_FREIBURG_D1_TUNIBERG_1916',
        homeX = 2420,
        homeY = -10780,
        awayX = -3340,
        awayY = 11620,
        relief = {
            F1 = { { -7660, -3580 }, { 8660, -3580 } },
            F2 = { { -8140, 3620 }, { 500, 5220 } },
        },
    }
    data.routes[39] = {
        source = 23,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 4,
        maximum = 2,
        year = 1916,
        sites = { 'laona', 'laonb' },
    }
    data.sites.laona = {
        title = 'Laon: Lierval',
        instance = 'V2_LAON_D0_LIERVAL_1916',
        homeX = 20,
        homeY = -13180,
        awayX = 2420,
        awayY = 11620,
        relief = {
            F1 = { { -3820, -3580 }, { 5300, -4380 } },
            F2 = { { -5260, 3620 }, { 3380, 3620 } },
        },
    }
    data.sites.laonb = {
        title = 'Laon: Nouvion',
        instance = 'V2_LAON_D1_NOUVION_1916',
        homeX = 2420,
        homeY = -10780,
        awayX = -2380,
        awayY = 13220,
        relief = {
            F1 = { { -5740, -3580 }, { 6740, -3580 } },
            F2 = { { -6700, 4420 }, { 1460, 5220 } },
        },
    }
    return data
end
