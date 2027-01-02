"""Standing tests for pre-battle direct deployment and in-battle map-edge reinforcements."""

from __future__ import annotations

import importlib.util
import unittest
from types import SimpleNamespace

from tools.sim import attack_ab, deployment, earthworks, real_maps, replay, sim_truth, weapons

HAS_SIM_RUNTIME = (
    importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
)
MIN_SIDE_ENTRANCES = 4
TRENCH_CAP = 2
EXPECTED_LIMIT_BEFORE = 2
EXPECTED_LIMIT_AFTER = 1
EXPECTED_COST = 50.0


class _StubDeployWorld:
    def __init__(self, bmap: real_maps.BattlefieldMap) -> None:
        self.now = 0.0
        self.game_phase = "GAME_PHASE_PRE_BATTLE"
        self.objects: dict[int, SimpleNamespace] = {}
        self.spawn_points: dict[int, tuple[float, float]] = {}
        self.trace: list[SimpleNamespace] = []
        self._terrain_bmap = bmap
        (xmin, ymin), (xmax, ymax) = bmap.bounds_xy
        self.playable_bounds = (xmin, ymin, xmax, ymax)
        self._next_id = 100

    def record(self, kind: str, **data: object) -> None:
        self.trace.append(SimpleNamespace(t=self.now, kind=kind, data=dict(data)))

    def get_trench_occupation(self, trench_id: int, owner_id: int) -> int:
        tr = self.objects.get(trench_id)
        if tr is None:
            return 0
        return sum(1 for cid in tr.occupants if cid in self.objects and self.objects[cid].owner_id == owner_id)

    def enter_trench_physical(self, comp_id: int, trench_id: int) -> bool:
        comp = self.objects[comp_id]
        tr = self.objects[trench_id]
        if self.get_trench_occupation(trench_id, comp.owner_id) >= tr.max_occupation:
            return False
        comp.x, comp.y = tr.x, tr.y
        comp.occupied_trench_id = trench_id
        comp.states.add("InTrench")
        tr.occupants.append(comp_id)
        return True


def _make_stub_host(world: _StubDeployWorld) -> SimpleNamespace:
    def _raw_create(player_ref, obj_type, x, y, _target=None, fail_reason=None):
        owner = world.objects[player_ref]
        if owner.currency < EXPECTED_COST:
            if fail_reason is not None:
                fail_reason[0] = "DIRECT_PLACE_FAILED_INSUFFICIENT_CURRENCY"
            return None
        owner.currency -= EXPECTED_COST
        owner.population += 1
        sx, sy = world.spawn_points.get(owner.id, (float(x), float(y)))
        cid = world._next_id
        world._next_id += 1
        comp = SimpleNamespace(
            id=cid,
            name=f"CO_{cid}",
            obj_type=str(obj_type),
            classification="Company",
            owner_id=owner.id,
            team_id=owner.team_id,
            faction=owner.faction,
            x=float(sx),
            y=float(sy),
            occupied_trench_id=None,
            order=SimpleNamespace(kind="move", target_x=float(x), target_y=float(y))
            if (sx, sy) != (float(x), float(y))
            else None,
            valid=True,
            is_tank=("TANK" in str(obj_type).upper()),
            is_aircraft=("AIRCRAFT" in str(obj_type).upper()),
            is_artillery=False,
            states=set(),
        )
        world.objects[cid] = comp
        world.record(
            "spawn_reinforcement",
            company_id=cid,
            obj_type=comp.obj_type,
            owner_id=owner.id,
            x=comp.x,
            y=comp.y,
            target_x=float(x),
            target_y=float(y),
            cost=EXPECTED_COST,
        )
        return cid

    def _raw_retreat(comp_ref):
        comp = world.objects[comp_ref]
        comp.order = SimpleNamespace(kind="retreat", target_x=0.0, target_y=0.0)

    pgsrv = {"Create_Reinforcement": _raw_create, "Retreat_Company": _raw_retreat}
    pggame = {"Get_Nearest_Passable_Point": lambda _p, _mc, x, y: (True, float(x), float(y))}
    host = SimpleNamespace(
        world=world,
        obj=lambda ref: world.objects.get(ref),
        _pglua_cache={"Libs.PGServer": pgsrv, "Libs.PGGame": pggame},
        _public_libs={"Libs.PGServer": pgsrv, "Libs.PGGame": pggame},
    )
    sim_truth.wrap_host_truth(host)
    return host


