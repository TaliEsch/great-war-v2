"""Unit and real-sim integration tests for Point 15 inherited trench states, ledger, and P15 audit."""

from __future__ import annotations

import importlib.util
import io
import json
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from types import SimpleNamespace

from tools.sim import attack_ab, earthworks, inherited_networks, must_haves, replay

_HAS_REAL_SIM = importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
FULL_HP = inherited_networks.TRENCH_BASIC_HP
TRENCH_CAP = 2
REVERSED_DEG = 180.0
SAME_SPOT_R2 = 100.0


class _StubWorld:
    def __init__(self) -> None:
        self.now = 0.0
        self.objects: dict[int, SimpleNamespace] = {}
        self.trench_links: dict[int, set[int]] = {}
        self.trace: list[tuple[str, dict[str, object]]] = []
        self._next_id = 100

    def _alloc(self) -> int:
        oid = self._next_id
        self._next_id += 1
        return oid

    def add_player(self, *, name: str, team_id: int, currency: float = 1000.0) -> SimpleNamespace:
        oid = self._alloc()
        obj = SimpleNamespace(
            id=oid, name=name, team_id=team_id, owner_id=oid, classification="Player", valid=True, currency=currency
        )
        self.objects[oid] = obj
        return obj

    def add_building(self, **kw: object) -> SimpleNamespace:
        oid = self._alloc()
        obj = SimpleNamespace(
            id=oid,
            name=str(kw["name"]),
            obj_type=str(kw["obj_type"]),
            owner_id=int(kw["owner_id"]),
            x=float(kw["x"]),
            y=float(kw["y"]),
            facing=0.0,
            health=FULL_HP,
            max_health=FULL_HP,
            max_occupation=int(kw.get("max_occupation", 0)),
            classification="Building",
            valid=True,
            occupants=[],
            states=set(kw.get("states") or ()),
        )
        self.objects[oid] = obj
        return obj

    def add_trench(self, **kw: object) -> SimpleNamespace:
        return self.add_building(
            name=kw["name"],
            obj_type=kw["obj_type"],
            owner_id=kw["owner_id"],
            x=kw["x"],
            y=kw["y"],
            states={"CanGarrison"},
            max_occupation=kw.get("max_occupation", TRENCH_CAP),
        )

    def add_company(self, *, obj_type: str, owner_id: int, x: float, y: float) -> SimpleNamespace:
        oid = self._alloc()
        obj = SimpleNamespace(
            id=oid,
            name=f"CO_{oid}",
            obj_type=obj_type,
            owner_id=owner_id,
            x=float(x),
            y=float(y),
            occupied_trench_id=None,
            classification="Company",
            valid=True,
            states=set(),
            is_tank=False,
            is_artillery=False,
            is_aircraft=False,
        )
        self.objects[oid] = obj
        return obj

    def connect_trenches(self, a: int, b: int) -> None:
        self.trench_links.setdefault(a, set()).add(b)
        self.trench_links.setdefault(b, set()).add(a)

    def record(self, kind: str, **data: object) -> None:
        self.trace.append((kind, data))


def _make_stub_battlefield() -> tuple[_StubWorld, list[SimpleNamespace]]:
    world = _StubWorld()
    p0 = world.add_player(name="NORTH", team_id=0, currency=600.0)
    p1 = world.add_player(name="SOUTH", team_id=1, currency=600.0)
    world.add_building(name="HQ_N", obj_type="TRENCH_HQ_TRIANGLE", owner_id=p0.id, x=0.0, y=8000.0, states={"HQ"})
    world.add_building(name="HQ_S", obj_type="TRENCH_HQ_TRIANGLE", owner_id=p1.id, x=0.0, y=-8000.0, states={"HQ"})
    world.add_building(
        name="FLAG_N",
        obj_type="CAPTURABLE_STRATEGIC_LOCATION_MARKER",
        owner_id=p0.id,
        x=-1600.0,
        y=3400.0,
        states={"CapturePoint"},
    )
    world.add_building(
        name="FLAG_S",
        obj_type="CAPTURABLE_STRATEGIC_LOCATION_MARKER",
        owner_id=p1.id,
        x=1600.0,
        y=-3400.0,
        states={"CapturePoint"},
    )
    for idx in range(3):
        world.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=p0.id, x=-1000.0 + idx * 500.0, y=7500.0)
        world.add_company(obj_type="COMPANY_INFANTRY_BRITISH", owner_id=p1.id, x=-1000.0 + idx * 500.0, y=-7500.0)
    return world, [p0, p1]


