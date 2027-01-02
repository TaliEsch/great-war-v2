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
        frame = 'wide',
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
    data.routes[1] = {
        source = 26,
        frame = 'panoramic',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 4,
        maximum = 5,
        year = 1916,
        sites = { 'parisa', 'parisb', 'parisc', 'parisd', 'parise' },
    }
    data.sites.parisa = {
        title = 'Paris: Approaches',
        instance = 'V2_PARIS_D0_APPROACH_1916',
        early = 'V2_PARIS_D0_APPROACH_1914',
        late = 'V2_PARIS_D0_APPROACH_1918',
        parent = 'FAR_30X22_MAP_01_000_ALLIED_1916',
        homeX = -460,
        homeY = -10780,
        awayX = 980,
        awayY = 10820,
        relief = {
            F1 = { { -4300, -5980 }, { 4820, -5180 } },
            F2 = { { -4300, 5220 }, { 6260, 6820 } },
        },
    }
    data.sites.parisb = {
        title = 'Paris: Saclay ponds',
        instance = 'V2_PARIS_D1_SACLAY_1916',
        homeX = 8660,
        homeY = -11580,
        awayX = -460,
        awayY = 8420,
        relief = {
            F1 = { { -8620, -3580 }, { 11540, -3580 } },
            F2 = { { -5260, 3620 }, { 8180, 3620 } },
        },
    }
    data.sites.parisc = {
        title = 'Paris: Orsigny farm',
        instance = 'V2_PARIS_D2_ORSIGNY_1916',
        homeX = -5740,
        homeY = -9980,
        awayX = 8660,
        awayY = 7620,
        relief = {
            F1 = { { -10540, -3580 }, { 7700, -3580 } },
            F2 = { { -7180, 3620 }, { 13940, 3620 } },
        },
    }
    data.sites.parisd = {
        title = 'Paris: Villiers-le-Bâcle',
        instance = 'V2_PARIS_D3_VILLIERS_1916',
        homeX = 7700,
        homeY = -9980,
        awayX = -5740,
        awayY = 9220,
        relief = {
            F1 = { { -11500, -3580 }, { 1940, -5180 } },
            F2 = { { -11020, 3620 }, { 14900, 3620 } },
        },
    }
    data.sites.parise = {
        title = 'Paris: Courcelle-sur-Yvette',
        instance = 'V2_PARIS_D4_COURCELLE_1916',
        homeX = -6700,
        homeY = -9980,
        awayX = 7700,
        awayY = 9220,
        relief = {
            F1 = { { -11500, -3580 }, { 3860, -3580 } },
            F2 = { { -8140, 3620 }, { 12980, 3620 } },
        },
    }
    data.routes[2] = {
        source = 91,
        frame = 'compact',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 4,
        year = 1916,
        sites = { 'provinsa', 'provinsb', 'provinsc', 'provinsd' },
    }
    data.sites.provinsa = {
        title = 'Provins: Approaches',
        instance = 'V2_PROVINS_D0_APPROACH_1916',
        early = 'V2_PROVINS_D0_APPROACH_1914',
        late = 'V2_PROVINS_D0_APPROACH_1918',
        parent = 'FAR_20X22_MAP_05_000_ALLIED_1916',
        homeX = 7220,
        homeY = -10780,
        awayX = -6700,
        awayY = 10820,
        relief = {
            F1 = { { -5260, -5980 }, { 7220, -5980 } },
            F2 = { { -4780, 6020 }, { 7700, 6020 } },
        },
    }
    data.sites.provinsb = {
        title = 'Provins: Flaix woods',
        instance = 'V2_PROVINS_D1_FLAIX_1916',
        homeX = -5260,
        homeY = -10780,
        awayX = 7220,
        awayY = 8420,
        relief = {
            F1 = { { -9580, -3580 }, { 8180, -4380 } },
            F2 = { { -3340, 3620 }, { 500, 3620 } },
        },
    }
    data.sites.provinsc = {
        title = 'Provins: Traconne valley',
        instance = 'V2_PROVINS_D2_TRACONNE_1916',
        homeX = 6260,
        homeY = -10780,
        awayX = -5260,
        awayY = 8420,
        relief = {
            F1 = { { -3820, -3580 }, { 9620, -3580 } },
            F2 = { { -5740, 4420 }, { 9140, 3620 } },
        },
    }
    data.sites.provinsd = {
        title = 'Provins: Le Housset',
        instance = 'V2_PROVINS_D3_LE_HOUSSET_1916',
        homeX = -6220,
        homeY = -10780,
        awayX = 6260,
        awayY = 8420,
        relief = {
            F1 = { { -9580, -3580 }, { 20, -3580 } },
            F2 = { { -3340, 3620 }, { 4340, 3620 } },
        },
    }
    data.routes[3] = {
        source = 12,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 1,
        year = 1916,
        sites = { 'sensa' },
    }
    data.sites.sensa = {
        title = 'Sens: Saligny',
        instance = 'V2_SENS_D0_WOOD_1916',
        homeX = 1940,
        homeY = 12420,
        awayX = 20,
        awayY = -9980,
        relief = {
            F1 = { { -6220, 3620 }, { 6260, 3620 } },
            F2 = { { -8620, -3580 }, { 6740, -3580 } },
        },
    }
    data.routes[4] = {
        source = 12,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'chatillonsurseinea', 'chatillonsurseineb' },
    }
    data.sites.chatillonsurseinea = {
        title = 'Châtillon-sur-Seine: Bois',
        instance = 'V2_CHATILLON_SUR_SEINE_D0_HEIGHTS_1916',
        homeX = 20,
        homeY = 12420,
        awayX = -460,
        awayY = -12380,
        relief = {
            F1 = { { -6220, 3620 }, { 8180, 3620 } },
            F2 = { { -6700, -3580 }, { 3860, -3580 } },
        },
    }
    data.sites.chatillonsurseineb = {
        title = 'Châtillon-sur-Seine: Hill',
        instance = 'V2_CHATILLON_SUR_SEINE_D1_HEIGHTS_1916',
        homeX = -1420,
        homeY = 13220,
        awayX = 20,
        awayY = -9980,
        relief = {
            F1 = { { -9100, 3620 }, { 7220, 3620 } },
            F2 = { { -8620, -3580 }, { 5780, -3580 } },
        },
    }
    data.routes[8] = {
        source = 37,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 3,
        year = 1916,
        sites = { 'montdidiera', 'montdidierb', 'montdidierc' },
    }
    data.sites.montdidiera = {
        title = 'Montdidier: Guerbigny ford',
        instance = 'V2_MONTDIDIER_D0_GUERBIGNY_1916',
        homeX = -2380,
        homeY = 11620,
        awayX = -4300,
        awayY = -12380,
        relief = {
            F1 = { { -8140, 3620 }, { 8180, 3620 } },
            F2 = { { -2860, -3580 }, { 7700, -3580 } },
        },
    }
    data.sites.montdidierb = {
        title = 'Montdidier: Warsy bluffs',
        instance = 'V2_MONTDIDIER_D1_WARSY_1916',
        homeX = -4300,
        homeY = 11620,
        awayX = -2380,
        awayY = -10780,
        relief = {
            F1 = { { -7660, 4420 }, { 2420, 3620 } },
            F2 = { { -5740, -3580 }, { 5780, -5180 } },
        },
    }
    data.sites.montdidierc = {
        title = 'Montdidier: Santerre plateau',
        instance = 'V2_MONTDIDIER_D2_BECQUIGNY_1916',
        homeX = 3380,
        homeY = 11620,
        awayX = -4300,
        awayY = -10780,
        relief = {
            F1 = { { -5260, 3620 }, { 8180, 3620 } },
            F2 = { { -5740, -3580 }, { 2900, -5180 } },
        },
    }
    data.routes[9] = {
        source = 101,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 3,
        year = 1916,
        sites = { 'epinala', 'epinalb', 'epinalc' },
    }
    data.sites.epinala = {
        title = 'Épinal: Domfaing',
        instance = 'V2_EPINAL_D0_DOMFAING_1916',
        homeX = -1420,
        homeY = 11620,
        awayX = -4780,
        awayY = -11580,
        relief = {
            F1 = { { -7180, 3620 }, { 2900, 4420 }, { 8180, 3620 } },
            F2 = { { -6220, -4380 }, { -940, -5180 }, { 7700, -3580 } },
        },
    }
    data.sites.epinalb = {
        title = 'Épinal: Monplaisir',
        instance = 'V2_EPINAL_D1_MONPLAISIR_1916',
        homeX = 2420,
        homeY = 11620,
        awayX = -1420,
        awayY = -10780,
        relief = {
            F1 = { { -7660, 4420 }, { 1940, 7620 } },
            F2 = { { -5740, -3580 }, { 4820, -3580 } },
        },
    }
    data.sites.epinalc = {
        title = 'Épinal: Forêt de Faîte',
        instance = 'V2_EPINAL_D2_HAUTS_BOIS_1916',
        homeX = 9140,
        homeY = 11620,
        awayX = 2420,
        awayY = -10780,
        relief = {
            F1 = { { -6220, 5220 }, { -2380, 3620 }, { 7220, 3620 } },
            F2 = { { -5740, -3580 }, { -1420, -4380 }, { 6740, -3580 } },
        },
    }
    data.routes[10] = {
        source = 101,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'charmesa', 'charmesb' },
    }
    data.sites.charmesa = {
        title = 'Charmes: Vennezey',
        instance = 'V2_CHARMES_D0_CROSSROADS_1916',
        homeX = 500,
        homeY = 11620,
        awayX = -460,
        awayY = -12380,
        relief = {
            F1 = { { -6220, 3620 }, { 4820, 4420 } },
            F2 = { { -9580, -3580 }, { 6740, -3580 } },
        },
    }
    data.sites.charmesb = {
        title = 'Charmes: Saint-Boingt',
        instance = 'V2_CHARMES_D1_BANK_1916',
        homeX = 1460,
        homeY = 13220,
        awayX = 500,
        awayY = -10780,
        relief = {
            F1 = { { -3340, 3620 }, { 7220, 3620 } },
            F2 = { { -5740, -3580 }, { 7220, -4380 } },
        },
    }
    data.routes[11] = {
        source = 13,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'neufchateaua', 'neufchateaub' },
    }
    data.sites.neufchateaua = {
        title = 'Neufchâteau: Martigny',
        instance = 'V2_NEUFCHATEAU_D0_CROSSROADS_1916',
        homeX = 3380,
        homeY = 10020,
        awayX = -460,
        awayY = -13980,
        relief = {
            F1 = { { -8140, 3620 }, { 6260, 3620 } },
            F2 = { { -3820, -3580 }, { 5780, -3580 } },
        },
    }
    data.sites.neufchateaub = {
        title = 'Neufchâteau',
        instance = 'V2_NEUFCHATEAU_D1_CROSSROADS_1916',
        homeX = -1420,
        homeY = 11620,
        awayX = 3380,
        awayY = -12380,
        relief = {
            F1 = { { -7180, 3620 }, { 5300, 3620 } },
            F2 = { { -4780, -3580 }, { 3860, -3580 } },
        },
    }
    data.routes[12] = {
        source = 87,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'troyesa', 'troyesb' },
    }
    data.sites.troyesa = {
        title = 'Troyes',
        instance = 'V2_TROYES_D0_HEIGHTS_1916',
        homeX = 1460,
        homeY = 10020,
        awayX = -4780,
        awayY = -13180,
        relief = {
            F1 = { { -6220, 3620 }, { 6260, 3620 } },
            F2 = { { -7660, -3580 }, { 6740, -3580 } },
        },
    }
    data.sites.troyesb = {
        title = 'Troyes: Vailly',
        instance = 'V2_TROYES_D1_HEIGHTS_1916',
        homeX = 500,
        homeY = 11620,
        awayX = 1460,
        awayY = -12380,
        relief = {
            F1 = { { -5260, 3620 }, { 6260, 3620 } },
            F2 = { { -5740, -3580 }, { 6740, -3580 } },
        },
    }
    data.routes[13] = {
        source = 20,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 4,
        maximum = 2,
        year = 1916,
        sites = { 'nancya', 'nancyb' },
    }
    data.sites.nancya = {
        title = 'Nancy: Mazerulles',
        instance = 'V2_NANCY_D0_WOOD_1916',
        homeX = -460,
        homeY = 10020,
        awayX = -3340,
        awayY = -13980,
        relief = {
            F1 = { { -6220, 3620 }, { 2420, 3620 } },
            F2 = { { -6700, -3580 }, { 5780, -3580 } },
        },
    }
    data.sites.nancyb = {
        title = 'Nancy',
        instance = 'V2_NANCY_D1_HEIGHTS_1916',
        homeX = 20,
        homeY = 12420,
        awayX = -460,
        awayY = -12380,
        relief = {
            F1 = { { -7180, 3620 }, { 6260, 3620 } },
            F2 = { { -6700, -3580 }, { 2420, -4380 } },
        },
    }
    data.routes[17] = {
        source = 24,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 3,
        year = 1916,
        sites = { 'leplessisbellevillea', 'leplessisbellevilleb', 'leplessisbellevillec' },
    }
    data.sites.leplessisbellevillea = {
        title = 'Le Plessis-Belleville: Road',
        instance = 'V2_LE_PLESSIS_BELLEVILLE_D0_ROAD_1916',
        homeX = -3340,
        homeY = 10020,
        awayX = 500,
        awayY = -13980,
        relief = {
            F1 = { { -6220, 3620 }, { 3380, 3620 } },
            F2 = { { -5740, -3580 }, { 4820, -3580 } },
        },
    }
    data.sites.leplessisbellevilleb = {
        title = 'Le Plessis-Belleville: Hill',
        instance = 'V2_LE_PLESSIS_BELLEVILLE_D1_HEIGHTS_1916',
        homeX = 6260,
        homeY = 10020,
        awayX = -3340,
        awayY = -12380,
        relief = {
            F1 = { { -3820, 4420 }, { 8180, 3620 } },
            F2 = { { -5740, -3580 }, { 7700, -3580 } },
        },
    }
    data.sites.leplessisbellevillec = {
        title = 'Le Plessis-Belleville: Fork',
        instance = 'V2_LE_PLESSIS_BELLEVILLE_D2_ROAD_1916',
        homeX = 980,
        homeY = 10820,
        awayX = 6260,
        awayY = -12380,
        relief = {
            F1 = { { -7180, 3620 }, { 6740, 4420 } },
            F2 = { { -3820, -3580 }, { 5780, -3580 } },
        },
    }
    data.routes[18] = {
        source = 24,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 3,
        year = 1916,
        sites = { 'chantillya', 'chantillyb', 'chantillyc' },
    }
    data.sites.chantillya = {
        title = 'Chantilly: Huleux',
        instance = 'V2_CHANTILLY_D0_WOOD_1916',
        homeX = 500,
        homeY = 10020,
        awayX = 3380,
        awayY = -13980,
        relief = {
            F1 = { { -9100, 3620 }, { 5300, 3620 } },
            F2 = { { -5740, -3580 }, { 7700, -3580 } },
        },
    }
    data.sites.chantillyb = {
        title = 'Chantilly: Raray',
        instance = 'V2_CHANTILLY_D1_ROAD_1916',
        homeX = 1460,
        homeY = 10020,
        awayX = 500,
        awayY = -12380,
        relief = {
            F1 = { { -6220, 3620 }, { 8180, 3620 } },
            F2 = { { -7660, -3580 }, { 6740, -3580 } },
        },
    }
    data.sites.chantillyc = {
        title = 'Chantilly: Bray',
        instance = 'V2_CHANTILLY_D2_HEIGHTS_1916',
        homeX = 500,
        homeY = 11620,
        awayX = 1460,
        awayY = -12380,
        relief = {
            F1 = { { -3340, 3620 }, { 6260, 3620 } },
            F2 = { { -6700, -3580 }, { 5780, -3580 } },
        },
    }
    data.routes[22] = {
        source = 117,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 3,
        year = 1916,
        sites = { 'lesmureauxa', 'lesmureauxb', 'lesmureauxc' },
    }
    data.sites.lesmureauxa = {
        title = 'Les Mureaux: Alluets woods',
        instance = 'V2_LES_MUREAUX_D0_ALLUETS_1916',
        homeX = -2380,
        homeY = 11620,
        awayX = 5300,
        awayY = -12380,
        relief = {
            F1 = { { -2380, 5220 }, { 9140, 5220 } },
            F2 = { { -9580, -3580 }, { 6260, -5980 } },
        },
    }
    data.sites.lesmureauxb = {
        title = 'Les Mureaux: Bazemont',
        instance = 'V2_LES_MUREAUX_D1_BAZEMONT_1916',
        homeX = -5740,
        homeY = 10820,
        awayX = -2380,
        awayY = -10780,
        relief = {
            F1 = { { -6220, 3620 }, { 4820, 4420 } },
            F2 = { { -8620, -3580 }, { 9620, -3580 } },
        },
    }
    data.sites.lesmureauxc = {
        title = 'Les Mureaux: Mauldre',
        instance = 'V2_LES_MUREAUX_D2_AULNAY_1916',
        homeX = 6260,
        homeY = 11620,
        awayX = -5740,
        awayY = -11580,
        relief = {
            F1 = { { -7660, 4420 }, { 7220, 3620 } },
            F2 = { { -4780, -3580 }, { 4340, -4380 } },
        },
    }
    data.routes[25] = {
        source = 8,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'beauvaisa', 'beauvaisb' },
    }
    data.sites.beauvaisa = {
        title = 'Beauvais: Rémérangles',
        instance = 'V2_BEAUVAIS_D0_CROSSROADS_1916',
        homeX = 20,
        homeY = 10820,
        awayX = 1940,
        awayY = -13180,
        relief = {
            F1 = { { -6220, 3620 }, { 6260, 3620 } },
            F2 = { { -6700, -3580 }, { 5780, -3580 } },
        },
    }
    data.sites.beauvaisb = {
        title = 'Beauvais: Le Fay-St-Quentin',
        instance = 'V2_BEAUVAIS_D1_ROAD_1916',
        homeX = -2860,
        homeY = 12420,
        awayX = 20,
        awayY = -11580,
        relief = {
            F1 = { { -3340, 3620 }, { 3860, 4420 } },
            F2 = { { -6700, -3580 }, { 4820, -3580 } },
        },
    }
    data.routes[26] = {
        source = 18,
        frame = 'inset',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 4,
        year = 1916,
        sites = { 'montmorencya', 'montmorencyb', 'montmorencyc', 'montmorencyd' },
    }
    data.sites.montmorencya = {
        title = 'Montmorency: Approaches',
        instance = 'V2_MONTMORENCY_D0_APPROACH_1916',
        early = 'V2_MONTMORENCY_D0_APPROACH_1914',
        late = 'V2_MONTMORENCY_D0_APPROACH_1918',
        parent = 'FAR_20X22_MAP_04_000_ALLIED_1916',
        homeX = 9140,
        homeY = -10780,
        awayX = -8620,
        awayY = 10820,
        relief = {
            F1 = { { -4780, -6780 }, { 6260, -4380 } },
            F2 = { { -5740, 6020 }, { 7220, 5220 } },
        },
    }
    data.sites.montmorencyb = {
        title = 'Montmorency: Épinay',
        instance = 'V2_MONTMORENCY_D1_EPINAY_1916',
        homeX = -5740,
        homeY = -9980,
        awayX = 9140,
        awayY = 8420,
        relief = {
            F1 = { { -7660, -3580 }, { 5300, -4380 } },
            F2 = { { -7660, 4420 }, { 3860, 2820 } },
        },
    }
    data.sites.montmorencyc = {
        title = 'Montmorency: Villiers',
        instance = 'V2_MONTMORENCY_D2_VILLIERS_1916',
        homeX = 6260,
        homeY = -10780,
        awayX = -5740,
        awayY = 9220,
        relief = {
            F1 = { { -5740, -3580 }, { 5780, -3580 } },
            F2 = { { -2380, 3620 }, { 6260, 3620 } },
        },
    }
    data.sites.montmorencyd = {
        title = 'Montmorency: La Plaine',
        instance = 'V2_MONTMORENCY_D3_LA_PLAINE_1916',
        homeX = -7180,
        homeY = -10780,
        awayX = 6260,
        awayY = 8420,
        relief = {
            F1 = { { -7180, -4380 }, { 5780, -3580 } },
            F2 = { { -8140, 3620 }, { 5300, 3620 } },
        },
    }
    data.routes[27] = {
        source = 121,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'speyera', 'speyerb' },
    }
    data.sites.speyera = {
        title = 'Speyer: Gommersheim',
        instance = 'V2_SPEYER_D0_GOMMERSHEIM_1916',
        homeX = -3340,
        homeY = -12380,
        awayX = 5300,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 5780, -3580 } },
            F2 = { { -6220, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.speyerb = {
        title = 'Speyer: Eichig',
        instance = 'V2_SPEYER_D1_EICHIG_1916',
        homeX = 5300,
        homeY = -10780,
        awayX = -4300,
        awayY = 11620,
        relief = {
            F1 = { { -8620, -3580 }, { 2900, -3580 } },
            F2 = { { -6700, 4420 }, { 6260, 3620 } },
        },
    }
    data.routes[28] = {
        source = 100,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 3,
        year = 1916,
        sites = { 'sarrewerdena', 'sarrewerdenb', 'sarrewerdenc' },
    }
    data.sites.sarrewerdena = {
        title = 'Sarrewerden: Canal bridge',
        instance = 'V2_SARREWERDEN_D0_VIBERSVILLER_1916',
        homeX = -7180,
        homeY = -12380,
        awayX = -2380,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 1940, -6780 } },
            F2 = { { -7180, 3620 }, { 3380, 3620 } },
        },
    }
    data.sites.sarrewerdenb = {
        title = 'Sarrewerden: Naubach',
        instance = 'V2_SARREWERDEN_D1_NASSAU_1916',
        homeX = -2380,
        homeY = -10780,
        awayX = -6220,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 3860, -5180 } },
            F2 = { { -4300, 3620 }, { 980, 4420 } },
        },
    }
    data.sites.sarrewerdenc = {
        title = 'Sarrewerden: Bonnefontaine',
        instance = 'V2_SARREWERDEN_D2_BONNEFONTAINE_1916',
        homeX = -6220,
        homeY = -10780,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -2860, -3580 }, { 5780, -3580 } },
            F2 = { { -8140, 3620 }, { 4340, 3620 } },
        },
    }
    data.routes[30] = {
        source = 60,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'birkenfelda', 'birkenfeldb' },
    }
    data.sites.birkenfelda = {
        title = 'Birkenfeld: Homrich',
        instance = 'V2_BIRKENFELD_D0_HOMRICH_1916',
        homeX = -2860,
        homeY = -13180,
        awayX = 1940,
        awayY = 12420,
        relief = {
            F1 = { { -8620, -3580 }, { 1940, -3580 } },
            F2 = { { -4300, 3620 }, { 8180, 5220 } },
        },
    }
    data.sites.birkenfeldb = {
        title = 'Birkenfeld: Dambach',
        instance = 'V2_BIRKENFELD_D1_DAMBACH_1916',
        homeX = 1940,
        homeY = -9980,
        awayX = -3340,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 2900, -3580 } },
            F2 = { { -7180, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[31] = {
        source = 115,
        frame = 'broad',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 5,
        year = 1916,
        sites = { 'kreuznacha', 'kreuznachb', 'kreuznachc', 'kreuznachd', 'kreuznache' },
    }
    data.sites.kreuznacha = {
        title = 'Kreuznach: Approaches',
        instance = 'V2_KREUZNACH_D0_APPROACH_1916',
        early = 'V2_KREUZNACH_D0_APPROACH_1914',
        late = 'V2_KREUZNACH_D0_APPROACH_1918',
        parent = 'FAR_25X22_MAP_01_000_ALLIED_1916',
        homeX = -460,
        homeY = -10780,
        awayX = 20,
        awayY = 10820,
        relief = {
            F1 = { { -6700, -6780 }, { 4820, -5180 } },
            F2 = { { -7180, 5220 }, { 4820, 6020 } },
        },
    }
    data.sites.kreuznachb = {
        title = 'Kreuznach: Botzbach heights',
        instance = 'V2_KREUZNACH_D1_BOTZBACH_1916',
        homeX = 20,
        homeY = -8380,
        awayX = -9580,
        awayY = 10820,
        relief = {
            F1 = { { -9580, -3580 }, { 4820, -3580 } },
            F2 = { { -5260, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.kreuznachc = {
        title = 'Kreuznach: Ravine fork',
        instance = 'V2_KREUZNACH_D2_BERGWEG_1916',
        homeX = -9580,
        homeY = -8380,
        awayX = 7220,
        awayY = 10020,
        relief = {
            F1 = { { -6700, -3580 }, { 7700, -3580 } },
            F2 = { { -1420, 3620 }, { 5300, 3620 } },
        },
    }
    data.sites.kreuznachd = {
        title = 'Kreuznach: Mill hollow',
        instance = 'V2_KREUZNACH_D3_MUEHLGRUND_1916',
        homeX = 7220,
        homeY = -9180,
        awayX = -5260,
        awayY = 10020,
        relief = {
            F1 = { { -8620, -3580 }, { 7700, -3580 } },
            F2 = { { -8140, 3620 }, { 5300, 3620 } },
        },
    }
    data.sites.kreuznache = {
        title = 'Kreuznach: Sponheim',
        instance = 'V2_KREUZNACH_D4_SPONHEIM_1916',
        homeX = -5260,
        homeY = -9180,
        awayX = 7700,
        awayY = 10820,
        relief = {
            F1 = { { -10540, -3580 }, { 2900, -3580 } },
            F2 = { { -8140, 3620 }, { 10100, 3620 } },
        },
    }
    data.routes[34] = {
        source = 37,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 3,
        year = 1916,
        sites = { 'amiensa', 'amiensb', 'amiensc' },
    }
    data.sites.amiensa = {
        title = 'Amiens: Baizieux',
        instance = 'V2_AMIENS_D0_ROAD_1916',
        homeX = 500,
        homeY = 10020,
        awayX = -1420,
        awayY = -13980,
        relief = {
            F1 = { { -6220, 3620 }, { 6260, 3620 } },
            F2 = { { -5740, -3580 }, { 5780, -3580 } },
        },
    }
    data.sites.amiensb = {
        title = 'Amiens: Bavelincourt',
        instance = 'V2_AMIENS_D1_WOOD_1916',
        homeX = 20,
        homeY = 10820,
        awayX = 500,
        awayY = -12380,
        relief = {
            F1 = { { -7180, 3620 }, { 9140, 3620 } },
            F2 = { { -5740, -3580 }, { 5780, -3580 } },
        },
    }
    data.sites.amiensc = {
        title = 'Amiens: Montigny',
        instance = 'V2_AMIENS_D2_CROSSROADS_1916',
        homeX = -940,
        homeY = 12420,
        awayX = 20,
        awayY = -11580,
        relief = {
            F1 = { { -9100, 3620 }, { 7220, 3620 } },
            F2 = { { -4780, -3580 }, { 6740, -3580 } },
        },
    }
    data.routes[35] = {
        source = 34,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'abbevillea', 'abbevilleb' },
    }
    data.sites.abbevillea = {
        title = 'Abbeville: Domqueur',
        instance = 'V2_ABBEVILLE_D0_DOMQUEUR_1916',
        homeX = 5300,
        homeY = 11620,
        awayX = -3340,
        awayY = -12380,
        relief = {
            F1 = { { -7180, 3620 }, { 5300, 3620 } },
            F2 = { { -5740, -3580 }, { 6740, -3580 } },
        },
    }
    data.sites.abbevilleb = {
        title = 'Abbeville: Maison-Roland',
        instance = 'V2_ABBEVILLE_D1_MAISON_ROLAND_1916',
        homeX = -4300,
        homeY = 11620,
        awayX = 5300,
        awayY = -10780,
        relief = {
            F1 = { { -6220, 3620 }, { 6260, 3620 } },
            F2 = { { -6700, -3580 }, { 5780, -3580 } },
        },
    }
    data.routes[36] = {
        source = 105,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'montreuila', 'montreuilb' },
    }
    data.sites.montreuila = {
        title = 'Montreuil: Embrienne',
        instance = 'V2_MONTREUIL_D0_BOUBERS_1916',
        homeX = 3380,
        homeY = 11620,
        awayX = -4300,
        awayY = -10780,
        relief = {
            F1 = { { -5740, 4420 }, { 7220, 3620 } },
            F2 = { { -4300, -4380 }, { 7700, -3580 } },
        },
    }
    data.sites.montreuilb = {
        title = 'Montreuil: Windmill height',
        instance = 'V2_MONTREUIL_D1_SAINTDENOEUX_1916',
        homeX = -2380,
        homeY = 11620,
        awayX = 3380,
        awayY = -10780,
        relief = {
            F1 = { { -5260, 3620 }, { 5300, 3620 } },
            F2 = { { -7660, -3580 }, { 6740, -3580 } },
        },
    }
    data.routes[42] = {
        source = 38,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'guisea', 'guiseb' },
    }
    data.sites.guisea = {
        title = 'Guise: Lucy',
        instance = 'V2_GUISE_D0_BANK_1916',
        homeX = -2860,
        homeY = -11580,
        awayX = 1940,
        awayY = 12420,
        relief = {
            F1 = { { -7180, -4380 }, { 4820, -3580 } },
            F2 = { { -7180, 3620 }, { 5300, 3620 } },
        },
    }
    data.sites.guiseb = {
        title = 'Guise',
        instance = 'V2_GUISE_D1_ROAD_1916',
        homeX = 1940,
        homeY = -9980,
        awayX = -1420,
        awayY = 13220,
        relief = {
            F1 = { { -6700, -3580 }, { 8660, -3580 } },
            F2 = { { -6220, 3620 }, { 7220, 3620 } },
        },
    }
    data.routes[44] = {
        source = 40,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 4,
        maximum = 3,
        year = 1916,
        sites = { 'moubeugea', 'moubeugeb', 'moubeugec' },
    }
    data.sites.moubeugea = {
        title = 'Maubeuge: Forest',
        instance = 'V2_MOUBEUGE_D0_RIDES_1916',
        homeX = -940,
        homeY = -13180,
        awayX = -1900,
        awayY = 10820,
        relief = {
            F1 = { { -7660, -3580 }, { 6740, -3580 } },
            F2 = { { -6220, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.moubeugeb = {
        title = 'Maubeuge: Crossroads',
        instance = 'V2_MOUBEUGE_D1_CROSSROADS_1916',
        homeX = -1900,
        homeY = -11580,
        awayX = 2420,
        awayY = 11620,
        relief = {
            F1 = { { -9580, -3580 }, { 3860, -3580 } },
            F2 = { { -5260, 3620 }, { 6260, 3620 } },
        },
    }
    data.sites.moubeugec = {
        title = 'Maubeuge: La Porquerie',
        instance = 'V2_MOUBEUGE_D2_WOOD_1916',
        homeX = 2420,
        homeY = -10780,
        awayX = -2380,
        awayY = 13220,
        relief = {
            F1 = { { -5740, -3580 }, { 7700, -3580 } },
            F2 = { { -5260, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[45] = {
        source = 39,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'vervinsa', 'vervinsb' },
    }
    data.sites.vervinsa = {
        title = 'Vervins: Serre crossings',
        instance = 'V2_VERVINS_D0_RICHEMONT_1916',
        homeX = -3340,
        homeY = -12380,
        awayX = -5260,
        awayY = 11620,
        relief = {
            F1 = { { -9580, -3580 }, { 5780, -3580 } },
            F2 = { { -4300, 3620 }, { 3380, 5220 } },
        },
    }
    data.sites.vervinsb = {
        title = 'Vervins: Thiérache spurs',
        instance = 'V2_VERVINS_D1_CILLY_1916',
        homeX = -5260,
        homeY = -10780,
        awayX = 2420,
        awayY = 11620,
        relief = {
            F1 = { { -1900, -3580 }, { 5780, -3580 } },
            F2 = { { -5260, 3620 }, { 9140, 3620 } },
        },
    }
    data.routes[46] = {
        source = 42,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 3,
        year = 1916,
        sites = { 'florennesa', 'florennesb', 'florennesc' },
    }
    data.sites.florennesa = {
        title = 'Florennes: Villers',
        instance = 'V2_FLORENNES_D0_VILLERS_1916',
        homeX = 5300,
        homeY = -12380,
        awayX = 2420,
        awayY = 11620,
        relief = {
            F1 = { { -6700, -3580 }, { 3860, -3580 } },
            F2 = { { -6700, 4420 }, { 1940, 4420 } },
        },
    }
    data.sites.florennesb = {
        title = 'Florennes: Jamiolle',
        instance = 'V2_FLORENNES_D1_JAMIOLLE_1916',
        homeX = 2420,
        homeY = -10780,
        awayX = -2380,
        awayY = 11620,
        relief = {
            F1 = { { -7660, -3580 }, { 7700, -3580 } },
            F2 = { { -5260, 3620 }, { 8660, 4420 } },
        },
    }
    data.sites.florennesc = {
        title = 'Florennes: Jamagne',
        instance = 'V2_FLORENNES_D2_JAMAGNE_1916',
        homeX = -2380,
        homeY = -10780,
        awayX = 3380,
        awayY = 11620,
        relief = {
            F1 = { { -4780, -3580 }, { 7220, -4380 } },
            F2 = { { -7180, 3620 }, { 6740, 4420 } },
        },
    }
    data.routes[47] = {
        source = 46,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 3,
        year = 1916,
        sites = { 'dinanta', 'dinantb', 'dinantc' },
    }
    data.sites.dinanta = {
        title = 'Dinant: Gerin',
        instance = 'V2_DINANT_D0_GERIN_1916',
        homeX = -5260,
        homeY = -12380,
        awayX = -2380,
        awayY = 11620,
        relief = {
            F1 = { { -4780, -3580 }, { 5780, -3580 } },
            F2 = { { -4300, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.dinantb = {
        title = 'Dinant: Onhaye',
        instance = 'V2_DINANT_D1_ONHAYE_1916',
        homeX = -2380,
        homeY = -10780,
        awayX = 4340,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 5780, -3580 } },
            F2 = { { -7180, 5220 }, { 6260, 3620 } },
        },
    }
    data.sites.dinantc = {
        title = 'Dinant: Melin',
        instance = 'V2_DINANT_D2_MELIN_1916',
        homeX = 4340,
        homeY = -10780,
        awayX = -4300,
        awayY = 11620,
        relief = {
            F1 = { { -8140, -4380 }, { 7700, -3580 } },
            F2 = { { -8140, 3620 }, { 5300, 3620 } },
        },
    }
    data.routes[48] = {
        source = 33,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 4,
        maximum = 3,
        year = 1916,
        sites = { 'sedana', 'sedanb', 'sedanc' },
    }
    data.sites.sedana = {
        title = 'Sedan: Crossroads',
        instance = 'V2_SEDAN_D0_CROSSROADS_1916',
        homeX = 2420,
        homeY = -12380,
        awayX = -940,
        awayY = 10820,
        relief = {
            F1 = { { -4780, -3580 }, { 6740, -3580 } },
            F2 = { { -7180, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.sedanb = {
        title = 'Sedan: Villers',
        instance = 'V2_SEDAN_D1_WOOD_1916',
        homeX = -940,
        homeY = -11580,
        awayX = -1420,
        awayY = 11620,
        relief = {
            F1 = { { -6700, -3580 }, { 6740, -3580 } },
            F2 = { { -4300, 3620 }, { 8180, 3620 } },
        },
    }
    data.sites.sedanc = {
        title = 'Sedan: Le Lavoir',
        instance = 'V2_SEDAN_D2_ROAD_1916',
        homeX = -1420,
        homeY = -10780,
        awayX = -7180,
        awayY = 13220,
        relief = {
            F1 = { { -6700, -3580 }, { 7700, -3580 } },
            F2 = { { -3340, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[49] = {
        source = 85,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'bastognea', 'bastogneb' },
    }
    data.sites.bastognea = {
        title = 'Bastogne: Losange',
        instance = 'V2_BASTOGNE_D0_LOSANGE_1916',
        homeX = -2380,
        homeY = -12380,
        awayX = -2380,
        awayY = 11620,
        relief = {
            F1 = { { -4780, -3580 }, { 6260, -4380 } },
            F2 = { { -6220, 3620 }, { 2420, 3620 } },
        },
    }
    data.sites.bastogneb = {
        title = 'Bastogne: Lutrebois',
        instance = 'V2_BASTOGNE_D1_LUTREBOIS_1916',
        homeX = -2380,
        homeY = -10780,
        awayX = 500,
        awayY = 11620,
        relief = {
            F1 = { { -8140, -4380 }, { 1940, -3580 } },
            F2 = { { -8620, 4420 }, { 6260, 5220 } },
        },
    }
    data.routes[50] = {
        source = 85,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 5,
        year = 1916,
        sites = { 'luxembourga', 'luxembourgb', 'luxembourgc', 'luxembourgd', 'luxembourge' },
    }
    data.sites.luxembourga = {
        title = 'Luxembourg: Approaches',
        instance = 'V2_LUXEMBOURG_D0_APPROACH_1916',
        early = 'V2_LUXEMBOURG_D0_APPROACH_1914',
        late = 'V2_LUXEMBOURG_D0_APPROACH_1918',
        parent = 'FAR_20X25_MAP_05_000_ALLIED_1916',
        homeX = -8620,
        homeY = -11580,
        awayX = -8140,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -8380 }, { 4820, -3580 } },
            F2 = { { -5260, 5220 }, { 5780, 4420 } },
        },
    }
    data.sites.luxembourgb = {
        title = 'Luxembourg: Goeblange',
        instance = 'V2_LUXEMBOURG_D1_GOEBLANGE_1916',
        homeX = -8140,
        homeY = -10780,
        awayX = 3380,
        awayY = 11620,
        relief = {
            F1 = { { -3820, -3580 }, { 3380, -4380 } },
            F2 = { { -8140, 3620 }, { 7700, 4420 } },
        },
    }
    data.sites.luxembourgc = {
        title = 'Luxembourg: Härebësch',
        instance = 'V2_LUXEMBOURG_D2_HAEREBESCH_1916',
        homeX = 3380,
        homeY = -10780,
        awayX = -5260,
        awayY = 11620,
        relief = {
            F1 = { { -7180, -4380 }, { 9620, -5180 } },
            F2 = { { -9100, 5220 }, { 4340, 3620 } },
        },
    }
    data.sites.luxembourgd = {
        title = 'Luxembourg: Roodt-sur-Eisch',
        instance = 'V2_LUXEMBOURG_D3_ROODT_1916',
        homeX = -5260,
        homeY = -10780,
        awayX = 5300,
        awayY = 11620,
        relief = {
            F1 = { { -460, -4380 }, { 8180, -4380 } },
            F2 = { { -5260, 3620 }, { 8180, 3620 } },
        },
    }
    data.sites.luxembourge = {
        title = 'Luxembourg: Tuntange',
        instance = 'V2_LUXEMBOURG_D4_TUNTANGE_1916',
        homeX = 5300,
        homeY = -10780,
        awayX = -3340,
        awayY = 11620,
        relief = {
            F1 = { { -7660, -3580 }, { 5780, -3580 } },
            F2 = { { -5740, 6020 }, { 9140, 3620 } },
        },
    }
    data.routes[51] = {
        source = 50,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 5,
        maximum = 2,
        year = 1916,
        sites = { 'diekricha', 'diekrichb' },
    }
    data.sites.diekricha = {
        title = 'Diekirch: Oberfeulen',
        instance = 'V2_DIEKRICH_D0_OBERFEULEN_1916',
        homeX = -5740,
        homeY = -13180,
        awayX = 20,
        awayY = 10820,
        relief = {
            F1 = { { -9580, -3580 }, { 7700, -3580 } },
            F2 = { { -8140, 3620 }, { 3380, 3620 } },
        },
    }
    data.sites.diekrichb = {
        title = 'Diekirch: Niederfeulen',
        instance = 'V2_DIEKRICH_D1_NIEDERFEULEN_1916',
        homeX = 20,
        homeY = -11580,
        awayX = -5260,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 9140, -4380 } },
            F2 = { { -4300, 3620 }, { 5300, 3620 } },
        },
    }
    data.routes[52] = {
        source = 47,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'huya', 'huyb' },
    }
    data.sites.huya = {
        title = 'Huy',
        instance = 'V2_HUY_D0_ROAD_1916',
        homeX = 980,
        homeY = -13180,
        awayX = -940,
        awayY = 10820,
        relief = {
            F1 = { { -5740, -3580 }, { 5780, -3580 } },
            F2 = { { -7180, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.huyb = {
        title = 'Huy: Bel-Air',
        instance = 'V2_HUY_D1_BANK_1916',
        homeX = -940,
        homeY = -11580,
        awayX = 9140,
        awayY = 10020,
        relief = {
            F1 = { { -6700, -3580 }, { 5780, -3580 } },
            F2 = { { -9580, 4420 }, { 6260, 3620 } },
        },
    }
    data.routes[53] = {
        source = 44,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'charleroia', 'charleroib' },
    }
    data.sites.charleroia = {
        title = 'Charleroi: Laubac valley',
        instance = 'V2_CHARLEROI_D0_LAUBAC_1916',
        homeX = -1900,
        homeY = -13180,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -6700, -3580 }, { 8660, -3580 } },
            F2 = { { -5740, 4420 }, { 5300, 5220 } },
        },
    }
    data.sites.charleroib = {
        title = 'Charleroi: Sambre gorge',
        instance = 'V2_CHARLEROI_D1_SAMBRE_1916',
        homeX = 1460,
        homeY = -10780,
        awayX = 7220,
        awayY = 11620,
        relief = {
            F1 = { { -4300, -4380 }, { 980, -3580 } },
            F2 = { { -2860, 6020 }, { 8180, 3620 } },
        },
    }
    data.routes[54] = {
        source = 55,
        frame = 'narrow',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 5,
        year = 1916,
        sites = { 'brusselsa', 'brusselsb', 'brusselsc', 'brusselsd', 'brusselse' },
    }
    data.sites.brusselsa = {
        title = 'Brussels: Approaches',
        instance = 'V2_BRUSSELS_D0_APPROACH_1916',
        early = 'V2_BRUSSELS_D0_APPROACH_1914',
        late = 'V2_BRUSSELS_D0_APPROACH_1918',
        parent = 'FAR_20X25_MAP_04_000_ALLIED_1916',
        homeX = 8180,
        homeY = -12380,
        awayX = 7700,
        awayY = 12420,
        relief = {
            F1 = { { -7660, -6780 }, { 5300, -5980 } },
            F2 = { { -5740, 6020 }, { 6740, 7620 } },
        },
    }
    data.sites.brusselsb = {
        title = 'Brussels: Neigem',
        instance = 'V2_BRUSSELS_D1_NEIGEM_1916',
        homeX = 7700,
        homeY = -9980,
        awayX = -8620,
        awayY = 12420,
        relief = {
            F1 = { { -7660, -3580 }, { 980, -3580 } },
            F2 = { { -6220, 3620 }, { 5300, 3620 } },
        },
    }
    data.sites.brusselsc = {
        title = 'Brussels: Woestijn',
        instance = 'V2_BRUSSELS_D2_WOESTIJN_1916',
        homeX = -8620,
        homeY = -9980,
        awayX = 4820,
        awayY = 12420,
        relief = {
            F1 = { { -2860, -3580 }, { 6740, -3580 } },
            F2 = { { -7180, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.brusselsd = {
        title = 'Brussels: Lombeek',
        instance = 'V2_BRUSSELS_D3_LOMBEEK_1916',
        homeX = 4820,
        homeY = -9980,
        awayX = -6700,
        awayY = 12420,
        relief = {
            F1 = { { -8620, -3580 }, { 3860, -3580 } },
            F2 = { { -5260, 3620 }, { 6260, 3620 } },
        },
    }
    data.sites.brusselse = {
        title = 'Brussels: Eizeringen',
        instance = 'V2_BRUSSELS_D4_EIZERINGEN_1916',
        homeX = -6700,
        homeY = -9980,
        awayX = 4820,
        awayY = 12420,
        relief = {
            F1 = { { -7660, -3580 }, { 3860, -3580 } },
            F2 = { { -6220, 3620 }, { 5300, 3620 } },
        },
    }
    data.routes[55] = {
        source = 43,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'oudenaardea', 'oudenaardeb' },
    }
    data.sites.oudenaardea = {
        title = 'Oudenaarde: Anzegem',
        instance = 'V2_OUDENAARDE_D0_CROSSROADS_1916',
        homeX = 4340,
        homeY = -12380,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -8620, -3580 }, { 7700, -3580 } },
            F2 = { { -6220, 3620 }, { 8180, 3620 } },
        },
    }
    data.sites.oudenaardeb = {
        title = 'Oudenaarde: Gijzelbrechtegem',
        instance = 'V2_OUDENAARDE_D1_LANES_1916',
        homeX = 1460,
        homeY = -10780,
        awayX = 3380,
        awayY = 13220,
        relief = {
            F1 = { { -5740, -3580 }, { 6740, -3580 } },
            F2 = { { -6220, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[56] = {
        source = 57,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 3,
        year = 1916,
        sites = { 'ypresa', 'ypresb', 'ypresc' },
    }
    data.sites.ypresa = {
        title = 'Ypres: Pottegems Goed',
        instance = 'V2_YPRES_D0_POTTEGEMS_GOED_1916',
        homeX = -7180,
        homeY = 11620,
        awayX = -1420,
        awayY = -12380,
        relief = {
            F1 = { { -7180, 6820 }, { 7220, 6820 } },
            F2 = { { -460, -2780 }, { 8660, -5180 } },
        },
    }
    data.sites.ypresb = {
        title = 'Ypres: Passchendaele',
        instance = 'V2_YPRES_D1_PASSCHENDAELE_1916',
        homeX = 2420,
        homeY = 11620,
        awayX = -7180,
        awayY = -10780,
        relief = {
            F1 = { { -8620, 6020 }, { -1900, 7620 }, { 8660, 9220 } },
            F2 = { { -9580, -3580 }, { 1940, -3580 }, { 7700, -3580 } },
        },
    }
    data.sites.ypresc = {
        title = 'Ypres: Zonnebeke',
        instance = 'V2_YPRES_D2_GRAVENSTAFEL_ZONNEBEKE_1916',
        homeX = 5300,
        homeY = 11620,
        awayX = 2420,
        awayY = -10780,
        relief = {
            F1 = { { -6700, 6020 }, { 1940, 7620 } },
            F2 = { { -6700, -3580 }, { 3860, -5180 } },
        },
    }
    data.routes[58] = {
        source = 57,
        frame = 'compact',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 4,
        year = 1916,
        sites = { 'calaisa', 'calaisb', 'calaisc', 'calaisd' },
    }
    data.sites.calaisa = {
        title = 'Calais: Approaches',
        instance = 'V2_CALAIS_D0_APPROACH_1916',
        early = 'V2_CALAIS_D0_APPROACH_1914',
        late = 'V2_CALAIS_D0_APPROACH_1918',
        parent = 'FAR_20X22_MAP_06_000_ALLIED_1916',
        homeX = 3380,
        homeY = -10780,
        awayX = -4300,
        awayY = 11620,
        relief = {
            F1 = { { -7180, -4380 }, { 6260, -5980 } },
            F2 = { { -5740, 6020 }, { 6260, 5220 } },
        },
    }
    data.sites.calaisb = {
        title = 'Calais: Bonningues',
        instance = 'V2_CALAIS_D1_BONNINGUES_1916',
        homeX = -7180,
        homeY = -10780,
        awayX = 3380,
        awayY = 8420,
        relief = {
            F1 = { { -8140, -4380 }, { 6260, -4380 } },
            F2 = { { -3820, 2820 }, { 5780, 2820 } },
        },
    }
    data.sites.calaisc = {
        title = 'Calais: Val road',
        instance = 'V2_CALAIS_D2_LE_VAL_1916',
        homeX = 5300,
        homeY = -10780,
        awayX = -7180,
        awayY = 8420,
        relief = {
            F1 = { { -9100, -5980 }, { 7220, -4380 } },
            F2 = { { 20, 4420 }, { 4340, 3620 } },
        },
    }
    data.sites.calaisd = {
        title = 'Calais: Licques',
        instance = 'V2_CALAIS_D3_LICQUES_1916',
        homeX = -6220,
        homeY = -10780,
        awayX = 5300,
        awayY = 8420,
        relief = {
            F1 = { { -7180, -4380 }, { 8180, -4380 } },
            F2 = { { -5260, 3620 }, { 8180, 3620 } },
        },
    }
    data.routes[59] = {
        source = 57,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 3,
        year = 1916,
        sites = { 'dunkirka', 'dunkirkb', 'dunkirkc' },
    }
    data.sites.dunkirka = {
        title = 'Dunkirk: Pervijze',
        instance = 'V2_DUNKIRK_D0_PERVIJZE_1916',
        homeX = -4780,
        homeY = 12420,
        awayX = 4820,
        awayY = -11580,
        relief = {
            F1 = { { -5740, 4420 }, { 4340, 3620 } },
            F2 = { { -5260, -4380 }, { 500, -4380 } },
        },
    }
    data.sites.dunkirkb = {
        title = 'Dunkirk: Frontzate',
        instance = 'V2_DUNKIRK_D1_VENEPEVAART_1916',
        homeX = -1900,
        homeY = 12420,
        awayX = -4780,
        awayY = -9980,
        relief = {
            F1 = { { -4300, 5220 }, { 20, 6020 } },
            F2 = { { -6700, -5180 }, { -940, -3580 } },
        },
    }
    data.sites.dunkirkc = {
        title = 'Dunkirk: Ramskapelle',
        instance = 'V2_DUNKIRK_D2_RAMSKAPELLE_1916',
        homeX = -2380,
        homeY = 11620,
        awayX = -1900,
        awayY = -9980,
        relief = {
            F1 = { { -5260, 3620 }, { 7220, 5220 } },
            F2 = { { -4780, -3580 }, { 2900, -3580 } },
        },
    }
    data.routes[60] = {
        source = 32,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 4,
        maximum = 2,
        year = 1916,
        sites = { 'merziga', 'merzigb' },
    }
    data.sites.merziga = {
        title = 'Merzig: Waldwisse',
        instance = 'V2_MERZIG_D0_CROSSROADS_1916',
        homeX = 3380,
        homeY = -13980,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -6220, -4380 }, { 5780, -3580 } },
            F2 = { { -6220, 3620 }, { 6260, 3620 } },
        },
    }
    data.sites.merzigb = {
        title = 'Merzig: Büdingen',
        instance = 'V2_MERZIG_D1_CROSSROADS_1916',
        homeX = 1460,
        homeY = -10780,
        awayX = 6260,
        awayY = 13220,
        relief = {
            F1 = { { -5260, -4380 }, { 5780, -3580 } },
            F2 = { { -5260, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[74] = {
        source = 49,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 1,
        year = 1916,
        sites = { 'larocheenardennea' },
    }
    data.sites.larocheenardennea = {
        title = 'La Roche-en-Ardenne: Buisson',
        instance = 'V2_LA_ROCHE_EN_ARDENNE_D0_BUISSON_1916',
        homeX = -2380,
        homeY = -12380,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -7660, -3580 }, { 9140, -5980 } },
            F2 = { { -7180, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[76] = {
        source = 8,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'formeriea', 'formerieb' },
    }
    data.sites.formeriea = {
        title = 'Formerie: Brombos',
        instance = 'V2_FORMERIE_D0_BROMBOS_1916',
        homeX = -5260,
        homeY = 11620,
        awayX = 3380,
        awayY = -12380,
        relief = {
            F1 = { { -7180, 3620 }, { 2900, 4420 } },
            F2 = { { -7660, -3580 }, { 8660, -3580 } },
        },
    }
    data.sites.formerieb = {
        title = 'Formerie: Broquiers',
        instance = 'V2_FORMERIE_D1_BROQUIERS_1916',
        homeX = 5300,
        homeY = 11620,
        awayX = -5260,
        awayY = -10780,
        relief = {
            F1 = { { -4300, 3620 }, { 8660, 4420 } },
            F2 = { { -4780, -3580 }, { 4820, -3580 } },
        },
    }
    data.routes[77] = {
        source = 106,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 4,
        maximum = 3,
        year = 1916,
        sites = { 'fountainbleaua', 'fountainbleaub', 'fountainbleauc' },
    }
    data.sites.fountainbleaua = {
        title = 'Fontainebleau: Burgundy road',
        instance = 'V2_FOUNTAINBLEAU_D0_BOURGOGNE_1916',
        homeX = 3380,
        homeY = 11620,
        awayX = 8180,
        awayY = -12380,
        relief = {
            F1 = { { -8140, 3620 }, { 1460, 3620 } },
            F2 = { { -3820, -3580 }, { 8180, -4380 } },
        },
    }
    data.sites.fountainbleaub = {
        title = 'Fontainebleau: Forest rides',
        instance = 'V2_FOUNTAINBLEAU_D1_RONDE_1916',
        homeX = -5260,
        homeY = 11620,
        awayX = 3380,
        awayY = -10780,
        relief = {
            F1 = { { -4300, 3620 }, { 7700, 4420 } },
            F2 = { { -7180, -4380 }, { 7700, -3580 } },
        },
    }
    data.sites.fountainbleauc = {
        title = 'Fontainebleau: Glades',
        instance = 'V2_FOUNTAINBLEAU_D2_FONTAINEBLEAU_1916',
        homeX = 1460,
        homeY = 11620,
        awayX = -5260,
        awayY = -10780,
        relief = {
            F1 = { { -6700, 4420 }, { 5300, 3620 } },
            F2 = { { -8140, -5980 }, { 3860, -3580 } },
        },
    }
    data.routes[83] = {
        source = 2,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 4,
        maximum = 2,
        year = 1916,
        sites = { 'montereaufautyonnea', 'montereaufautyonneb' },
    }
    data.sites.montereaufautyonnea = {
        title = 'Montereau-faut-Yonne: Woods',
        instance = 'V2_MONTEREAU_FAUT_YONNE_D0_FRESNOY_1916',
        homeX = -3340,
        homeY = 11620,
        awayX = 5300,
        awayY = -12380,
        relief = {
            F1 = { { -6220, 3620 }, { 5300, 6820 } },
            F2 = { { -7180, -4380 }, { 980, -3580 } },
        },
    }
    data.sites.montereaufautyonneb = {
        title = 'Montereau-faut-Yonne: Laval',
        instance = 'V2_MONTEREAU_FAUT_YONNE_D1_LAVAL_1916',
        homeX = 6260,
        homeY = 11620,
        awayX = -3340,
        awayY = -10780,
        relief = {
            F1 = { { -4780, 4420 }, { 4340, 3620 } },
            F2 = { { -9580, -3580 }, { 6260, -4380 } },
        },
    }
    data.routes[84] = {
        source = 2,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 4,
        maximum = 2,
        year = 1916,
        sites = { 'nogentsurseinea', 'nogentsurseineb' },
    }
    data.sites.nogentsurseinea = {
        title = 'Nogent-sur-Seine: Barbuise',
        instance = 'V2_NOGENT_SUR_SEINE_D0_BANK_1916',
        homeX = -4780,
        homeY = 12420,
        awayX = -2380,
        awayY = -12380,
        relief = {
            F1 = { { -6220, 3620 }, { 5300, 3620 } },
            F2 = { { -3820, -3580 }, { 5780, -3580 } },
        },
    }
    data.sites.nogentsurseineb = {
        title = 'Nogent-sur-Seine',
        instance = 'V2_NOGENT_SUR_SEINE_D1_WOOD_1916',
        homeX = -1420,
        homeY = 13220,
        awayX = -4780,
        awayY = -9980,
        relief = {
            F1 = { { -6220, 3620 }, { 6260, 3620 } },
            F2 = { { -6220, -4380 }, { 2900, -3580 } },
        },
    }
    data.routes[87] = {
        source = 134,
        frame = 'wide',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'sezannea', 'sezanneb' },
    }
    data.sites.sezannea = {
        title = 'Sézanne: Crossroads',
        instance = 'V2_SEZANNE_D0_CROSSROADS_1916',
        homeX = 3860,
        homeY = 10820,
        awayX = -3340,
        awayY = -12380,
        relief = {
            F1 = { { -6220, 3620 }, { 6260, 3620 } },
            F2 = { { -6220, -4380 }, { 6740, -3580 } },
        },
    }
    data.sites.sezanneb = {
        title = 'Sézanne: Villevenard',
        instance = 'V2_SEZANNE_D1_CROSSROADS_1916',
        homeX = -2380,
        homeY = 11620,
        awayX = 3860,
        awayY = -11580,
        relief = {
            F1 = { { -4300, 3620 }, { 6260, 3620 } },
            F2 = { { -4780, -3580 }, { 6740, -3580 } },
        },
    }
    data.routes[90] = {
        source = 104,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'briennelechateaua', 'briennelechateaub' },
    }
    data.sites.briennelechateaua = {
        title = 'Brienne-le-Château: Labraux',
        instance = 'V2_BRIENNE_LE_CHATEAU_D0_ROAD_1916',
        homeX = 500,
        homeY = 10020,
        awayX = 1460,
        awayY = -13980,
        relief = {
            F1 = { { -8140, 3620 }, { 4340, 3620 } },
            F2 = { { -5740, -3580 }, { 4820, -3580 } },
        },
    }
    data.sites.briennelechateaub = {
        title = 'Brienne-le-Château: Rances',
        instance = 'V2_BRIENNE_LE_CHATEAU_D1_HEIGHTS_1916',
        homeX = -1420,
        homeY = 11620,
        awayX = 500,
        awayY = -12380,
        relief = {
            F1 = { { -8140, 3620 }, { 7220, 3620 } },
            F2 = { { -6700, -3580 }, { 7700, -3580 } },
        },
    }
    data.routes[93] = {
        source = 14,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'stdiziera', 'stdizierb' },
    }
    data.sites.stdiziera = {
        title = 'Saint-Dizier: Andernay',
        instance = 'V2_ST_DIZIER_D0_CROSSROADS_1916',
        homeX = -7660,
        homeY = 12420,
        awayX = -1900,
        awayY = -9980,
        relief = {
            F1 = { { -3340, 3620 }, { 6260, 3620 } },
            F2 = { { -3820, -3580 }, { 5780, -3580 } },
        },
    }
    data.sites.stdizierb = {
        title = 'Saint-Dizier: Heights',
        instance = 'V2_ST_DIZIER_D1_HEIGHTS_1916',
        homeX = -6220,
        homeY = 13220,
        awayX = -7660,
        awayY = -9980,
        relief = {
            F1 = { { -6220, 3620 }, { 6260, 3620 } },
            F2 = { { -4780, -3580 }, { 3860, -3580 } },
        },
    }
    data.routes[94] = {
        source = 11,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 1,
        year = 1916,
        sites = { 'chaumonta' },
    }
    data.sites.chaumonta = {
        title = 'Chaumont: Crossroads',
        instance = 'V2_CHAUMONT_D0_CROSSROADS_1916',
        homeX = -1900,
        homeY = 10820,
        awayX = 980,
        awayY = -13180,
        relief = {
            F1 = { { -7180, 3620 }, { 4340, 3620 } },
            F2 = { { -5740, -3580 }, { 6740, -3580 } },
        },
    }
    data.routes[96] = {
        source = 127,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'rochforta', 'rochfortb' },
    }
    data.sites.rochforta = {
        title = 'Rochefort: Éprave',
        instance = 'V2_ROCHFORT_D0_CROSSROADS_1916',
        homeX = 980,
        homeY = -11580,
        awayX = -460,
        awayY = 11620,
        relief = {
            F1 = { { -4780, -3580 }, { 1940, -3580 } },
            F2 = { { -6220, 3620 }, { 5300, 3620 } },
        },
    }
    data.sites.rochfortb = {
        title = 'Rochefort: River bank',
        instance = 'V2_ROCHFORT_D1_BANK_1916',
        homeX = -460,
        homeY = -10780,
        awayX = 6740,
        awayY = 12420,
        relief = {
            F1 = { { -460, -4380 }, { 5780, -5180 } },
            F2 = { { -6700, 4420 }, { 6260, 3620 } },
        },
    }
    data.routes[97] = {
        source = 10,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'langresa', 'langresb' },
    }
    data.sites.langresa = {
        title = 'Langres: Changey',
        instance = 'V2_LANGRES_D0_CHANGEY_1916',
        homeX = 7220,
        homeY = 11620,
        awayX = -2380,
        awayY = -12380,
        relief = {
            F1 = { { -7660, 4420 }, { 3860, 4420 } },
            F2 = { { -4780, -3580 }, { 9140, -2780 } },
        },
    }
    data.sites.langresb = {
        title = 'Langres: Charmes',
        instance = 'V2_LANGRES_D1_CHARMES_1916',
        homeX = -7180,
        homeY = 11620,
        awayX = 7220,
        awayY = -10780,
        relief = {
            F1 = { { -8140, 3620 }, { 7220, 3620 } },
            F2 = { { -9580, -3580 }, { 6740, -3580 } },
        },
    }
    data.routes[99] = {
        source = 50,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 5,
        maximum = 2,
        year = 1916,
        sites = { 'echternacha', 'echternachb' },
    }
    data.sites.echternacha = {
        title = 'Echternach: Altrier',
        instance = 'V2_ECHTERNACH_D0_WOOD_1916',
        homeX = -1420,
        homeY = -10780,
        awayX = 7700,
        awayY = 12420,
        relief = {
            F1 = { { -6700, -3580 }, { 6740, -3580 } },
            F2 = { { -5260, 3620 }, { 3380, 3620 } },
        },
    }
    data.sites.echternachb = {
        title = 'Echternach: Consdorf',
        instance = 'V2_ECHTERNACH_D1_HEIGHTS_1916',
        homeX = 7700,
        homeY = -9980,
        awayX = 1460,
        awayY = 13220,
        relief = {
            F1 = { { -9580, -5180 }, { 3380, -4380 } },
            F2 = { { -3340, 3620 }, { 9140, 3620 } },
        },
    }
    data.routes[101] = {
        source = 100,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 2,
        maximum = 3,
        year = 1916,
        sites = { 'lunevillea', 'lunevilleb', 'lunevillec' },
    }
    data.sites.lunevillea = {
        title = 'Lunéville: Emberménil',
        instance = 'V2_LUNEVILLE_D0_BOIS_D_EMBERMENIL_1916',
        homeX = -2380,
        homeY = 11620,
        awayX = -3340,
        awayY = -12380,
        relief = {
            F1 = { { -6700, 4420 }, { 6260, 3620 } },
            F2 = { { -9100, -4380 }, { 4820, -3580 } },
        },
    }
    data.sites.lunevilleb = {
        title = 'Lunéville: Parroy',
        instance = 'V2_LUNEVILLE_D1_EMBERMENIL_PARROY_1916',
        homeX = -4300,
        homeY = 11620,
        awayX = -2380,
        awayY = -10780,
        relief = {
            F1 = { { -7660, 4420 }, { 3860, 4420 } },
            F2 = { { -7660, -3580 }, { 3860, -3580 } },
        },
    }
    data.sites.lunevillec = {
        title = 'Lunéville: Pantonviller',
        instance = 'V2_LUNEVILLE_D2_LANEUVEVILLE_AUX_BOIS_1916',
        homeX = -1900,
        homeY = 12420,
        awayX = -4300,
        awayY = -10780,
        relief = {
            F1 = { { -8140, 5220 }, { 1460, 5220 } },
            F2 = { { -7660, -3580 }, { -460, -4380 } },
        },
    }
    data.routes[106] = {
        source = 91,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 4,
        year = 1916,
        sites = { 'torcya', 'torcyb', 'torcyc', 'torcyd' },
    }
    data.sites.torcya = {
        title = 'Torcy: Crossroads',
        instance = 'V2_TORCY_D0_CROSSROADS_1916',
        homeX = 2420,
        homeY = 11620,
        awayX = 9620,
        awayY = -11580,
        relief = {
            F1 = { { -6220, 3620 }, { 6260, 3620 } },
            F2 = { { -8620, -3580 }, { 5780, -3580 } },
        },
    }
    data.sites.torcyb = {
        title = 'Torcy: Neufmoutiers-en-Brie',
        instance = 'V2_TORCY_D1_CROSSROADS_1916',
        homeX = 9140,
        homeY = 10020,
        awayX = 2420,
        awayY = -10780,
        relief = {
            F1 = { { -6220, 3620 }, { 5300, 3620 } },
            F2 = { { -8620, -3580 }, { 8660, -3580 } },
        },
    }
    data.sites.torcyc = {
        title = 'Torcy: La Bourbelle',
        instance = 'V2_TORCY_D2_HEIGHTS_1916',
        homeX = 500,
        homeY = 10020,
        awayX = 9140,
        awayY = -12380,
        relief = {
            F1 = { { -8140, 3620 }, { 6260, 3620 } },
            F2 = { { -3340, -4380 }, { 4820, -3580 } },
        },
    }
    data.sites.torcyd = {
        title = 'Torcy: Tournan-en-Brie',
        instance = 'V2_TORCY_D3_CROSSROADS_1916',
        homeX = -3340,
        homeY = 13220,
        awayX = 500,
        awayY = -12380,
        relief = {
            F1 = { { -5260, 3620 }, { 4340, 3620 } },
            F2 = { { -3820, -3580 }, { 5780, -3580 } },
        },
    }
    data.routes[109] = {
        source = 21,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'mazernya', 'mazernyb' },
    }
    data.sites.mazernya = {
        title = 'Mazerny: Saint-Lambert',
        instance = 'V2_MAZERNY_D0_SAINT_LOUP_1916',
        homeX = -2380,
        homeY = -12380,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 5780, -3580 } },
            F2 = { { -8140, 3620 }, { 5300, 3620 } },
        },
    }
    data.sites.mazernyb = {
        title = 'Mazerny: Plateau',
        instance = 'V2_MAZERNY_D1_LOCHES_1916',
        homeX = 1460,
        homeY = -10780,
        awayX = -4300,
        awayY = 11620,
        relief = {
            F1 = { { -4780, -3580 }, { 4820, -3580 } },
            F2 = { { -4300, 3620 }, { 4340, 3620 } },
        },
    }
    data.routes[110] = {
        source = 101,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'sarrebourga', 'sarrebourgb' },
    }
    data.sites.sarrebourga = {
        title = 'Sarrebourg: Ketzing',
        instance = 'V2_SARREBOURG_D0_CROSSROADS_1916',
        homeX = 9140,
        homeY = -12380,
        awayX = 1940,
        awayY = 10820,
        relief = {
            F1 = { { -5740, -3580 }, { 5780, -3580 } },
            F2 = { { -3340, 3620 }, { 3380, 3620 } },
        },
    }
    data.sites.sarrebourgb = {
        title = 'Sarrebourg: Gondrexange',
        instance = 'V2_SARREBOURG_D1_CROSSROADS_1916',
        homeX = 1940,
        homeY = -11580,
        awayX = 20,
        awayY = 10820,
        relief = {
            F1 = { { -3820, -3580 }, { 3860, -3580 } },
            F2 = { { -6220, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[114] = {
        source = 29,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'sarrenbruckena', 'sarrenbruckenb' },
    }
    data.sites.sarrenbruckena = {
        title = 'Saarbrücken: Völklingen',
        instance = 'V2_SARRENBRUCKEN_D0_VOELKLINGEN_1916',
        homeX = -3340,
        homeY = -12380,
        awayX = 3380,
        awayY = 11620,
        relief = {
            F1 = { { -6700, -3580 }, { 6260, -4380 } },
            F2 = { { -2380, 3620 }, { 8660, 4420 } },
        },
    }
    data.sites.sarrenbruckenb = {
        title = 'Saarbrücken: Püttlingen',
        instance = 'V2_SARRENBRUCKEN_D1_PUETTLINGEN_1916',
        homeX = 3380,
        homeY = -10780,
        awayX = -4300,
        awayY = 11620,
        relief = {
            F1 = { { -6220, -5980 }, { 2900, -3580 } },
            F2 = { { -5260, 3620 }, { 1940, 7620 } },
        },
    }
    data.routes[115] = {
        source = 121,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 3,
        year = 1916,
        sites = { 'kaiserlauterna', 'kaiserlauternb', 'kaiserlauternc' },
    }
    data.sites.kaiserlauterna = {
        title = 'Kaiserslautern: Mittelbrunn',
        instance = 'V2_KAISERLAUTERN_D0_WOOD_1916',
        homeX = -1900,
        homeY = -13180,
        awayX = 500,
        awayY = 10020,
        relief = {
            F1 = { { -4780, -3580 }, { 6740, -3580 } },
            F2 = { { -4300, 3620 }, { 6260, 3620 } },
        },
    }
    data.sites.kaiserlauternb = {
        title = 'Kaiserslautern: Bann',
        instance = 'V2_KAISERLAUTERN_D1_CROSSROADS_1916',
        homeX = 500,
        homeY = -12380,
        awayX = -4300,
        awayY = 10020,
        relief = {
            F1 = { { -4780, -3580 }, { 5780, -3580 } },
            F2 = { { -7180, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.kaiserlauternc = {
        title = 'Kaiserslautern: Woods',
        instance = 'V2_KAISERLAUTERN_D2_WOOD_1916',
        homeX = -4300,
        homeY = -12380,
        awayX = 500,
        awayY = 11620,
        relief = {
            F1 = { { -7660, -3580 }, { 6740, -3580 } },
            F2 = { { -2380, 3620 }, { 6740, 4420 } },
        },
    }
    data.routes[117] = {
        source = 18,
        frame = 'standard',
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'pontoisea', 'pontoiseb' },
    }
    data.sites.pontoisea = {
        title = 'Pontoise: Épiais-Rhus',
        instance = 'V2_PONTOISE_D0_EPIAIS_1916',
        homeX = 5300,
        homeY = 11620,
        awayX = -2380,
        awayY = -12380,
        relief = {
            F1 = { { -5260, 3620 }, { 9140, 3620 } },
            F2 = { { -8620, -3580 }, { 6740, -3580 } },
        },
    }
    data.sites.pontoiseb = {
        title = 'Pontoise: Vexin',
        instance = 'V2_PONTOISE_D1_VEXIN_1916',
        homeX = -3340,
        homeY = 11620,
        awayX = 5300,
        awayY = -10780,
        relief = {
            F1 = { { -8140, 3620 }, { 4820, 4420 } },
            F2 = { { -5740, -3580 }, { 1940, -3580 } },
        },
    }
    data.routes[118] = {
        source = 115,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'simmerna', 'simmernb' },
    }
    data.sites.simmerna = {
        title = 'Simmern: Rödern',
        instance = 'V2_SIMMERN_D0_CROSSROADS_1916',
        homeX = 9140,
        homeY = -13980,
        awayX = 2420,
        awayY = 10020,
        relief = {
            F1 = { { -6700, -3580 }, { 8660, -3580 } },
            F2 = { { -6220, 3620 }, { 8180, 3620 } },
        },
    }
    data.sites.simmernb = {
        title = 'Simmern: Schönborn',
        instance = 'V2_SIMMERN_D1_CROSSROADS_1916',
        homeX = 2420,
        homeY = -12380,
        awayX = 2420,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 5300, -5980 } },
            F2 = { { -4300, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[119] = {
        source = 47,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 1,
        year = 1916,
        sites = { 'gemblouxa' },
    }
    data.sites.gemblouxa = {
        title = 'Gembloux: Corroy-le-Château',
        instance = 'V2_GEMBLOUX_D0_ROAD_1916',
        homeX = -460,
        homeY = -10780,
        awayX = -6700,
        awayY = 12420,
        relief = {
            F1 = { { -6700, -3580 }, { 4820, -3580 } },
            F2 = { { -6220, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[121] = {
        source = 114,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'homburga', 'homburgb' },
    }
    data.sites.homburga = {
        title = 'Homburg: Einöder Höhe',
        instance = 'V2_HOMBURG_D0_EINOEDER_1916',
        homeX = 3380,
        homeY = -10780,
        awayX = -4300,
        awayY = 11620,
        relief = {
            F1 = { { -5260, -4380 }, { 7700, -3580 } },
            F2 = { { -7180, 3620 }, { 3380, 3620 } },
        },
    }
    data.sites.homburgb = {
        title = 'Homburg: Mörsbach',
        instance = 'V2_HOMBURG_D1_MOERSBACH_1916',
        homeX = -4300,
        homeY = -10780,
        awayX = 500,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 2900, -3580 } },
            F2 = { { -4780, 4420 }, { 2900, 4420 } },
        },
    }
    data.routes[122] = {
        source = 110,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 3,
        year = 1916,
        sites = { 'haguenaua', 'haguenaub', 'haguenauc' },
    }
    data.sites.haguenaua = {
        title = 'Haguenau: Bachgraben',
        instance = 'V2_HAGUENAU_D0_LIXHAUSEN_1916',
        homeX = -1420,
        homeY = -12380,
        awayX = -3340,
        awayY = 11620,
        relief = {
            F1 = { { -3820, -3580 }, { 6740, -3580 } },
            F2 = { { -8140, 3620 }, { 3380, 3620 } },
        },
    }
    data.sites.haguenaub = {
        title = 'Haguenau: Ringendorf',
        instance = 'V2_HAGUENAU_D1_RINGENDORF_1916',
        homeX = -3340,
        homeY = -10780,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -8620, -3580 }, { 1940, -3580 } },
            F2 = { { -8140, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.haguenauc = {
        title = 'Haguenau: Ettendorf',
        instance = 'V2_HAGUENAU_D2_ETTENDORF_1916',
        homeX = 1460,
        homeY = -10780,
        awayX = -5260,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 4820, -3580 } },
            F2 = { { -8140, 3620 }, { 4340, 3620 } },
        },
    }
    data.routes[127] = {
        source = 45,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'fumaya', 'fumayb' },
    }
    data.sites.fumaya = {
        title = 'Fumay: Road',
        instance = 'V2_FUMAY_D0_ROAD_1916',
        homeX = -4300,
        homeY = -12380,
        awayX = 980,
        awayY = 10820,
        relief = {
            F1 = { { -6220, -4380 }, { 5780, -3580 } },
            F2 = { { -6220, 3620 }, { 4340, 3620 } },
        },
    }
    data.sites.fumayb = {
        title = 'Fumay: Anchamps',
        instance = 'V2_FUMAY_D1_WOOD_1916',
        homeX = 980,
        homeY = -11580,
        awayX = -6220,
        awayY = 13220,
        relief = {
            F1 = { { -3820, -3580 }, { 3380, -4380 } },
            F2 = { { -6220, 3620 }, { 5300, 3620 } },
        },
    }
    data.routes[141] = {
        source = 54,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 5,
        maximum = 2,
        year = 1916,
        sites = { 'leuvena', 'leuvenb' },
    }
    data.sites.leuvena = {
        title = 'Leuven: Korbeek-Lo',
        instance = 'V2_LEUVEN_D0_CROSSROADS_1916',
        homeX = 1460,
        homeY = -12380,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 5780, -3580 } },
            F2 = { { -6220, 3620 }, { 8180, 3620 } },
        },
    }
    data.sites.leuvenb = {
        title = 'Leuven: Pellenberg',
        instance = 'V2_LEUVEN_D1_CROSSROADS_1916',
        homeX = 1460,
        homeY = -10780,
        awayX = -940,
        awayY = 12420,
        relief = {
            F1 = { { -7660, -3580 }, { 6740, -3580 } },
            F2 = { { -8140, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[142] = {
        source = 141,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'hasselta', 'hasseltb' },
    }
    data.sites.hasselta = {
        title = 'Hasselt: Kozen',
        instance = 'V2_HASSELT_D0_KOZEN_1916',
        homeX = 2420,
        homeY = -12380,
        awayX = -3340,
        awayY = 11620,
        relief = {
            F1 = { { -6700, -3580 }, { 4340, -2780 } },
            F2 = { { -1900, 4420 }, { 8660, 4420 } },
        },
    }
    data.sites.hasseltb = {
        title = 'Hasselt: Sint-Joris',
        instance = 'V2_HASSELT_D1_JORIS_1916',
        homeX = -3340,
        homeY = -10780,
        awayX = 3380,
        awayY = 11620,
        relief = {
            F1 = { { -3820, -3580 }, { 8660, -3580 } },
            F2 = { { -4780, 4420 }, { 6260, 3620 } },
        },
    }
    data.routes[143] = {
        source = 52,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'liegea', 'liegeb' },
    }
    data.sites.liegea = {
        title = 'Liège: Beaufays',
        instance = 'V2_LIEGE_D0_BEAUFAYS_1916',
        homeX = -5260,
        homeY = -12380,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -6700, -3580 }, { 4340, -4380 } },
            F2 = { { -4780, 4420 }, { 4820, 4420 } },
        },
    }
    data.sites.liegeb = {
        title = 'Liège: Trooz',
        instance = 'V2_LIEGE_D1_PERY_1916',
        homeX = 1460,
        homeY = -10780,
        awayX = -3340,
        awayY = 11620,
        relief = {
            F1 = { { -7660, -3580 }, { 2900, -3580 } },
            F2 = { { -9100, 3620 }, { 5300, 3620 } },
        },
    }
    data.routes[144] = {
        source = 143,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'malmedya', 'malmedyb' },
    }
    data.sites.malmedya = {
        title = 'Malmedy: Bellevaux',
        instance = 'V2_MALMEDY_D0_WOOD_1916',
        homeX = -460,
        homeY = -13980,
        awayX = 2420,
        awayY = 10020,
        relief = {
            F1 = { { -5740, -3580 }, { 3860, -3580 } },
            F2 = { { -4300, 3620 }, { 6260, 3620 } },
        },
    }
    data.sites.malmedyb = {
        title = 'Malmedy: Hédomont',
        instance = 'V2_MALMEDY_D1_HEIGHTS_1916',
        homeX = 2420,
        homeY = -12380,
        awayX = -460,
        awayY = 11620,
        relief = {
            F1 = { { -8620, -3580 }, { 4820, -3580 } },
            F2 = { { -6220, 3620 }, { 4340, 3620 } },
        },
    }
    data.routes[145] = {
        source = 144,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'pruema', 'pruemb' },
    }
    data.sites.pruema = {
        title = 'Prüm: Schloßheck',
        instance = 'V2_PRUEM_D0_CROSSROADS_1916',
        homeX = -1900,
        homeY = -9980,
        awayX = 9140,
        awayY = 11620,
        relief = {
            F1 = { { -5740, -3580 }, { 1940, -3580 } },
            F2 = { { -5260, 3620 }, { 4340, 5220 } },
        },
    }
    data.sites.pruemb = {
        title = 'Prüm: Giesdorf',
        instance = 'V2_PRUEM_D1_HEIGHTS_1916',
        homeX = 9140,
        homeY = -10780,
        awayX = 5780,
        awayY = 12420,
        relief = {
            F1 = { { -5740, -3580 }, { 2900, -3580 } },
            F2 = { { -4300, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[146] = {
        source = 99,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'cochema', 'cochemb' },
    }
    data.sites.cochema = {
        title = 'Cochem: Driesch',
        instance = 'V2_COCHEM_D0_DRIESCH_1916',
        homeX = -2380,
        homeY = -12380,
        awayX = 4340,
        awayY = 11620,
        relief = {
            F1 = { { -6700, -3580 }, { 6260, -4380 } },
            F2 = { { -8140, 3620 }, { 4340, 3620 } },
        },
    }
    data.sites.cochemb = {
        title = 'Cochem: Gevenich',
        instance = 'V2_COCHEM_D1_GEVENICH_1916',
        homeX = 4340,
        homeY = -10780,
        awayX = -2380,
        awayY = 11620,
        relief = {
            F1 = { { -5260, -4380 }, { 8660, -3580 } },
            F2 = { { -7180, 3620 }, { 1460, 3620 } },
        },
    }
    data.routes[147] = {
        source = 142,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'limburga', 'limburgb' },
    }
    data.sites.limburga = {
        title = 'Limburg: Berg',
        instance = 'V2_LIMBURG_D0_CROSSROADS_1916',
        homeX = 980,
        homeY = -11580,
        awayX = 1460,
        awayY = 11620,
        relief = {
            F1 = { { -6700, -3580 }, { 5780, -3580 } },
            F2 = { { -5260, 3620 }, { 5300, 3620 } },
        },
    }
    data.sites.limburgb = {
        title = 'Limburg: Membruggen',
        instance = 'V2_LIMBURG_D1_CROSSROADS_1916',
        homeX = 1460,
        homeY = -10780,
        awayX = -5260,
        awayY = 13220,
        relief = {
            F1 = { { -7660, -3580 }, { 4820, -3580 } },
            F2 = { { -4300, 3620 }, { 5300, 3620 } },
        },
    }
    data.routes[148] = {
        source = 143,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'aachena', 'aachenb' },
    }
    data.sites.aachena = {
        title = 'Aachen: Heights',
        instance = 'V2_AACHEN_D0_HEIGHTS_1916',
        homeX = -2380,
        homeY = -13980,
        awayX = -1420,
        awayY = 10020,
        relief = {
            F1 = { { -4780, -3580 }, { 6740, -3580 } },
            F2 = { { -5260, 3620 }, { 5300, 3620 } },
        },
    }
    data.sites.aachenb = {
        title = 'Aachen: Breinig',
        instance = 'V2_AACHEN_D1_CROSSROADS_1916',
        homeX = -1420,
        homeY = -12380,
        awayX = 980,
        awayY = 12420,
        relief = {
            F1 = { { -5740, -3580 }, { 7700, -3580 } },
            F2 = { { -5260, 3620 }, { 5780, 4420 } },
        },
    }
    data.routes[149] = {
        source = 148,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'euskirchena', 'euskirchenb' },
    }
    data.sites.euskirchena = {
        title = 'Euskirchen: Satzvey',
        instance = 'V2_EUSKIRCHEN_D0_HEIGHTS_1916',
        homeX = -9100,
        homeY = -10780,
        awayX = -460,
        awayY = 11620,
        relief = {
            F1 = { { -6700, -3580 }, { 9620, -3580 } },
            F2 = { { -4300, 3620 }, { 6260, 3620 } },
        },
    }
    data.sites.euskirchenb = {
        title = 'Euskirchen: Billiger Wald',
        instance = 'V2_EUSKIRCHEN_D1_WOOD_1916',
        homeX = -460,
        homeY = -10780,
        awayX = -7660,
        awayY = 12420,
        relief = {
            F1 = { { -3340, -4380 }, { 4820, -3580 } },
            F2 = { { -4300, 6820 }, { 4820, 4420 } },
        },
    }
    data.routes[150] = {
        source = 149,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'remagena', 'remagenb' },
    }
    data.sites.remagena = {
        title = 'Remagen: Neuenahr',
        instance = 'V2_REMAGEN_D0_NEUENAHR_1916',
        homeX = 2420,
        homeY = -12380,
        awayX = -5260,
        awayY = 11620,
        relief = {
            F1 = { { -8620, -3580 }, { 5780, -3580 } },
            F2 = { { -6220, 3620 }, { 7700, 4420 } },
        },
    }
    data.sites.remagenb = {
        title = 'Remagen: Kirchdaun',
        instance = 'V2_REMAGEN_D1_KIRCHDAUN_1916',
        homeX = -5260,
        homeY = -10780,
        awayX = -2380,
        awayY = 11620,
        relief = {
            F1 = { { -6700, -3580 }, { 9620, -3580 } },
            F2 = { { -5740, 4420 }, { 8180, 3620 } },
        },
    }
    data.routes[151] = {
        source = 118,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 2,
        maximum = 2,
        year = 1916,
        sites = { 'ingelheima', 'ingelheimb' },
    }
    data.sites.ingelheima = {
        title = 'Ingelheim: Hilbersheim',
        instance = 'V2_INGELHEIM_D0_HILBERSHEIM_1916',
        homeX = 3380,
        homeY = -12380,
        awayX = 5300,
        awayY = 11620,
        relief = {
            F1 = { { -6700, -3580 }, { 2900, -3580 } },
            F2 = { { -5740, 4420 }, { 6260, 3620 } },
        },
    }
    data.sites.ingelheimb = {
        title = 'Ingelheim: Appenheim',
        instance = 'V2_INGELHEIM_D1_APPENHEIM_1916',
        homeX = 5300,
        homeY = -10780,
        awayX = -5260,
        awayY = 11620,
        relief = {
            F1 = { { -8620, -3580 }, { 5780, -3580 } },
            F2 = { { -7180, 3620 }, { 3860, 4420 } },
        },
    }
    data.routes[152] = {
        source = 122,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'karlsruhea', 'karlsruheb' },
    }
    data.sites.karlsruhea = {
        title = 'Karlsruhe: Werrabronn',
        instance = 'V2_KARLSRUHE_D0_WOOD_1916',
        homeX = -2380,
        homeY = -13980,
        awayX = 1460,
        awayY = 10020,
        relief = {
            F1 = { { -6700, -3580 }, { 3860, -3580 } },
            F2 = { { -5260, 3620 }, { 7220, 3620 } },
        },
    }
    data.sites.karlsruheb = {
        title = 'Karlsruhe: Crossroads',
        instance = 'V2_KARLSRUHE_D1_CROSSROADS_1916',
        homeX = 1460,
        homeY = -12380,
        awayX = -1420,
        awayY = 11620,
        relief = {
            F1 = { { -5260, -4380 }, { 8660, -3580 } },
            F2 = { { -6220, 3620 }, { 6260, 3620 } },
        },
    }
    data.routes[155] = {
        source = 9,
        frame = 'standard',
        attacker = 'Faction1_Strategic',
        defender = 'Faction2_Strategic',
        originMaximum = 3,
        maximum = 2,
        year = 1916,
        sites = { 'colmara', 'colmarb' },
    }
    data.sites.colmara = {
        title = 'Colmar: Molkenrain',
        instance = 'V2_COLMAR_D0_MOLKENRAIN_1916',
        homeX = 1460,
        homeY = -12380,
        awayX = 1940,
        awayY = 10820,
        relief = {
            F1 = { { -7660, -3580 }, { 3860, -3580 } },
            F2 = { { -4780, 4420 }, { 5780, 4420 } },
        },
    }
    data.sites.colmarb = {
        title = 'Colmar: Silberloch',
        instance = 'V2_COLMAR_D1_HARTMANNSWILLERKOPF_1916',
        homeX = 1940,
        homeY = -11580,
        awayX = -460,
        awayY = 11620,
        relief = {
            F1 = { { -7660, -3580 }, { 2420, -4380 } },
            F2 = { { -5260, 3620 }, { 7700, 6020 } },
        },
    }
    return data
end