class DeploymentContractUnitTest(unittest.TestCase):
    def test_real_maps_load_north_and_south_edge_entrances_regardless_of_json_role(self):
        for map_id in ("provins-d2", "aachen-d0", "sedan-d0", "arras-d0", "amiens-d2", "bastogne-d0"):
            bmap = real_maps.load_battlefield_map(map_id)
            self.assertGreaterEqual(len(bmap.north_entrances), MIN_SIDE_ENTRANCES, map_id)
            self.assertGreaterEqual(len(bmap.south_entrances), MIN_SIDE_ENTRANCES, map_id)
            for ent in bmap.north_entrances:
                self.assertGreaterEqual(ent.y, 0.0, f"{map_id} north entrance {ent}")
            for ent in bmap.south_entrances:
                self.assertLess(ent.y, 0.0, f"{map_id} south entrance {ent}")
            vdict = bmap.to_viewer_dict()
            self.assertIn("entrances", vdict)
            self.assertEqual(len(vdict["entrances"]["north"]), len(bmap.north_entrances))

    def _make_provins_stub_fixture(self):
        bmap = real_maps.load_battlefield_map("provins-d2")
        world = _StubDeployWorld(bmap)
        p_n = SimpleNamespace(
            id=10,
            valid=True,
            team_id=0,
            faction="Faction2",
            currency=500.0,
            population=0,
            max_population=30,
            classification="Player",
            obj_type="PLAYER",
            owner_id=10,
            attributes={"InfantryCompanyGermanCount": 2.0, "InfantryCompanyCount": 4.0},
            states=set(),
        )
        p_s = SimpleNamespace(
            id=20,
            valid=True,
            team_id=1,
            faction="Faction1",
            currency=500.0,
            population=0,
            max_population=30,
            classification="Player",
            obj_type="PLAYER",
            owner_id=20,
            attributes={},
            states=set(),
        )
        tr_n = SimpleNamespace(
            id=30,
            name="NORTH_FRONT_0",
            obj_type="FIRING_TRENCH_BASIC_00",
            classification="Building",
            owner_id=10,
            team_id=0,
            x=-4000.0,
            y=2800.0,
            max_occupation=TRENCH_CAP,
            occupants=[],
            is_comm_trench=False,
            valid=True,
            states={"CanGarrison"},
        )
        hq_n = SimpleNamespace(
            id=31,
            name="GERMAN_COMMAND_TRNCH",
            obj_type="TRENCH_HQ_TRIANGLE",
            classification="Building",
            owner_id=10,
            team_id=0,
            x=bmap.north_hq[0],
            y=bmap.north_hq[1],
            max_occupation=TRENCH_CAP,
            occupants=[],
            is_comm_trench=False,
            valid=True,
            states={"HQ", "CanGarrison"},
        )
        world.objects = {10: p_n, 20: p_s, 30: tr_n, 31: hq_n}
        deployment.spawn_map_entrances(world, p_n, p_s, bmap)
        host = _make_stub_host(world)
        return bmap, world, p_n, p_s, tr_n, host._pglua_cache["Libs.PGServer"]

    def test_prebattle_direct_trench_and_ground_placement(self):
        _, world, p_n, _, tr_n, pgsrv = self._make_provins_stub_fixture()
        lim, reason = pgsrv["Get_Company_Reinforcement_Limit"](10, "COMPANY_INFANTRY_GERMAN")
        self.assertEqual((lim, reason), (EXPECTED_LIMIT_BEFORE, ""))

        fail: dict[int, str] = {}
        c1 = pgsrv["Create_Reinforcement"](10, "COMPANY_INFANTRY_GERMAN", 0.0, 0.0, 30, fail)
        c2 = pgsrv["Create_Reinforcement"](10, "COMPANY_INFANTRY_GERMAN", 0.0, 0.0, 30, fail)
        self.assertIsNotNone(c1)
        self.assertIsNotNone(c2)
        self.assertEqual(world.objects[c1].occupied_trench_id, 30)
        self.assertEqual(world.objects[c2].occupied_trench_id, 30)
        self.assertIsNone(world.objects[c1].order)
        self.assertEqual((world.objects[c1].x, world.objects[c1].y), (tr_n.x, tr_n.y))
        self.assertTrue(world.trace[-1].data["direct_placed"])

        supply_before_full = p_n.currency
        self.assertIsNone(pgsrv["Create_Reinforcement"](10, "COMPANY_INFANTRY_GERMAN", 0.0, 0.0, 30, fail))
        self.assertEqual(fail[0], "DIRECT_PLACE_FAILED_TRENCH_FULL")
        self.assertEqual(p_n.currency, supply_before_full)

        self.assertIsNone(pgsrv["Create_Reinforcement"](10, "COMPANY_TANK_GERMAN_M4_F", 0.0, 0.0, 30, fail))
        self.assertEqual(fail[0], "DIRECT_PLACE_FAILED_INVALID_TARGET")
        tk = pgsrv["Create_Reinforcement"](10, "COMPANY_TANK_GERMAN_M4_F", 500.0, -4000.0, None, fail)
        self.assertIsNotNone(tk)
        self.assertGreaterEqual(world.objects[tk].y, deployment.LEGAL_HALF_MARGIN_U)
        self.assertIsNone(world.objects[tk].order)

    def test_inbattle_edge_entrances_retreat_and_viewer_payload(self):
        bmap, world, p_n, p_s, _, pgsrv = self._make_provins_stub_fixture()
        fail: dict[int, str] = {}
        world.game_phase = "GAME_PHASE_TACTICAL_BATTLE"
        east_co = pgsrv["Create_Reinforcement"](10, "COMPANY_INFANTRY_GERMAN", 10000.0, 2000.0, None, fail)
        west_co = pgsrv["Create_Reinforcement"](10, "COMPANY_INFANTRY_GERMAN", -10000.0, 2000.0, None, fail)
        self.assertEqual((world.objects[east_co].x, world.objects[east_co].y), (11800.0, 3920.0))
        self.assertEqual((world.objects[west_co].x, world.objects[west_co].y), (-11800.0, 3830.0))
        self.assertEqual(world.objects[east_co].order.kind, "move")
        self.assertFalse(world.trace[-1].data["direct_placed"])
        self.assertEqual(world.trace[-1].data["entrance_edge"], "west")

        world.objects[90] = SimpleNamespace(
            id=90,
            name="NORTH_EAST_0",
            obj_type="FIRING_TRENCH_BASIC_00",
            classification="Building",
            owner_id=10,
            team_id=0,
            x=9000.0,
            y=3000.0,
            max_occupation=TRENCH_CAP,
            occupants=[],
            is_comm_trench=False,
            valid=True,
            states={"CanGarrison"},
        )
        gar_co = pgsrv["Create_Reinforcement"](10, "COMPANY_INFANTRY_GERMAN", 0.0, 0.0, 90, fail)
        self.assertIsNone(world.objects[gar_co].occupied_trench_id)
        self.assertEqual((world.objects[gar_co].x, world.objects[gar_co].y), (11800.0, 3920.0))
        self.assertEqual(world.objects[gar_co].order.kind, "garrison")
        self.assertEqual(world.objects[gar_co].order.target_id, 90)

        world.objects[east_co].x, world.objects[east_co].y = 9500.0, 3500.0
        pgsrv["Retreat_Company"](east_co)
        self.assertEqual(
            (world.objects[east_co].order.target_x, world.objects[east_co].order.target_y), (11800.0, 3920.0)
        )
        # Step retreat completion at the east side entrance (distinct from rear spawn_points).
        world.kill_object = lambda oid, count_as_loss=False: setattr(world.objects[oid], "valid", False)
        world.objects[east_co].x, world.objects[east_co].y = 11760.0, 3920.0
        sim_truth._step_retreating_companies(world)
        self.assertFalse(world.objects[east_co].valid)
        self.assertTrue(
            any(ev.kind == "company_retreated" and ev.data.get("company_id") == east_co for ev in world.trace)
        )

        # Verify stock tank variant pool attributes and Early War empty-states tech voters are enforced.
        p_n.attributes["TankCompanySturmCount"] = 1.0
        p_n.attributes["TankCompanyCount"] = 3.0
        p_n.attributes["InfantryCompanyStormtrooperCount"] = 2.0
        self.assertEqual(p_n.states, set())
        lim_st, reason_st = pgsrv["Get_Company_Reinforcement_Limit"](10, "COMPANY_INFANTRY_GERMAN_STORMTROOPER")
        self.assertEqual(lim_st, 0)
        self.assertIn("TECH_INFCOM_FlameWarfare", reason_st)
        lim_tk, reason_tk = pgsrv["Get_Company_Reinforcement_Limit"](10, "COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V")
        self.assertEqual(lim_tk, 0)
        self.assertIn("TECH_MECH_MechWarfare_1", reason_tk)
        p_n.states.add("TECH_INFCOM_FlameWarfare")
        self.assertEqual(pgsrv["Get_Company_Reinforcement_Limit"](10, "COMPANY_INFANTRY_GERMAN_STORMTROOPER"), (2, ""))
        p_n.states.add("TECH_MECH_MechWarfare_1")
        self.assertEqual(
            pgsrv["Get_Company_Reinforcement_Limit"](10, "COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V"), (1, "")
        )

        entrances = replay._collect_entrances(world, [p_n, p_s])
        self.assertEqual(len(entrances), len(bmap.north_entrances) + len(bmap.south_entrances))
        self.assertEqual(earthworks.classify_object(world.objects[entrances[0][0]]), "entrance")
        ev_kinds = {ev[1] for ev in replay._collect_events(world, 0.0)}
        self.assertIn("spawn_reinforcement", ev_kinds)

    def test_translated_neutral_mixed_entrances_and_real_only_states(self):
        # Verify absent tech metadata is reported distinctly from empty tech set and unlocked control.
        p_no_meta = SimpleNamespace(
            id=99, valid=True, faction="Faction2", attributes={"InfantryCompanyStormtrooperCount": 2.0}, states=None
        )
        lim_abs, reason_abs = deployment.company_reinforcement_limit(p_no_meta, "COMPANY_INFANTRY_GERMAN_STORMTROOPER")
        self.assertEqual((lim_abs, reason_abs), (0, "DIRECT_PLACE_FAILED_TECH_METADATA_ABSENT"))
        self.assertEqual(deployment.company_reinforcement_limit(p_no_meta, "COMPANY_INFANTRY_GERMAN")[0], 30)

        # Verify translated origin, neutral raw owner 1 distinct from players, mixed owners, and real-only states.
        world_tr = _StubDeployWorld(real_maps.synthetic_battlefield_map("translated-test"))
        world_tr.playable_bounds = (-12000.0, 2000.0, 12000.0, 14000.0)
        world_tr.objects[501] = SimpleNamespace(
            id=501, valid=True, owner_id=10, obj_type="Structure_Faction2_HQ_00_Spawn_Object", y=12500.0, states={"HQ"}
        )
        world_tr.objects[502] = SimpleNamespace(
            id=502, valid=True, owner_id=20, obj_type="Structure_Faction1_HQ_00_Spawn_Object", y=3500.0, states={"HQ"}
        )
        world_tr.objects[503] = SimpleNamespace(
            id=503,
            valid=True,
            owner_id=10,
            obj_type="CAPTURABLE_STRATEGIC_LOCATION_MARKER",
            y=10500.0,
            states={"CapturePoint"},
        )
        deployment.apply_real_only_object_states(world_tr)
        self.assertNotIn("HQ", world_tr.objects[501].states)
        self.assertIn("HeadQuarters", world_tr.objects[501].states)
        self.assertNotIn("CapturePoint", world_tr.objects[503].states)
        self.assertIn("ScoreTrackCapturePoint", world_tr.objects[503].states)

        # Neutral raw owner 1 on both flanks (distinct from sim players 10 and 20).
        for eid, owner, x, y, edge in (
            (601, 1, -11000.0, 11500.0, "west"),
            (602, 1, 11000.0, 11500.0, "east"),
            (603, 1, -11000.0, 4500.0, "west"),
            (604, 1, 11000.0, 4500.0, "east"),
        ):
            world_tr.objects[eid] = SimpleNamespace(
                id=eid,
                name=f"MAG_{eid}",
                obj_type=deployment.MAGNET_OBJ_TYPE,
                owner_id=owner,
                x=x,
                y=y,
                entrance_edge=edge,
                valid=True,
                states={deployment.MAGNET_STATE},
            )
        self.assertEqual(sorted(e.obj_id for e in deployment.owner_entrances(world_tr, 10)), [601, 602])
        self.assertEqual(sorted(e.obj_id for e in deployment.owner_entrances(world_tr, 20)), [603, 604])

        # Even if a player has raw ID 1 matching neutral magnets, geometric midpoint filter keeps only own side.
        world_tr.objects[501].owner_id = 1
        self.assertEqual(sorted(e.obj_id for e in deployment.owner_entrances(world_tr, 1)), [601, 602])

        # Mixed owners: player 10 owns one north magnet while neutral owns the other; enemy-side excluded.
        world_tr.objects[501].owner_id = 10
        world_tr.objects[601].owner_id = 10
        world_tr.objects[603].owner_id = 10
        self.assertEqual(sorted(e.obj_id for e in deployment.owner_entrances(world_tr, 10)), [601, 602])

    def test_nearest_passable_point_nudges_tanks_out_of_blocking_woods(self):
        bmap = real_maps.synthetic_battlefield_map(
            "wood-test", woods=(real_maps.WoodCopse(1000.0, 3000.0, 600.0, True),)
        )
        world = _StubDeployWorld(bmap)
        ok, px, py = deployment.nearest_passable_point(world, "TankPassability", 1050.0, 3050.0)
        self.assertTrue(ok)
        self.assertFalse(bmap.in_woods(px, py, blocking_only=True))

        # Pre-battle ground clamp from enemy half stays on owner half and clear of centerline blocking woods.
        bmap_mid = real_maps.synthetic_battlefield_map(
            "wood-mid-test", woods=(real_maps.WoodCopse(0.0, 220.0, 500.0, True),)
        )
        world_mid = _StubDeployWorld(bmap_mid)
        world_mid.objects[1] = SimpleNamespace(id=1, valid=True, owner_id=10, y=8000.0, states={"HQ"})
        gx, gy = deployment.resolve_prebattle_ground_xy(world_mid, 10, 0.0, -4000.0, is_tank=True)
        self.assertGreaterEqual(gy, deployment.LEGAL_HALF_MARGIN_U)
        self.assertFalse(bmap_mid.in_woods(gx, gy, blocking_only=True))