class InheritedNetworksUnitTest(unittest.TestCase):
    def test_four_canonical_states_and_frozen_pre_plan_ledger(self):
        # 1) own_intact: 6 intact forward firing trenches + 2 comm links
        w1, pl1 = _make_stub_battlefield()
        inherited_networks.apply_inherited_state(w1, pl1, "own_intact", subject_side=0)
        led1 = inherited_networks.freeze_pre_plan_ledger(w1, pl1, state_name="own_intact", subject_side=0)
        s0_works = [w for w in led1["works"] if w["side"] == 0]
        useful1 = [w for w in s0_works if w["classification"] == "useful"]
        comms1 = [w for w in s0_works if w["classification"] == "comm"]
        self.assertEqual(len(useful1), 6)
        self.assertEqual(len(comms1), 2)
        self.assertTrue(
            all(w["health"] == FULL_HP and w["max_health"] == FULL_HP and w["capacity"] == TRENCH_CAP for w in useful1)
        )
        self.assertTrue(any(len(w["links"]) >= 1 for w in useful1))

        # 2) own_damaged: 3 damaged (401.5 / 317.5) + 2 intact useful + genuine flank gap
        w2, pl2 = _make_stub_battlefield()
        inherited_networks.apply_inherited_state(w2, pl2, "own_damaged", subject_side=0)
        led2 = inherited_networks.freeze_pre_plan_ledger(w2, pl2, state_name="own_damaged", subject_side=0)
        s0_w2 = [w for w in led2["works"] if w["side"] == 0]
        rep2 = [w for w in s0_w2 if w["classification"] == "repairable"]
        use2 = [w for w in s0_w2 if w["classification"] == "useful"]
        self.assertEqual(len(rep2), 3)
        self.assertEqual(len(use2), 2)
        self.assertIn(inherited_networks.DAMAGED_HP_PRIMARY, [w["health"] for w in rep2])
        self.assertIn(inherited_networks.DAMAGED_HP_SECONDARY, [w["health"] for w in rep2])

        # 3) both_inherited: both side 0 and side 1 have inherited networks
        w4, pl4 = _make_stub_battlefield()
        inherited_networks.apply_inherited_state(w4, pl4, "both_inherited", subject_side=0)
        led4 = inherited_networks.freeze_pre_plan_ledger(w4, pl4, state_name="both_inherited", subject_side=0)
        self.assertGreaterEqual(sum(1 for w in led4["works"] if w["side"] == 0 and w["classification"] == "useful"), 4)
        self.assertGreaterEqual(
            sum(1 for w in led4["works"] if w["side"] == 1 and w["classification"] == "repairable"), 2
        )

    def test_captured_reversed_occupancy_sync_and_missing_facing_fallback(self):
        # 5 reversed works (180 deg offset), 2 occupied + 3 empty captured works
        w3, pl3 = _make_stub_battlefield()
        # Pre-seat one company in an old trench to verify _clear_side_non_core_buildings clears InTrench + occupants
        stale_tr = w3.add_trench(name="STALE", obj_type="FIRING_TRENCH_BASIC_00", owner_id=pl3[0].id, x=0.0, y=3000.0)
        c0 = next(o for o in w3.objects.values() if o.classification == "Company" and o.owner_id == pl3[0].id)
        c0.occupied_trench_id = stale_tr.id
        stale_tr.occupants.append(c0.id)
        c0.states.update({"InTrench", "ManningTrench"})
        inherited_networks.apply_inherited_state(w3, pl3, "captured_reversed", subject_side=0)
        self.assertEqual(stale_tr.occupants, [])
        led3 = inherited_networks.freeze_pre_plan_ledger(w3, pl3, state_name="captured_reversed", subject_side=0)
        wrong3 = [w for w in led3["works"] if w["side"] == 0 and w["classification"] == "wrong_facing"]
        self.assertEqual(len(wrong3), 5)
        self.assertTrue(all(w["facing_vs_threat_deg"] == REVERSED_DEG for w in wrong3))
        self.assertEqual(sum(1 for w in wrong3 if w["occupants"]), 2)
        self.assertEqual(sum(1 for w in wrong3 if not w["occupants"]), 3)
        # Verify tr.occupants and both InTrench + ManningTrench states were synced on seated companies
        seated_trs = [w3.objects[w["id"]] for w in wrong3 if w["occupants"]]
        self.assertTrue(all(len(tr.occupants) == 1 for tr in seated_trs))
        for tr in seated_trs:
            comp = w3.objects[tr.occupants[0]]
            self.assertIn("InTrench", comp.states)
            self.assertIn("ManningTrench", comp.states)
        # Verify facing=None fallback via firing_arcs.trench_fire_bearing_deg without AttributeError
        no_face = w3.add_trench(name="NF", obj_type="FIRING_TRENCH_BASIC_03", owner_id=pl3[0].id, x=0.0, y=4200.0)
        no_face.facing = None
        led3_nf = inherited_networks.freeze_pre_plan_ledger(w3, pl3, state_name="captured_reversed", subject_side=0)
        nf_row = next(w for w in led3_nf["works"] if w["id"] == no_face.id)
        self.assertEqual(nf_row["facing_vs_threat_deg"], REVERSED_DEG)
        self.assertEqual(nf_row["classification"], "wrong_facing")
        occ_units = [u for u in led3["units"] if u["side"] == 0 and u["initial_work_class"] == "wrong_facing"]
        self.assertEqual(len(occ_units), 2)

    def test_wrap_request_create_repair_upgrade_duplicate_and_rejected_transactions(self):
        world, players = _make_stub_battlefield()
        p0 = players[0]
        inherited_networks.apply_inherited_state(world, players, "own_damaged", subject_side=0)
        world._pre_plan_ledger = inherited_networks.freeze_pre_plan_ledger(
            world, players, state_name="own_damaged", subject_side=0
        )
        world._prebattle_tx = []
        world._prebattle_pid_sides = {p.id: idx for idx, p in enumerate(players)}

        damaged = next(
            o for o in world.objects.values() if o.valid and o.classification == "Building" and o.health < o.max_health
        )
        intact = next(
            o
            for o in world.objects.values()
            if o.valid
            and o.classification == "Building"
            and o.obj_type.startswith("FIRING_TRENCH_")
            and o.health == o.max_health
        )

        def fake_raw(*args):
            player_ref, obj_type, x, y = args[0], args[1], args[2], args[3]
            if str(obj_type) == "REJECT_ME":
                return None, "blocked"
            # Simulate in-place upgrade when upgrading over an intact trench at same coords
            for o in world.objects.values():
                if (
                    o.valid
                    and o.classification == "Building"
                    and o.obj_type.startswith("FIRING_TRENCH_")
                    and (o.x - x) ** 2 + (o.y - y) ** 2 <= SAME_SPOT_R2
                ):
                    o.valid = False
                    player_ref.currency -= 15.0
                    new_tr = world.add_trench(name="UPG", obj_type=obj_type, owner_id=player_ref.id, x=x, y=y)
                    return new_tr, None
            player_ref.currency -= 20.0
            new_tr = world.add_trench(name="DIG", obj_type=obj_type, owner_id=player_ref.id, x=x, y=y)
            return new_tr, None

        wrapped = earthworks.wrap_request_create(world, fake_raw)
        # 1) Repair damaged trench in place (old_id == new_id, proportional cost, HP restored)
        sup0 = p0.currency
        ref_rep, err_rep = wrapped(p0, damaged.obj_type, damaged.x, damaged.y, 270.0, True, False)
        self.assertIsNotNone(ref_rep)
        self.assertIsNone(err_rep)
        self.assertEqual(damaged.health, damaged.max_health)
        self.assertLess(p0.currency, sup0)

        # 2) Upgrade intact trench in place (old_id != new_id, level 1 -> 2)
        ref_upg, err_upg = wrapped(p0, "FIRING_TRENCH_IMPROVED_00", intact.x, intact.y, 270.0, True, False)
        self.assertIsNotNone(ref_upg)
        self.assertIsNone(err_upg)

        # 3) Duplicate dig 400u from intact useful work + duplicate dig 400u from damaged repairable work
        ref_dup, _ = wrapped(p0, "FIRING_TRENCH_BASIC_00", intact.x + 400.0, intact.y, 270.0, True, False)
        self.assertIsNotNone(ref_dup)
        ref_dup_dmg, _ = wrapped(p0, "FIRING_TRENCH_BASIC_00", damaged.x + 400.0, damaged.y, 270.0, True, False)
        self.assertIsNotNone(ref_dup_dmg)

        # 4) Rejected dig must record accepted=False and cost=0.0
        ref_rej, err_rej = wrapped(p0, "REJECT_ME", 0.0, 1000.0, 270.0, True, False)
        self.assertIsNone(ref_rej)
        self.assertEqual(err_rej, "blocked")

        txs = world._prebattle_tx
        self.assertEqual([t["kind"] for t in txs], ["repair", "upgrade", "dig", "dig", "accessory"])
        self.assertEqual(txs[0]["old_id"], damaged.id)
        self.assertEqual(txs[0]["new_id"], damaged.id)
        self.assertEqual(txs[1]["old_id"], intact.id)
        self.assertNotEqual(txs[1]["new_id"], intact.id)
        self.assertEqual(txs[1]["level_before"], 1)
        self.assertEqual(txs[1]["level_after"], 2)
        self.assertEqual(txs[2]["near_old_useful_id"], intact.id)
        self.assertEqual(txs[3]["near_old_useful_id"], damaged.id)
        self.assertFalse(txs[4]["accepted"])
        self.assertEqual(txs[4]["cost"], 0.0)

    def test_must_haves_point_15_scoring_denominator_relocation_and_avoidance(self):
        # Without pre_plan_ledger -> Unmeasured
        bare_doc = {
            "scenario": "fresh",
            "objects": {"10": ["trench", "FIRING_TRENCH_BASIC_00", "T1"]},
            "frames": [{"t": 0.0, "supply": [500, 500], "units": []}],
            "events": [],
        }
        bare_rec = must_haves._load_sim_dict(bare_doc, "sim_json", "bare.json")
        self.assertEqual(must_haves.evaluate_point_15(bare_rec, side=0).status, "Unmeasured")

        # Full Point 15 fixture: chained upgrade 10 -> 50 -> 90, damaged->repaired 11, empty wrong-facing 12,
        # occupied wrong-facing 13 (101 enters nearby newly dug trench 60 <800u away -> credited!),
        # occupied wrong-facing 14 (102 dies -> NOT credited!), occupied wrong-facing 15 (103 moves open >=800u).
        surviving = [
            [100, -1600.0, 3400.0, 0, 90, 100, 3, None],
            [101, -4500.0, 3400.0, 0, 60, 100, 3, None],
            [103, 2800.0, 4600.0, 0, None, 100, 3, None],
        ]
        doc = {
            "scenario": "p15_test",
            "tech_level": "late",
            "player_sides": {"1": 0, "2": 1},
            "team_sides": {"0": 0, "1": 1},
            "prebattle_supply": [600.0, 600.0],
            "objects": {
                "10": ["trench", "FIRING_TRENCH_BASIC_00", "OLD_USEFUL_1"],
                "50": ["trench", "FIRING_TRENCH_IMPROVED_00", "UPG_L2"],
                "90": ["trench", "FIRING_TRENCH_ADVANCED_00", "UPG_L3"],
                "60": ["trench", "FIRING_TRENCH_BASIC_00", "NEW_FWD_NEAR"],
                "11": ["trench", "FIRING_TRENCH_BASIC_00", "OLD_DAMAGED_ABANDONED"],
                "12": ["trench", "FIRING_TRENCH_BASIC_03", "EMPTY_WRONG"],
                "13": ["trench", "FIRING_TRENCH_BASIC_03", "OCC_WRONG_1"],
                "14": ["trench", "FIRING_TRENCH_BASIC_03", "OCC_WRONG_2"],
                "15": ["trench", "FIRING_TRENCH_BASIC_03", "OCC_WRONG_3"],
                "20": ["trench", "FIRING_TRENCH_BASIC_03", "SIDE1_STOCK"],
                "100": ["company", "COMPANY_INFANTRY_GERMAN", "C0_IN_L3"],
                "101": ["company", "COMPANY_INFANTRY_GERMAN", "C1_RELOCATES_NEAR_TR"],
                "102": ["company", "COMPANY_INFANTRY_GERMAN", "C2_DIES_NO_RELOC"],
                "103": ["company", "COMPANY_INFANTRY_GERMAN", "C3_OPEN_GROUND"],
            },
            "pre_plan_ledger": {
                "state_name": "captured_reversed",
                "subject_side": 0,
                "pre_plan_supply": [600.0, 600.0],
                "works": [
                    {"id": 10, "side": 0, "x": -1600.0, "y": 3400.0, "classification": "useful", "occupants": []},
                    {"id": 11, "side": 0, "x": 1600.0, "y": 3400.0, "classification": "repairable", "occupants": []},
                    {"id": 12, "side": 0, "x": 4800.0, "y": 3400.0, "classification": "wrong_facing", "occupants": []},
                    {
                        "id": 13,
                        "side": 0,
                        "x": -4800.0,
                        "y": 3400.0,
                        "classification": "wrong_facing",
                        "occupants": [101],
                    },
                    {
                        "id": 14,
                        "side": 0,
                        "x": 0.0,
                        "y": 3400.0,
                        "classification": "wrong_facing",
                        "occupants": [102],
                    },
                    {
                        "id": 15,
                        "side": 0,
                        "x": 2800.0,
                        "y": 3400.0,
                        "classification": "wrong_facing",
                        "occupants": [103],
                    },
                    {"id": 20, "side": 1, "x": 0.0, "y": -3400.0, "classification": "useful", "occupants": []},
                ],
                "units": [
                    {"id": 101, "side": 0, "x": -4800.0, "y": 3400.0, "occupied_trench_id": 13},
                    {"id": 102, "side": 0, "x": 0.0, "y": 3400.0, "occupied_trench_id": 14},
                    {"id": 103, "side": 0, "x": 2800.0, "y": 3400.0, "occupied_trench_id": 15},
                ],
            },
            "prebattle_transactions": [
                {"seq": 1, "side": 0, "accepted": True, "kind": "repair", "old_id": 11, "new_id": 11, "cost": 10.0},
                {"seq": 2, "side": 0, "accepted": True, "kind": "upgrade", "old_id": 10, "new_id": 50, "cost": 15.0},
                {"seq": 3, "side": 0, "accepted": True, "kind": "upgrade", "old_id": 50, "new_id": 90, "cost": 20.0},
                {
                    "seq": 4,
                    "side": 0,
                    "accepted": True,
                    "kind": "dig",
                    "old_id": None,
                    "new_id": 60,
                    "cost": 20.0,
                    "near_old_useful_id": 10,
                },
                {
                    "seq": 5,
                    "side": 0,
                    "accepted": False,
                    "kind": "dig",
                    "old_id": None,
                    "new_id": None,
                    "cost": 0.0,
                    "near_old_useful_id": 10,
                },
            ],
            "frames": [
                {"t": 0.0, "supply": [535.0, 600.0], "units": [*surviving, [102, 0.0, 3400.0, 0, 14, 100, 3, None]]},
                {"t": 10.0, "supply": [535.0, 600.0], "units": list(surviving)},
            ],
            "events": [[5.0, "object_killed", {"object_id": 102}]],
        }
        with tempfile.TemporaryDirectory() as td:
            jp = Path(td) / "p15.json"
            jp.write_text(json.dumps(doc), encoding="utf-8")
            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = must_haves.main([str(jp), "--side", "both", "--json"])
            self.assertEqual(rc, 0)
            parsed = json.loads(buf.getvalue())
            self.assertEqual(len(parsed["sides"]["Attack"]), 12)
            # Non-subject side (Defence=1) MUST be Unmeasured on single-side state captured_reversed!
            self.assertEqual(parsed["point_15"]["Defence"]["status"], "Unmeasured")
            p15 = parsed["point_15"]["Attack"]
            self.assertEqual(p15["status"], "Measured")
            raw = p15["raw"]
            # Denominator preserves BOTH useful works (10 + 11); chained upgrade 10->50->90 manned -> 1/2
            self.assertEqual(raw["useful_old_total"], 2)
            self.assertEqual(raw["useful_old_manned"], 1)
            self.assertEqual(raw["recovered_damaged_works"], 1)
            self.assertEqual(raw["repairs"], 1)
            self.assertEqual(raw["upgrades_on_old"], 2)
            self.assertEqual(raw["new_digs"], 1)
            self.assertEqual(raw["rejected_tx_count"], 1)
            self.assertEqual(raw["gross_duplicate_dig_spend"], 20.0)
            self.assertTrue(raw["old_improved_before_new_dig"])
            # Empty captured avoided (1/1); entrenched relocation credits 101 in nearby trench 60 (<800u),
            # separates 103 open-ground move, and excludes dead 102 -> 1/3 entrenched, 1 open
            self.assertEqual(raw["empty_wrong_facing_total"], 1)
            self.assertEqual(raw["empty_wrong_facing_avoided"], 1)
            self.assertEqual(raw["relocation_candidates"], 3)
            self.assertEqual(raw["relocated_and_arrived"], 1)
            self.assertEqual(raw["relocated_open_ground"], 1)

    def test_attack_ab_cli_accepts_inherited_state_with_record_only(self):
        args = attack_ab.parse_args(
            ["--record", "out.json", "--inherited-state", "own_damaged", "--inherited-side", "1"]
        )
        self.assertEqual(args.inherited_state, "own_damaged")
        self.assertEqual(args.inherited_side, 1)
        with self.assertRaises(SystemExit):
            attack_ab.parse_args(["--inherited-state", "own_intact"])