@unittest.skipUnless(HAS_SIM_RUNTIME, "requires private sim.attack runtime")
class DeploymentRealSimIntegrationTest(unittest.TestCase):
    def test_real_host_lua_prebattle_direct_garrison_and_battle_edge_entrances(self):
        rt = attack_ab.load_sim_runtime()
        paths = attack_ab.configure_sim_paths(rt.paths_cls, attack_ab.REPO_LUA, None)
        spec = rt.scen_mod.AttackScenarioSpec(
            scenario_id="deploy_contract_real",
            seed=77,
            archetype="fortified_wire_belt",
            battle_duration_s=30.0,
            prebattle_offset_s=0.0,
            ai_currency=800.0,
            ai_regular_stock=2,
            ai_stormtrooper_stock=0,
            ai_tank_stock=1,
            ai_heavy_arty_count=1,
            ai_light_arty_count=1,
            has_ai_balloon=False,
            has_late_war_tech=False,
            weak_flank="none",
            wire_density="light",
            use_razorwire=False,
            concrete_turrets=False,
            has_at_turret=False,
            has_decoy_rear_turret=False,
            enemy_air_missions=False,
            enemy_arty_interval_s=1e9,
            always_visible=False,
            vision_radius=3200.0,
            ai_faction="Faction2",
        )
        h = rt.scen_mod.build_attack_world(
            spec, difficulty=2, apply_stock_difficulty_cheats=False, enable_reserve_shift=False
        )
        bmap = real_maps.load_battlefield_map("provins-d2")
        real_maps.apply_real_map(h, bmap, modtools_lua=getattr(paths, "modtools_lua", None), duel=True)
        w = h.world
        for player in (h.ai_player, h.human_player):
            for tr in w.objects.values():
                if not tr.valid or tr.owner_id != player.id or tr.classification != "Building":
                    continue
                if tr.max_occupation <= 0 or "HQ" in tr.states:
                    continue
                expected = sorted(
                    c.id for c in w.objects.values() if c.valid and getattr(c, "occupied_trench_id", None) == tr.id
                )
                self.assertEqual(sorted(tr.occupants), expected)
                self.assertEqual(w.get_trench_occupation(tr.id, player.id), len(expected))
        sim_truth.install_world_truth(w)
        cmd_cls = replay.make_commander_host_class(rt)
        host = cmd_cls(w, paths=paths, seed=77, extra_user_paths=[paths.v2_lua])
        sim_truth.wrap_host_truth(host)

        # Verify Lua discovers all 4 North edge entrances via both Collect_Player_Objects and Collect_Objects_By_Type.
        p_ref = host.ref(h.ai_player.id)
        pg = host._pglua_cache["Libs.PGGame"]
        ps = host._pglua_cache["Libs.PGServer"]
        by_type = pg["Collect_Objects_By_Type"](pg["Create_ObjectSet"](), deployment.MAGNET_OBJ_TYPE)
        all_mags = list(pg["ObjectSet_As_Table"](by_type).values())
        self.assertEqual(len(all_mags), len(bmap.north_entrances) + len(bmap.south_entrances))
        by_owner = pg["Collect_Player_Objects"](pg["Create_ObjectSet"](), p_ref)
        own_mags = [
            ref
            for ref in pg["ObjectSet_As_Table"](by_owner).values()
            if pg["Get_Object_Type_Name"](ref) == deployment.MAGNET_OBJ_TYPE
        ]
        self.assertEqual(len(own_mags), len(bmap.north_entrances))

        # Pre-battle direct placement into a fresh trench + pool limit decrement.
        tr = w.add_trench(
            name="JUMP_OFF_EAST",
            obj_type="FIRING_TRENCH_BASIC_00",
            owner_id=h.ai_player.id,
            x=6000.0,
            y=2400.0,
            max_occupation=TRENCH_CAP,
        )
        lim0, _ = ps["Get_Company_Reinforcement_Limit"](p_ref, "COMPANY_INFANTRY_GERMAN")
        self.assertEqual(lim0, EXPECTED_LIMIT_BEFORE)
        fail = host.lua.table()
        co_ref = ps["Create_Reinforcement"](p_ref, "COMPANY_INFANTRY_GERMAN", 0.0, 0.0, host.ref(tr.id), fail)
        self.assertIsNotNone(co_ref)
        co = host.obj(co_ref)
        self.assertEqual(co.occupied_trench_id, tr.id)
        self.assertIsNone(co.order)
        lim1, _ = ps["Get_Company_Reinforcement_Limit"](p_ref, "COMPANY_INFANTRY_GERMAN")
        self.assertEqual(lim1, EXPECTED_LIMIT_AFTER)

        # In-battle reinforcement spawns at east edge magnet (11800, 3920), NOT HQ (-5260, 8420).
        w.game_phase = "GAME_PHASE_TACTICAL_BATTLE"
        reinf_ref = ps["Create_Reinforcement"](p_ref, "COMPANY_INFANTRY_GERMAN", 9000.0, 2000.0, None, fail)
        self.assertIsNotNone(reinf_ref)
        reinf = host.obj(reinf_ref)
        self.assertEqual((round(reinf.x), round(reinf.y)), (11800, 3920))
        self.assertIsNotNone(reinf.order)
        self.assertEqual(reinf.order.kind, "move")

    def test_translated_origin_prebattle_ground_clamping_uses_world_midpoint(self):
        bmap = SimpleNamespace(bounds_xy=((-5000.0, 2000.0), (5000.0, 14000.0)), woods=())
        hq_north = SimpleNamespace(
            id=1, owner_id=10, valid=True, classification="Building", obj_type="HQ", y=13000.0, states={"HeadQuarters"}
        )
        hq_south = SimpleNamespace(
            id=2, owner_id=11, valid=True, classification="Building", obj_type="HQ", y=3000.0, states={"HeadQuarters"}
        )
        world = SimpleNamespace(objects={1: hq_north, 2: hq_south}, _terrain_bmap=bmap)
        # Midpoint is y=8000: North half is [8200, 13800], South half is [2200, 7800].
        _nx, ny = deployment.resolve_prebattle_ground_xy(world, 10, 0.0, 4000.0)
        _sx, sy = deployment.resolve_prebattle_ground_xy(world, 11, 0.0, 12000.0)
        self.assertGreaterEqual(ny, 8200.0)
        self.assertLessEqual(ny, 13800.0)
        self.assertGreaterEqual(sy, 2200.0)
        self.assertLessEqual(sy, 7800.0)

    def test_real_only_states_preserves_hq_vision_cp_capture_and_trench_checks(self):
        rt = attack_ab.load_sim_runtime()
        world = rt.world_cls()
        world.enable_combat = True
        p_n = world.add_player(name="NORTH", team_id=0, faction="Faction2", is_human=False, currency=500.0)
        p_s = world.add_player(name="SOUTH", team_id=1, faction="Faction1", is_human=False, currency=500.0)
        hq_n = world.add_trench(
            name="HQ_N", obj_type="TRENCH_HQ_TRIANGLE_GERMAN", owner_id=p_n.id, x=0.0, y=5000.0, max_occupation=2
        )
        hq_n.states.add("HQ")
        cp = world.add_trench(name="CP_1", obj_type="CAPTURE_POINT", owner_id=p_s.id, x=0.0, y=0.0, max_occupation=0)
        cp.states.add("CapturePoint")
        cp.capture_owning_team = p_s.team_id
        cp.capture_progress = 0.0
        tr = world.add_trench(
            name="T_N", obj_type="FIRING_TRENCH_BASIC_00", owner_id=p_n.id, x=0.0, y=1500.0, max_occupation=2
        )
        co = world.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=p_n.id, x=0.0, y=100.0)
        trench_co = world.add_company(
            obj_type="COMPANY_INFANTRY_GERMAN", owner_id=p_n.id, x=0.0, y=1500.0, trench_id=tr.id
        )
        mg = world.add_turret(name="MG_S", obj_type="TRENCH_SPUR_MG_VICKERS_01", owner_id=p_s.id, x=0.0, y=-1500.0)
        mg.facing = 270.0  # connector south -> fires north at (0, 100)
        weapons.install_weapons(world)
        sim_truth.install_world_truth(world, real_only_states=True)
        world.begin_battle_phase()
        for _ in range(4):
            world.step_physics(0.5)
        for obj in world.objects.values():
            if obj.valid:
                self.assertNotIn("HQ", obj.states)
                self.assertNotIn("CapturePoint", obj.states)
                self.assertNotIn("UnderFire", obj.states)
        self.assertTrue(sim_truth.player_can_see_point(world, p_n.id, 0.0, 5200.0))
        self.assertTrue(sim_truth.is_in_firing_trench(trench_co, world.objects))
        self.assertGreater(cp.capture_progress, 0.0, f"CP capture must advance for {co.id} under real_only_states")
        summary = replay.battle_summary(world, [p_n, p_s], 0.0, [])
        self.assertEqual(len(summary["flags"]), 1)


if __name__ == "__main__":
    unittest.main()