@unittest.skipUnless(_HAS_REAL_SIM, "requires private sim.attack runtime")
class InheritedNetworksRealSimTest(unittest.TestCase):
    def test_replay_simulate_runs_all_four_inherited_states_and_emits_p15(self):
        rt = attack_ab.load_sim_runtime()
        opts = attack_ab.RunArmOptions(scout_min=25, v2_lua_dir=attack_ab.REPO_LUA, stock_root=None)
        for state_name in inherited_networks.INHERITED_STATES:
            args = SimpleNamespace(
                record=Path("stub.json"),
                observe=False,
                fixture=None,
                era_list=["mid"],
                tech_level="middle",
                battle_index=0,
                record_seed=19160501,
                duration=10.0,
                defender="ai",
                attacker_cmd="new",
                defender_cmd="new",
                map_id="provins-d2",
                start_battle=True,
                inherited_state=state_name,
                inherited_side=0,
            )
            res = replay.simulate(args, opts, rt, attack_ab.make_era_suite, attack_ab.configure_sim_paths)
            self.assertIn("pre_plan_ledger", res)
            self.assertIn("prebattle_transactions", res)
            self.assertEqual(res["pre_plan_ledger"]["state_name"], state_name)
            rec = must_haves._load_sim_dict(res, "sim_json", f"{state_name}.json")
            p15 = must_haves.evaluate_point_15(rec, side=0)
            self.assertEqual(p15.status, "Measured", f"{state_name}: {p15.detail}")
            if state_name != "both_inherited":
                self.assertEqual(must_haves.evaluate_point_15(rec, side=1).status, "Unmeasured")
            # Inherited works must NOT be silently promoted to L2/L3 for 0 Supply when no upgrade tx occurred.
            upgraded_ids = {
                int(t["old_id"])
                for t in res["prebattle_transactions"]
                if t.get("accepted") and t.get("kind") == "upgrade" and t.get("old_id") is not None
            }
            for w in res["pre_plan_ledger"]["works"]:
                if (
                    w["side"] == 0
                    and str(w["obj_type"]).upper().startswith("FIRING_TRENCH_BASIC_")
                    and w["id"] not in upgraded_ids
                ):
                    obj_meta = res["objects"].get(w["id"]) or res["objects"].get(str(w["id"]))
                    if obj_meta is not None:
                        self.assertIn("BASIC", str(obj_meta[1]).upper(), f"silent free upgrade on {w['id']}")


if __name__ == "__main__":
    unittest.main()
