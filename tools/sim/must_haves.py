"""Unified recording evidence extractor measuring AI-MUST-HAVES points 1 to 12.

Accepts ANY battle recording and extracts objective measurements for `AI-MUST-HAVES.md`:
  - Simulator JSON recordings (`tools/sim/replay.py --record out.json`)
  - Simulator HTML clips (`tools/sim/replay.html` with embedded `const data={...};`)
  - Real-game loader logs (`step4-*.log` carrying `V2REC|v1` + `entrance`/`reinforcement` lines)

Evidence extractor ONLY — never assigns automated `Yes`/`No` verdicts (Prep alone sets final
values in `AI-MUST-HAVES.md`). Strictly separates `Measured` from `Unmeasured` when an opportunity
did not occur or required telemetry is absent, reports map-edge arrival separately from
nearest-to-requested-objective routing, preserves raw requested objective vs chosen entrance
coordinates separately to prevent circular scoring, and prints order-kind counts (`attack`,
`move`, `garrison`, `retreat`).

Usage:
    python3 -m tools.sim.must_haves path/to/recording.html
    python3 -m tools.sim.must_haves path/to/step4-712.log --battle V2_TEST_RIVER_A --side 1
"""

from __future__ import annotations

import argparse
import json
import math
import re
from dataclasses import dataclass, field
from pathlib import Path
from types import SimpleNamespace
from typing import Any

if __package__:
    from . import firing_arcs
else:
    import firing_arcs

HTML_DATA_RE = re.compile(r"const\s+data\s*=\s*(\{.*?\})\s*;\s*\n", re.S)
LOG_MSG_RE = re.compile(r"msg=(V2R\w+\|.*)")

SIDE_NAMES: dict[int, str] = {0: "Attack", 1: "Defence"}
FLAG_HOLD_RADIUS_U = 2200.0
COUNTERATTACK_WINDOW_S = 60.0
EDGE_SPAWN_TOL_U = 1400.0
FRONT_DEPTH_BAND_U = 2200.0
CROSS_CLUSTER_DT_S = 5.0
CROSS_CLUSTER_DX_U = 1200.0
MIN_GROUP_SIZE = 3
STRIKE_TIMING_PRE_S = 15.0
STRIKE_TIMING_POST_S = 10.0
STRIKE_PROX_U = 1800.0
HQ_SPAWN_RADIUS_U = 900.0
MAP_EDGE_FALLBACK_BAND_U = 1600.0
FLANK_AXIS_MAX_OFFSET_DEG = 65.0
FAILING_LOSS_THRESHOLD = 5
OPEN_LINE_PROBE_RADIUS_U = 2600.0
MIN_TRENCH_UPGRADE_SUPPLY = 150.0
TRENCH_SLOT_DEFAULT = 2
BUNKER_SLOT_DEFAULT = 5
MIN_LOG_PARTS = 6
MIN_LOG_EVENT_PARTS = 12
MIN_SAMPLE_PARTS = 8
MIN_V2REC_D_PARTS = 11
MIN_V2REC_FACING_IDX = 14
MIN_V2REC_U_PARTS = 10
MIN_V2REC_T_PARTS = 11
MIN_V2REC_C_PARTS = 13
MIN_V2REC_H_PARTS = 15
MIN_U_FIELDS = 5
META_NAME_IDX = 2
UNIT_ROW_MIN_LEN = 6
ORDER_FIELD_IDX = 7
TRENCH_PAIR_LEN = 2
OWN_HALF_PROBE_Y_U = 1500.0
ENTRANCE_SPAN_MIN_Y_U = 2000.0

_TYPE_CLASS_RULES: tuple[tuple[tuple[str, ...], str], ...] = (
    (("HQ", "COMMAND_TRNCH"), "HQ"),
    (("CAPTURABLE", "STRATEGIC_LOCATION", "FLAG"), "flag"),
    (("REINFORCEMENT_SPAWN_POINT",), "entrance"),
    (("BARBWIRE", "BARB_WIRE", "RAZORWIRE"), "wire"),
    (("MORTAR",), "mortar"),
    (("SPUR_MG", "TURRET_MG", "MACHINE_GUN"), "mg"),
    (("CANNON", "ARTILLERY", "ARTY", "FIELD_GUN"), "gun"),
    (("BALLOON",), "balloon"),
    (("AIRCRAFT",), "plane"),
    (("TANK",), "tank"),
    (("COMPANY",), "company"),
    (("TRENCH", "BUNKER"), "trench"),
)

MUST_HAVE_TITLES: dict[int, str] = {
    1: "Companies stand in the trenches at second 0",
    2: "Reinforcements enter at the map edge, at the entrance near the need",
    3: "Reserve trenches in triangles cover the trench in front",
    4: "Trench ends and flanks covered, forest and map edge watched",
    5: "A flag in our hands is never left empty",
    6: "A lost flag is retaken or sealed off",
    7: "Attack in groups with smoke, barrage and known machine guns held down",
    8: "A failing attack is called off",
    9: "The attacker also watches its own line, flexibly, no permanent garrison",
    10: "Troops fight from trenches, not in the open",
    11: "Machine guns, mortars, guns, tanks, aircraft are used sensibly",
    12: "Trench upgrades before the battle when they are available",
}


@dataclass
class BattleRecording:
    """Normalized representation of a simulator JSON/HTML recording or real-game loader log."""

    source_kind: str
    source_path: str
    battle_label: str
    tech_level: str | None = None
    map_bounds: tuple[tuple[float, float], tuple[float, float]] | None = None
    woods: tuple[tuple[float, float, float, bool], ...] = ()
    entrances: dict[int, list[tuple[int, float, float, str]]] = field(default_factory=lambda: {0: [], 1: []})
    objects: dict[int, dict[str, Any]] = field(default_factory=dict)
    trenches: dict[int, list[list[float]]] = field(default_factory=dict)
    frames: list[dict[str, Any]] = field(default_factory=list)
    events: list[tuple[float, str, dict[str, Any]]] = field(default_factory=list)
    capabilities: set[str] = field(default_factory=set)
    side_labels: dict[int, str] = field(default_factory=lambda: dict(SIDE_NAMES))


@dataclass(frozen=True)
class MustHaveRow:
    """Single audited row for points 1 to 12."""

    num: int
    side: int
    side_label: str
    title: str
    status: str  # "Measured" | "Unmeasured" (Prep owns final Yes/No verdicts)
    detail: str
    raw: dict[str, Any]

    def to_dict(self) -> dict[str, Any]:
        return {
            "point": self.num,
            "side": self.side,
            "side_label": self.side_label,
            "title": self.title,
            "status": self.status,
            "detail": self.detail,
            "raw": self.raw,
        }


def _classify_type(obj_type: str) -> str:
    up = str(obj_type or "").upper()
    for tokens, label in _TYPE_CLASS_RULES:
        if any(tok in up for tok in tokens):
            return label
    return "structure"


def _max_occ_for_type(obj_type: str, kind: str) -> int:
    up = str(obj_type or "").upper()
    if kind == "HQ":
        return TRENCH_SLOT_DEFAULT
    if "COMMUNICATION" in up or kind in ("wire", "mg", "mortar", "gun", "balloon", "flag", "entrance"):
        return 0
    if "BUNKER" in up:
        return BUNKER_SLOT_DEFAULT
    if "FIRING_TRENCH" in up or "TRENCH_TRIANGLE_TEST" in up:
        return TRENCH_SLOT_DEFAULT
    return 0


def _extract_sim_entrances(
    data: dict[str, Any], map_info: dict[str, Any]
) -> dict[int, list[tuple[int, float, float, str]]]:
    entrances: dict[int, list[tuple[int, float, float, str]]] = {0: [], 1: []}
    for row in data.get("entrances") or ():
        if len(row) >= MIN_U_FIELDS and int(row[3]) in (0, 1):
            entrances[int(row[3])].append((int(row[0]), float(row[1]), float(row[2]), str(row[4])))
    if not entrances[0] and not entrances[1] and isinstance(map_info.get("entrances"), dict):
        for side_idx, key in ((0, "north"), (1, "south")):
            for idx, er in enumerate(map_info["entrances"].get(key) or ()):
                entrances[side_idx].append((-(idx + 1), float(er[0]), float(er[1]), str(er[2])))
    return entrances


def _extract_sim_objects(data: dict[str, Any], frames: list[dict[str, Any]]) -> dict[int, dict[str, Any]]:
    objects: dict[int, dict[str, Any]] = {}
    for oid_s, meta in (data.get("objects") or {}).items():
        oid = int(oid_s)
        kind = str(meta[0]) if len(meta) > 0 else "structure"
        obj_type = str(meta[1]) if len(meta) > 1 else ""
        name = str(meta[META_NAME_IDX]) if len(meta) > META_NAME_IDX else ""
        objects[oid] = {
            "id": oid,
            "kind": kind,
            "obj_type": obj_type,
            "name": name,
            "owner_side": None,
            "x": 0.0,
            "y": 0.0,
            "facing": None,
            "max_occ": _max_occ_for_type(obj_type, kind),
        }
    for fr in frames:
        for u in fr.get("units") or ():
            if len(u) < UNIT_ROW_MIN_LEN:
                continue
            oid = int(u[0])
            if oid in objects and objects[oid]["owner_side"] is None:
                objects[oid]["owner_side"] = int(u[3])
                objects[oid]["x"] = float(u[1])
                objects[oid]["y"] = float(u[2])
    return objects


def _load_sim_dict(data: dict[str, Any], source_kind: str, source_path: str) -> BattleRecording:
    map_info = data.get("map") or {}
    raw_bounds = map_info.get("bounds")
    bounds = (
        ((float(raw_bounds[0][0]), float(raw_bounds[0][1])), (float(raw_bounds[1][0]), float(raw_bounds[1][1])))
        if raw_bounds and len(raw_bounds) == TRENCH_PAIR_LEN
        else None
    )
    woods = tuple((float(w[0]), float(w[1]), float(w[2]), bool(w[3])) for w in (map_info.get("woods") or ()))
    entrances = _extract_sim_entrances(data, map_info)
    frames = list(data.get("frames") or ())
    objects = _extract_sim_objects(data, frames)
    trenches = {int(k): v for k, v in (data.get("trenches") or {}).items()}
    events = [
        (float(e[0]), str(e[1]), dict(e[2]) if isinstance(e[2], dict) else {}) for e in (data.get("events") or ())
    ]
    caps = {"frames", "events", "fire_events", "strike_events"}
    if entrances[0] or entrances[1]:
        caps.add("entrances")
    if trenches:
        caps.add("trench_geom")
    if data.get("tech_level"):
        caps.add("tech_level")
    label = f"{map_info.get('id') or data.get('scenario') or Path(source_path).stem}"
    return BattleRecording(
        source_kind=source_kind,
        source_path=source_path,
        battle_label=label,
        tech_level=data.get("tech_level"),
        map_bounds=bounds,
        woods=woods,
        entrances=entrances,
        objects=objects,
        trenches=trenches,
        frames=frames,
        events=events,
        capabilities=caps,
    )


def _frame_for_raw_time(
    frame_by_t: dict[float, dict[str, Any]],
    state: dict[str, Any],
    raw_t: float,
) -> dict[str, Any]:
    if state["t_base"] is None:
        state["t_base"] = raw_t
    rel_t = round(raw_t - state["t_base"], 2)
    return frame_by_t.setdefault(rel_t, {"t": rel_t, "supply": [0, 0], "units": []})


def _reconcile_v2rec_header(parts: list[str], state: dict[str, Any]) -> None:
    pid_to_side: dict[int, int] = state["pid_to_side"]
    team_to_side: dict[int, int] = state["team_to_side"]
    pid0, pid1 = int(parts[11]), int(parts[12])
    team0, team1 = int(parts[13]), int(parts[14])
    if pid0 == pid1 or team0 == team1:
        msg = f"Contradictory V2REC H header: duplicate pids ({pid0}, {pid1}) or teams ({team0}, {team1})"
        raise ValueError(msg)
    s0 = pid_to_side.get(pid0)
    s1 = pid_to_side.get(pid1)
    if s0 is None and s1 is None:
        s0, s1 = 0, 1
    elif s0 is None:
        assert s1 is not None
        s0 = 1 - s1
    elif s1 is None:
        s1 = 1 - s0
    elif s0 == s1:
        msg = f"Contradictory V2REC H header: pids {pid0} and {pid1} both map to side {s0}"
        raise ValueError(msg)
    for tid, expected_side in ((team0, s0), (team1, s1)):
        existing = team_to_side.get(tid)
        if existing is not None and existing != expected_side:
            msg = f"Contradictory V2REC H header: team {tid} mapped to side {existing}, expected {expected_side}"
            raise ValueError(msg)
        team_to_side[tid] = expected_side
    pid_to_side[pid0] = s0
    pid_to_side[pid1] = s1
    state["slot_to_side"] = {0: s0, 1: s1}


def _handle_v2rec_capture(rec: BattleRecording, parts: list[str], state: dict[str, Any]) -> None:
    if parts[10] != "Captured":
        return
    own_team = int(parts[12])
    team_to_side: dict[int, int] = state["team_to_side"]
    if own_team not in team_to_side:
        return
    raw_t = float(parts[8])
    t_base = state["t_base"]
    rel_t = round(raw_t - (t_base if t_base is not None else raw_t), 2)
    rec.events.append((rel_t, "cp_captured", {"cp_id": int(parts[9]), "new_side": team_to_side[own_team]}))
    rec.capabilities.add("events")


def _handle_v2rec_sample(rec: BattleRecording, parts: list[str], state: dict[str, Any]) -> None:
    sub = parts[7]
    frame_by_t: dict[float, dict[str, Any]] = state["frame_by_t"]
    if sub == "H" and len(parts) >= MIN_V2REC_H_PARTS:
        _reconcile_v2rec_header(parts, state)
        return
    if sub == "D" and len(parts) >= MIN_V2REC_D_PARTS:
        oid = int(parts[8])
        side = state["slot_to_side"].get(int(parts[9]), 2)
        otype = parts[11]
        facing = float(parts[MIN_V2REC_FACING_IDX]) if len(parts) > MIN_V2REC_FACING_IDX else 0.0
        kind = _classify_type(otype)
        rec.objects[oid] = {
            "id": oid,
            "kind": kind,
            "obj_type": otype,
            "name": otype,
            "owner_side": side if side in (0, 1) else 2,
            "x": float(parts[12]),
            "y": float(parts[13]),
            "facing": facing,
            "max_occ": _max_occ_for_type(otype, kind),
        }
        if kind == "trench":
            rec.capabilities.add("trench_geom")
        return
    if sub == "U" and len(parts) >= MIN_V2REC_U_PARTS:
        fr = _frame_for_raw_time(frame_by_t, state, float(parts[8]))
        for item in parts[9].split(";"):
            vals = item.split(",")
            if len(vals) < MIN_U_FIELDS:
                continue
            uid = int(vals[0])
            ux, uy = float(vals[1]), float(vals[2])
            tr_id = int(vals[4]) if int(vals[4]) > 0 else None
            meta = rec.objects.get(uid)
            side = meta["owner_side"] if meta is not None else 2
            fr["units"].append([uid, ux, uy, side, tr_id, int(float(vals[3])), 3, None])
        rec.capabilities.add("frames")
        return
    if sub == "T" and len(parts) >= MIN_V2REC_T_PARTS:
        fr = _frame_for_raw_time(frame_by_t, state, float(parts[8]))
        s2s = state["slot_to_side"]
        sup = [0, 0]
        if s2s.get(0) in (0, 1):
            sup[s2s[0]] = int(float(parts[9]))
        if s2s.get(1) in (0, 1):
            sup[s2s[1]] = int(float(parts[10]))
        fr["supply"] = sup
        return
    if sub == "C" and len(parts) >= MIN_V2REC_C_PARTS:
        _handle_v2rec_capture(rec, parts, state)


def _handle_log_line(rec: BattleRecording, parts: list[str], state: dict[str, Any]) -> None:
    tag = parts[4]
    if tag == "player" and len(parts) >= MIN_LOG_EVENT_PARTS:
        side = 0 if parts[6] == "human" else 1
        state["pid_to_side"][int(parts[7])] = side
        state["team_to_side"][int(parts[9])] = side
    elif tag == "entrance" and parts[5] == "init" and len(parts) >= MIN_LOG_EVENT_PARTS:
        state["raw_entrances"].append((int(parts[6]), float(parts[9]), float(parts[10])))
        rec.capabilities.add("entrances")
    elif tag == "reinforcement" and len(parts) >= MIN_LOG_EVENT_PARTS:
        is_pre = "PRE_BATTLE" in parts[5]
        rec.events.append(
            (
                -1.0 if is_pre else float(int(parts[3])),
                "spawn_reinforcement",
                {
                    "company_id": int(parts[6]),
                    "obj_type": parts[8],
                    "owner_side": state["pid_to_side"].get(int(parts[7]), 1),
                    "x": float(parts[9]),
                    "y": float(parts[10]),
                    "direct_placed": is_pre,
                    "phase": parts[5],
                },
            )
        )
        rec.capabilities.add("events")
    elif tag == "sample" and len(parts) >= MIN_SAMPLE_PARTS and parts[5] == "V2REC":
        _handle_v2rec_sample(rec, parts, state)


def _assign_log_entrances(rec: BattleRecording, raw_entrances: list[tuple[int, float, float]]) -> None:
    """Assign raw real-log magnets to edges and own-side halves using bounding box & midpoint (no origin hardcode)."""
    if not raw_entrances:
        return
    min_x = min(x for _, x, _ in raw_entrances)
    max_x = max(x for _, x, _ in raw_entrances)
    min_y = min(y for _, _, y in raw_entrances)
    max_y = max(y for _, _, y in raw_entrances)
    mid_y = (min_y + max_y) * 0.5
    span_y = max_y - min_y
    anchors: dict[int, float | None] = {}
    for s in (0, 1):
        hq = _side_hq_xy(rec, s)
        if hq is not None:
            anchors[s] = hq[1]
        else:
            ys = [
                float(o["y"])
                for o in rec.objects.values()
                if o.get("owner_side") == s and o["kind"] in ("trench", "company")
            ]
            anchors[s] = (sum(ys) / len(ys)) if ys else None
    for eid, ex, ey in raw_entrances:
        d_edge = {
            "north": abs(max_y - ey),
            "south": abs(ey - min_y),
            "west": abs(ex - min_x),
            "east": abs(max_x - ex),
        }
        edge = min(d_edge, key=lambda k: d_edge[k])
        for s in (0, 1):
            ay = anchors[s]
            if ay is None or span_y < ENTRANCE_SPAN_MIN_Y_U:
                if (s == 0 and ey <= mid_y) or (s == 1 and ey >= mid_y):
                    rec.entrances[s].append((eid, ex, ey, edge))
            elif (ey - mid_y) * (ay - mid_y) >= 0.0:
                rec.entrances[s].append((eid, ex, ey, edge))


def _parse_real_log_v2rec(lines: list[str], source_path: str, battle_name: str | None) -> BattleRecording:
    chosen_battle = battle_name
    if chosen_battle is None:
        for line in lines:
            m = LOG_MSG_RE.search(line)
            if m:
                chosen_battle = m.group(1).split("|")[1]
                break
    chosen_battle = chosen_battle or Path(source_path).stem
    rec = BattleRecording(
        source_kind="real_log",
        source_path=source_path,
        battle_label=chosen_battle,
        side_labels={0: "Human", 1: "AI"},
    )
    state: dict[str, Any] = {
        "pid_to_side": {},
        "team_to_side": {},
        "slot_to_side": {0: 0, 1: 1},
        "frame_by_t": {},
        "t_base": None,
        "raw_entrances": [],
    }
    for line in lines:
        m = LOG_MSG_RE.search(line)
        if not m:
            continue
        parts = m.group(1).split("|")
        if len(parts) >= MIN_LOG_PARTS and parts[1] == chosen_battle:
            _handle_log_line(rec, parts, state)
    rec.frames = [state["frame_by_t"][t] for t in sorted(state["frame_by_t"])]
    _assign_log_entrances(rec, state["raw_entrances"])
    return rec


def load_recording(path: str | Path, *, battle_name: str | None = None) -> BattleRecording:
    """Load a simulator `.json`, simulator `.html`, or real-game `step4-*.log` recording."""
    p = Path(path)
    text = p.read_text(encoding="utf-8", errors="replace")
    suffix = p.suffix.lower()
    if suffix == ".json":
        return _load_sim_dict(json.loads(text), "sim_json", str(p))
    if suffix in (".html", ".htm"):
        m = HTML_DATA_RE.search(text)
        if not m:
            msg = f"No embedded simulator recording (`const data={{...}};`) found in {p}"
            raise ValueError(msg)
        return _load_sim_dict(json.loads(m.group(1)), "sim_html", str(p))
    return _parse_real_log_v2rec(text.splitlines(), str(p), battle_name)


def _side_hq_xy(rec: BattleRecording, side: int) -> tuple[float, float] | None:
    for obj in rec.objects.values():
        if obj["kind"] == "HQ" and obj.get("owner_side") == side:
            return (float(obj["x"]), float(obj["y"]))
    if rec.frames:
        for u in rec.frames[0].get("units") or ():
            meta = rec.objects.get(int(u[0]))
            if meta and meta["kind"] == "HQ" and int(u[3]) == side:
                return (float(u[1]), float(u[2]))
    return None


def _rec_mid_y(rec: BattleRecording) -> float:
    if rec.map_bounds is not None:
        return (float(rec.map_bounds[0][1]) + float(rec.map_bounds[1][1])) * 0.5
    ys = [float(o["y"]) for o in rec.objects.values() if o.get("y") is not None]
    ys.extend(float(e[2]) for ents in rec.entrances.values() for e in ents)
    return (min(ys) + max(ys)) * 0.5 if ys else 0.0


def _side_is_north(rec: BattleRecording, side: int) -> bool:
    mid_y = _rec_mid_y(rec)
    hq = _side_hq_xy(rec, side)
    if hq is not None:
        return hq[1] >= mid_y
    ents = rec.entrances.get(side) or []
    if ents:
        return sum(e[2] for e in ents) / len(ents) >= mid_y
    return side == 0


def _make_stub_work(oid: int, obj: dict[str, Any], side: int) -> SimpleNamespace:
    return SimpleNamespace(
        id=oid,
        obj_type=obj["obj_type"],
        classification="Building",
        owner_id=side,
        team_id=side,
        x=float(obj["x"]),
        y=float(obj["y"]),
        facing=float(obj["facing"] or 0.0),
        facing_explicit=(obj.get("facing") is not None),
        is_comm_trench=("COMMUNICATION" in obj["obj_type"].upper()),
        is_wire=(obj["kind"] == "wire"),
        is_turret=(obj["kind"] in ("mg", "trench_gun")),
        is_at_turret=(obj["kind"] == "trench_gun"),
        valid=True,
        states={"HQ"} if obj["kind"] == "HQ" else ({"CanGarrison"} if obj["kind"] == "trench" else set()),
    )


def _eval_p1_t0_trenches(rec: BattleRecording, side: int) -> MustHaveRow:
    if not rec.frames:
        return MustHaveRow(1, side, rec.side_labels[side], MUST_HAVE_TITLES[1], "Unmeasured", "no frames", {})
    f0 = rec.frames[0]
    infantry = []
    in_trench = []
    cap_slots = 0
    seen_tr: set[int] = set()
    for u in f0.get("units") or ():
        oid, _x, _y, uside, tr_id = int(u[0]), float(u[1]), float(u[2]), int(u[3]), u[4]
        if uside != side:
            continue
        meta = rec.objects.get(oid)
        if meta is None:
            continue
        if meta["kind"] in ("trench", "HQ") and oid not in seen_tr:
            seen_tr.add(oid)
            cap_slots += int(meta.get("max_occ", 0))
        elif meta["kind"] == "company":
            infantry.append(oid)
            if tr_id is not None:
                in_trench.append(oid)
    for oid, meta in rec.objects.items():
        if oid not in seen_tr and meta.get("owner_side") == side and meta["kind"] in ("trench", "HQ"):
            cap_slots += int(meta.get("max_occ", 0))
    if not infantry:
        return MustHaveRow(1, side, rec.side_labels[side], MUST_HAVE_TITLES[1], "Unmeasured", "0 starting infantry", {})
    target = min(len(infantry), cap_slots) if cap_slots > 0 else len(infantry)
    detail = f"{len(in_trench)}/{len(infantry)} infantry in trench at 0:00 (capacity {cap_slots}, target {target})"
    return MustHaveRow(
        1,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[1],
        "Measured",
        detail,
        {"in_trench": len(in_trench), "total_infantry": len(infantry), "capacity_slots": cap_slots, "target": target},
    )


def _collect_battle_spawns(rec: BattleRecording, side: int) -> list[dict[str, Any]]:
    spawns: list[dict[str, Any]] = []
    has_spawn_events = False
    for t, kind, data in rec.events:
        if kind != "spawn_reinforcement":
            continue
        has_spawn_events = True
        if data.get("direct_placed") or data.get("is_aircraft"):
            continue
        ev_side = data.get("owner_side")
        if ev_side is None and data.get("company_id") in rec.objects:
            ev_side = rec.objects[int(data["company_id"])].get("owner_side")
        if ev_side == side:
            spawns.append({"t": t, "x": float(data.get("x", 0.0)), "y": float(data.get("y", 0.0)), "data": data})
    if spawns or has_spawn_events or len(rec.frames) <= 1:
        return spawns
    seen = {int(u[0]) for u in (rec.frames[0].get("units") or ())}
    for fr in rec.frames[1:]:
        for u in fr.get("units") or ():
            uid = int(u[0])
            if uid in seen or int(u[3]) != side:
                continue
            seen.add(uid)
            meta = rec.objects.get(uid)
            if meta and meta["kind"] in ("company", "tank"):
                spawns.append({"t": float(fr["t"]), "x": float(u[1]), "y": float(u[2]), "data": {}})
    return spawns


def _eval_p2_bounds_fallback(
    rec: BattleRecording, side: int, spawns: list[dict[str, Any]], hq: tuple[float, float] | None
) -> MustHaveRow:
    if hq is None or rec.map_bounds is None:
        return MustHaveRow(
            2,
            side,
            rec.side_labels[side],
            MUST_HAVE_TITLES[2],
            "Unmeasured",
            f"{len(spawns)} spawns, no map entrances recorded",
            {"spawns": len(spawns)},
        )
    (xmin, ymin), (xmax, ymax) = rec.map_bounds
    at_hq = sum(1 for sp in spawns if math.hypot(sp["x"] - hq[0], sp["y"] - hq[1]) <= HQ_SPAWN_RADIUS_U)
    near_edge = sum(
        1
        for sp in spawns
        if min(abs(sp["x"] - xmin), abs(xmax - sp["x"]), abs(sp["y"] - ymin), abs(ymax - sp["y"]))
        <= MAP_EDGE_FALLBACK_BAND_U
    )
    return MustHaveRow(
        2,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[2],
        "Measured",
        (
            f"at_edge={near_edge}/{len(spawns)}, at_hq={at_hq}/{len(spawns)} (bounds fallback); "
            "nearest_to_need=Unmeasured (no map entrances or requested objectives)"
        ),
        {
            "total": len(spawns),
            "at_edge": near_edge,
            "at_hq": at_hq,
            "nearest_to_need_status": "Unmeasured",
            "nearest_ok": 0,
            "nearest_total": 0,
        },
    )


def _eval_p2_edge_reinforcements(rec: BattleRecording, side: int) -> MustHaveRow:
    ents = rec.entrances.get(side) or []
    hq = _side_hq_xy(rec, side)
    spawns = _collect_battle_spawns(rec, side)
    if not spawns:
        return MustHaveRow(
            2, side, rec.side_labels[side], MUST_HAVE_TITLES[2], "Unmeasured", "0 in-battle reinforcements", {}
        )
    if not ents:
        return _eval_p2_bounds_fallback(rec, side, spawns, hq)
    at_edge = 0
    nearest_ok = 0
    nearest_total = 0
    spawn_records: list[dict[str, Any]] = []
    for sp in spawns:
        sx, sy = sp["x"], sp["y"]
        closest_ent = min(ents, key=lambda e: (sx - e[1]) ** 2 + (sy - e[2]) ** 2)
        d_ent = math.hypot(sx - closest_ent[1], sy - closest_ent[2])
        d_hq = math.hypot(sx - hq[0], sy - hq[1]) if hq is not None else 1e9
        is_edge = d_ent <= EDGE_SPAWN_TOL_U and d_ent < d_hq
        if is_edge:
            at_edge += 1
        d = sp["data"]
        # Preserve pre-gate objective separately from staging/call (`target_x`/`target_y`) and birth:
        # `target_x`/`target_y` is the call/staging argument and is NOT necessarily the original need.
        obj_tx = d.get("pre_gate_objective_x", d.get("requested_objective_x", d.get("objective_x")))
        obj_ty = d.get("pre_gate_objective_y", d.get("requested_objective_y", d.get("objective_y")))
        call_tx = d.get("target_x")
        call_ty = d.get("target_y")
        chosen_xy = (
            [float(d["entrance_x"]), float(d["entrance_y"])]
            if d.get("entrance_x") is not None and d.get("entrance_y") is not None
            else [closest_ent[1], closest_ent[2]]
        )
        call_xy = [float(call_tx), float(call_ty)] if call_tx is not None and call_ty is not None else None
        obj_xy = [float(obj_tx), float(obj_ty)] if obj_tx is not None and obj_ty is not None else None
        matched_nearest: bool | None = None
        if obj_xy is not None:
            nearest_total += 1
            best_ent = min(ents, key=lambda e: (e[1] - obj_xy[0]) ** 2 + (e[2] - obj_xy[1]) ** 2)
            matched_nearest = math.hypot(sx - best_ent[1], sy - best_ent[2]) <= EDGE_SPAWN_TOL_U
            if matched_nearest:
                nearest_ok += 1
        spawn_records.append(
            {
                "t": sp["t"],
                "spawn_xy": [round(sx, 1), round(sy, 1)],
                "chosen_entrance_xy": [round(chosen_xy[0], 1), round(chosen_xy[1], 1)],
                "call_target_xy": [round(call_xy[0], 1), round(call_xy[1], 1)] if call_xy else None,
                "pre_gate_objective_xy": [round(obj_xy[0], 1), round(obj_xy[1], 1)] if obj_xy else None,
                "at_edge": is_edge,
                "nearest_to_requested": matched_nearest,
            }
        )
    need_str = (
        f"nearest_to_need={nearest_ok}/{nearest_total}"
        if nearest_total > 0
        else "nearest_to_need=Unmeasured (0 pre-gate objectives)"
    )
    detail = f"at_edge={at_edge}/{len(spawns)}; {need_str}"
    return MustHaveRow(
        2,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[2],
        "Measured",
        detail,
        {
            "total": len(spawns),
            "at_edge": at_edge,
            "nearest_to_need_status": "Measured" if nearest_total > 0 else "Unmeasured",
            "nearest_ok": nearest_ok,
            "nearest_total": nearest_total,
            "spawns": spawn_records,
        },
    )


def _side_firing_trenches(rec: BattleRecording, side: int) -> list[SimpleNamespace]:
    out: list[SimpleNamespace] = []
    for oid, obj in sorted(rec.objects.items()):
        if obj.get("owner_side") != side or obj["kind"] != "trench":
            continue
        stub = _make_stub_work(oid, obj, side)
        if firing_arcs.is_directional_firing_trench(stub):
            out.append(stub)
    return out


def _eval_p3_reserve_triangles(rec: BattleRecording, side: int) -> MustHaveRow:
    if "trench_geom" not in rec.capabilities:
        return MustHaveRow(3, side, rec.side_labels[side], MUST_HAVE_TITLES[3], "Unmeasured", "no trench geometry", {})
    trenches = _side_firing_trenches(rec, side)
    if not trenches:
        return MustHaveRow(3, side, rec.side_labels[side], MUST_HAVE_TITLES[3], "Unmeasured", "0 firing trenches", {})
    is_north = _side_is_north(rec, side)
    front_y = min(t.y for t in trenches) if is_north else max(t.y for t in trenches)
    front = [t for t in trenches if abs(t.y - front_y) <= FRONT_DEPTH_BAND_U]
    behind = [t for t in trenches if t not in front]
    angled_all = [t for t in trenches if firing_arcs.is_angled_firing_trench(t)]
    angled_res = [t for t in behind if firing_arcs.is_angled_firing_trench(t)]
    covered_front = 0
    for ft in front:
        if any(
            math.hypot(ft.x - bt.x, ft.y - bt.y) <= firing_arcs.DEFAULT_RIFLE_RANGE_U
            and firing_arcs.evaluate_work_arc(bt, ft.x, ft.y).in_arc
            for bt in angled_res
        ):
            covered_front += 1
    detail = (
        f"{len(angled_all)}/{len(trenches)} angled ({len(angled_res)} behind front), "
        f"{covered_front}/{len(front)} front covered from behind"
    )
    return MustHaveRow(
        3,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[3],
        "Measured",
        detail,
        {
            "total_firing": len(trenches),
            "angled_total": len(angled_all),
            "angled_reserve": len(angled_res),
            "front_total": len(front),
            "front_covered_from_behind": covered_front,
        },
    )


def _eval_p4_ends_and_flanks(rec: BattleRecording, side: int) -> MustHaveRow:
    if "trench_geom" not in rec.capabilities:
        return MustHaveRow(4, side, rec.side_labels[side], MUST_HAVE_TITLES[4], "Unmeasured", "no trench geometry", {})
    trenches = _side_firing_trenches(rec, side)
    if not trenches:
        return MustHaveRow(4, side, rec.side_labels[side], MUST_HAVE_TITLES[4], "Unmeasured", "0 firing trenches", {})
    is_north = _side_is_north(rec, side)
    front_y = min(t.y for t in trenches) if is_north else max(t.y for t in trenches)
    front = [t for t in trenches if abs(t.y - front_y) <= FRONT_DEPTH_BAND_U] or trenches
    west_end = min(front, key=lambda t: t.x)
    east_end = max(front, key=lambda t: t.x)
    wing_works = [t for t in trenches] + [
        _make_stub_work(oid, obj, side)
        for oid, obj in rec.objects.items()
        if obj.get("owner_side") == side and obj["kind"] in ("mg", "trench_gun")
    ]
    covered_ends = 0
    end_details: dict[str, bool] = {}
    for label, end_tr in (("west", west_end), ("east", east_end)):
        bent = firing_arcs.is_angled_firing_trench(end_tr)
        flank_dx = -1400.0 if label == "west" else 1400.0
        flank_bearing = 180.0 if label == "west" else 0.0
        probe_x, probe_y = end_tr.x + flank_dx, end_tr.y
        other_cov = any(
            w.id != end_tr.id
            and (firing_arcs.is_angled_firing_trench(w) or w.is_turret)
            and firing_arcs.angle_delta_deg(firing_arcs.work_fire_bearing_deg(w), flank_bearing)
            <= FLANK_AXIS_MAX_OFFSET_DEG
            and math.hypot(probe_x - w.x, probe_y - w.y) <= firing_arcs.DEFAULT_MG_RANGE_U
            and firing_arcs.evaluate_work_arc(w, probe_x, probe_y).in_arc
            for w in wing_works
        )
        ok_end = bent or other_cov
        end_details[label] = ok_end
        if ok_end:
            covered_ends += 1
    detail = (
        f"{covered_ends}/2 outer ends bent back or covered (west={end_details['west']}, east={end_details['east']})"
    )
    return MustHaveRow(
        4,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[4],
        "Measured",
        detail,
        {"covered_ends": covered_ends, "west_covered": end_details["west"], "east_covered": end_details["east"]},
    )


def _side_company_positions(rec: BattleRecording, units: Any, side: int) -> list[tuple[float, float]]:
    return [
        (float(u[1]), float(u[2]))
        for u in units
        if int(u[3]) == side and rec.objects.get(int(u[0]), {}).get("kind") == "company"
    ]


def _eval_p5_flags_never_empty(rec: BattleRecording, side: int) -> MustHaveRow:
    if not rec.frames:
        return MustHaveRow(5, side, rec.side_labels[side], MUST_HAVE_TITLES[5], "Unmeasured", "no frames", {})
    uncovered_s: dict[int, float] = {}
    owned_s: dict[int, float] = {}
    for idx, fr in enumerate(rec.frames):
        dt = (float(rec.frames[idx + 1]["t"]) - float(fr["t"])) if idx + 1 < len(rec.frames) else 1.0
        dt = max(0.0, min(10.0, dt))
        units = fr.get("units") or ()
        own_cos = _side_company_positions(rec, units, side)
        for u in units:
            oid = int(u[0])
            if rec.objects.get(oid, {}).get("kind") != "flag" or int(u[3]) != side:
                continue
            owned_s[oid] = owned_s.get(oid, 0.0) + dt
            fx, fy = float(u[1]), float(u[2])
            if not any(math.hypot(cx - fx, cy - fy) <= FLAG_HOLD_RADIUS_U for cx, cy in own_cos):
                uncovered_s[oid] = uncovered_s.get(oid, 0.0) + dt
    if not owned_s:
        return MustHaveRow(5, side, rec.side_labels[side], MUST_HAVE_TITLES[5], "Unmeasured", "no flags held", {})
    worst = max(uncovered_s.get(fid, 0.0) for fid in owned_s)
    total_unc = sum(uncovered_s.values())
    detail = f"worst own flag empty {worst:.1f}s (total {total_unc:.1f}s across {len(owned_s)} flags)"
    return MustHaveRow(
        5,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[5],
        "Measured",
        detail,
        {
            "worst_uncovered_s": round(worst, 2),
            "uncovered_by_flag": {str(k): round(v, 2) for k, v in uncovered_s.items()},
        },
    )


def _flag_counterattack_within_window(
    rec: BattleRecording, side: int, lost_t: float, flag_xy: tuple[float, float]
) -> bool:
    fx, fy = flag_xy
    for fr in rec.frames:
        ft = float(fr["t"])
        if ft <= lost_t or ft > lost_t + COUNTERATTACK_WINDOW_S:
            continue
        if any(
            int(u[3]) == side
            and rec.objects.get(int(u[0]), {}).get("kind") == "company"
            and math.hypot(float(u[1]) - fx, float(u[2]) - fy) <= FLAG_HOLD_RADIUS_U
            for u in (fr.get("units") or ())
        ):
            return True
    return False


def _eval_p6_lost_flag_response(rec: BattleRecording, side: int) -> MustHaveRow:
    if not rec.frames:
        return MustHaveRow(6, side, rec.side_labels[side], MUST_HAVE_TITLES[6], "Unmeasured", "no frames", {})
    prev_owner: dict[int, int] = {}
    losses: list[tuple[int, float, float, float]] = []
    retaken: set[int] = set()
    for fr in rec.frames:
        t = float(fr["t"])
        for u in fr.get("units") or ():
            oid = int(u[0])
            if rec.objects.get(oid, {}).get("kind") != "flag":
                continue
            cur_s = int(u[3])
            if prev_owner.get(oid) == side and cur_s != side:
                losses.append((oid, t, float(u[1]), float(u[2])))
            elif prev_owner.get(oid) is not None and prev_owner[oid] != side and cur_s == side:
                retaken.add(oid)
            prev_owner[oid] = cur_s
    if not losses:
        return MustHaveRow(6, side, rec.side_labels[side], MUST_HAVE_TITLES[6], "Unmeasured", "no flag lost", {})
    responses = sum(
        1
        for fid, lost_t, fx, fy in losses
        if fid in retaken or _flag_counterattack_within_window(rec, side, lost_t, (fx, fy))
    )
    detail = f"{len(losses)} flag(s) lost, {responses} counter-attacked/retaken ({len(retaken)} recaptured)"
    return MustHaveRow(
        6,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[6],
        "Measured",
        detail,
        {"flags_lost": len(losses), "responded": responses, "recaptured": len(retaken)},
    )


def _find_midfield_crossings(rec: BattleRecording, side: int) -> list[tuple[float, int, float, float]]:
    is_north = _side_is_north(rec, side)
    mid_y = _rec_mid_y(rec)
    crossed: set[int] = set()
    out: list[tuple[float, int, float, float]] = []
    for fr in rec.frames:
        t = float(fr["t"])
        for u in fr.get("units") or ():
            uid = int(u[0])
            if uid in crossed or int(u[3]) != side:
                continue
            if rec.objects.get(uid, {}).get("kind") != "company":
                continue
            ux, uy = float(u[1]), float(u[2])
            if (is_north and uy <= mid_y) or ((not is_north) and uy >= mid_y):
                crossed.add(uid)
                out.append((t, uid, ux, uy))
    return out


def _eval_p7_grouped_attack_and_support(rec: BattleRecording, side: int) -> MustHaveRow:
    if not rec.frames:
        return MustHaveRow(7, side, rec.side_labels[side], MUST_HAVE_TITLES[7], "Unmeasured", "no frames", {})
    crossings = _find_midfield_crossings(rec, side)
    if not crossings:
        return MustHaveRow(
            7, side, rec.side_labels[side], MUST_HAVE_TITLES[7], "Unmeasured", "0 companies crossed midfield", {}
        )
    grouped = 0
    for idx, (t, _uid, x, _y) in enumerate(crossings):
        peers = sum(
            1
            for j, (t2, _u2, x2, _y2) in enumerate(crossings)
            if j == idx or (abs(t2 - t) <= CROSS_CLUSTER_DT_S and abs(x2 - x) <= CROSS_CLUSTER_DX_U)
        )
        if peers >= MIN_GROUP_SIZE:
            grouped += 1
    strikes = [
        (t, d)
        for t, kind, d in rec.events
        if kind == "area_strike_resolved"
        and any(tok in str(d.get("strike_kind", d.get("kind", ""))).upper() for tok in ("SMOKE", "BARRAGE", "SUPPRESS"))
    ]
    timed_support = 0
    for t, _uid, x, y in crossings:
        if any(
            (t - STRIKE_TIMING_PRE_S) <= st <= (t + STRIKE_TIMING_POST_S)
            and math.hypot(float(sd.get("x", 0.0)) - x, float(sd.get("y", 0.0)) - y) <= STRIKE_PROX_U
            for st, sd in strikes
        ):
            timed_support += 1
    detail = (
        f"{grouped}/{len(crossings)} crossed in groups >=3; "
        f"{timed_support}/{len(crossings)} crossings had timed smoke/barrage ({len(strikes)} total strikes)"
    )
    return MustHaveRow(
        7,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[7],
        "Measured",
        detail,
        {
            "crossings": len(crossings),
            "grouped_crossings": grouped,
            "timed_support_crossings": timed_support,
            "total_support_strikes": len(strikes),
        },
    )


def _eval_p8_call_off_failing_attack(rec: BattleRecording, side: int) -> MustHaveRow:
    if not rec.frames:
        return MustHaveRow(8, side, rec.side_labels[side], MUST_HAVE_TITLES[8], "Unmeasured", "no frames", {})
    if rec.source_kind == "real_log":
        return MustHaveRow(
            8,
            side,
            rec.side_labels[side],
            MUST_HAVE_TITLES[8],
            "Unmeasured",
            "real log lacks company-kill attribution",
            {},
        )
    # Track gross unique infantry deaths using last pre-death side (never net out reinforcements).
    last_seen: dict[int, tuple[float, int]] = {}
    deaths: list[tuple[float, int]] = []
    seen_dead: set[int] = set()
    for fr in rec.frames:
        t = float(fr["t"])
        present = {int(u[0]) for u in (fr.get("units") or ())}
        for uid, (_prev_t, prev_side) in list(last_seen.items()):
            if uid not in present and uid not in seen_dead and prev_side == side:
                seen_dead.add(uid)
                deaths.append((t, uid))
        for u in fr.get("units") or ():
            uid = int(u[0])
            if rec.objects.get(uid, {}).get("kind") == "company":
                last_seen[uid] = (t, int(u[3]))
    if len(deaths) < FAILING_LOSS_THRESHOLD:
        return MustHaveRow(
            8,
            side,
            rec.side_labels[side],
            MUST_HAVE_TITLES[8],
            "Unmeasured",
            f"{len(deaths)} gross infantry losses (<{FAILING_LOSS_THRESHOLD})",
            {"gross_infantry_losses": len(deaths)},
        )
    fifth_t = deaths[FAILING_LOSS_THRESHOLD - 1][0]
    flag_gained = any(
        kind == "cp_captured" and data.get("new_side", data.get("team_id")) == side for _t, kind, data in rec.events
    )
    crossings = _find_midfield_crossings(rec, side)
    late_feeds = sum(1 for t, _uid, _x, _y in crossings if t > fifth_t + 10.0)
    detail = (
        f"{len(deaths)} gross infantry losses (5th at {fifth_t:.1f}s), "
        f"{late_feeds} late feeds after 5th loss, flag_gained={flag_gained}"
    )
    return MustHaveRow(
        8,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[8],
        "Measured",
        detail,
        {
            "gross_infantry_losses": len(deaths),
            "fifth_loss_s": round(fifth_t, 2),
            "late_feeds": late_feeds,
            "flag_gained": flag_gained,
        },
    )


def _eval_p9_watches_own_line(rec: BattleRecording, side: int) -> MustHaveRow:
    if not rec.frames:
        return MustHaveRow(9, side, rec.side_labels[side], MUST_HAVE_TITLES[9], "Unmeasured", "no frames", {})
    is_north = _side_is_north(rec, side)
    mid_y = _rec_mid_y(rec)
    enemy_probed = False
    unopposed_incursions = 0
    for fr in rec.frames:
        units = fr.get("units") or ()
        own_cos = _side_company_positions(rec, units, side)
        for u in units:
            if int(u[3]) == side or rec.objects.get(int(u[0]), {}).get("kind") != "company":
                continue
            ex, ey = float(u[1]), float(u[2])
            in_own_half = (ey > mid_y + OWN_HALF_PROBE_Y_U) if is_north else (ey < mid_y - OWN_HALF_PROBE_Y_U)
            if not in_own_half:
                continue
            enemy_probed = True
            if not any(math.hypot(cx - ex, cy - ey) <= OPEN_LINE_PROBE_RADIUS_U for cx, cy in own_cos):
                unopposed_incursions += 1
    if not enemy_probed:
        return MustHaveRow(
            9, side, rec.side_labels[side], MUST_HAVE_TITLES[9], "Unmeasured", "own line never probed by enemy", {}
        )
    detail = f"enemy probed own half; {unopposed_incursions} unopposed company-frames"
    return MustHaveRow(
        9,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[9],
        "Measured",
        detail,
        {"enemy_probed": enemy_probed, "unopposed_frames": unopposed_incursions},
    )


def _eval_p10_fight_from_trenches(rec: BattleRecording, side: int) -> MustHaveRow:
    if len(rec.frames) < TRENCH_PAIR_LEN:
        return MustHaveRow(
            10, side, rec.side_labels[side], MUST_HAVE_TITLES[10], "Unmeasured", "insufficient frames", {}
        )
    prev_hp: dict[int, int] = {}
    open_under_fire = 0.0
    total_under_fire = 0.0
    for idx, fr in enumerate(rec.frames):
        dt = (float(rec.frames[idx]["t"]) - float(rec.frames[idx - 1]["t"])) if idx > 0 else 0.0
        dt = max(0.0, min(10.0, dt))
        for u in fr.get("units") or ():
            uid = int(u[0])
            if int(u[3]) != side or rec.objects.get(uid, {}).get("kind") != "company":
                continue
            hp = int(u[5])
            tr_id = u[4]
            if uid in prev_hp and hp < prev_hp[uid] and dt > 0.0:
                total_under_fire += dt
                if tr_id is None:
                    open_under_fire += dt
            prev_hp[uid] = hp
    if total_under_fire <= 0.0:
        return MustHaveRow(
            10, side, rec.side_labels[side], MUST_HAVE_TITLES[10], "Unmeasured", "0 under-fire company-seconds", {}
        )
    open_share = open_under_fire / total_under_fire
    detail = (
        f"{open_share * 100:.1f}% of under-fire time outside a trench "
        f"({open_under_fire:.1f}/{total_under_fire:.1f} co-s)"
    )
    return MustHaveRow(
        10,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[10],
        "Measured",
        detail,
        {
            "open_under_fire_s": round(open_under_fire, 2),
            "total_under_fire_s": round(total_under_fire, 2),
            "open_share": round(open_share, 4),
        },
    )


def _count_weapon_usage(rec: BattleRecording, side: int, present: dict[str, set[int]]) -> dict[str, int]:
    fired: dict[str, int] = {c: 0 for c in present}
    for _t, kind, data in rec.events:
        src_id = data.get("source_id", data.get("work_id", data.get("company_id")))
        src_side = data.get("owner_side")
        if src_side is None and src_id is not None and int(src_id) in rec.objects:
            src_side = rec.objects[int(src_id)].get("owner_side")
        if kind == "mg_fire" and src_side == side:
            fired["mg"] += 1
        elif kind == "mortar_volley" and src_side == side:
            fired["mortar"] += 1
        elif kind in ("area_strike_resolved", "trench_gun_fire") and (
            src_side == side or (src_side is None and side == 0)
        ):
            fired["gun"] += 1
    if present["plane"]:
        fired["plane"] = len(present["plane"])
    if present["tank"]:
        fired["tank"] = sum(
            1
            for fr in rec.frames[1:]
            if any(int(u[0]) in present["tank"] and u[7] is not None for u in (fr.get("units") or ()))
        )
    return fired


def _eval_p11_combined_arms_usage(rec: BattleRecording, side: int) -> MustHaveRow:
    if "fire_events" not in rec.capabilities:
        return MustHaveRow(
            11, side, rec.side_labels[side], MUST_HAVE_TITLES[11], "Unmeasured", "no weapon fire telemetry in log", {}
        )
    classes = ("mg", "mortar", "gun", "tank", "plane")
    present: dict[str, set[int]] = {c: set() for c in classes}
    for oid, obj in rec.objects.items():
        if obj.get("owner_side") == side and obj["kind"] in present:
            present[obj["kind"]].add(oid)
    fired = _count_weapon_usage(rec, side, present)
    active_classes = [c for c in classes if present[c]]
    if not active_classes:
        return MustHaveRow(
            11, side, rec.side_labels[side], MUST_HAVE_TITLES[11], "Unmeasured", "no support weapons present", {}
        )
    parts = [f"{c}:{len(present[c])}({fired[c]})" for c in active_classes]
    return MustHaveRow(
        11,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[11],
        "Measured",
        " ".join(parts),
        {"present": {c: len(present[c]) for c in classes}, "fired": fired},
    )


def _eval_p12_trench_upgrades(rec: BattleRecording, side: int) -> MustHaveRow:
    if "tech_level" not in rec.capabilities or not rec.tech_level:
        return MustHaveRow(
            12, side, rec.side_labels[side], MUST_HAVE_TITLES[12], "Unmeasured", "tech level not recorded", {}
        )
    tl = str(rec.tech_level).lower()
    if tl == "early" or (tl == "uneven_atk" and side == 1) or (tl == "uneven_def" and side == 0):
        return MustHaveRow(
            12, side, rec.side_labels[side], MUST_HAVE_TITLES[12], "Unmeasured", f"{tl} (L1 only for side)", {}
        )
    trenches = _side_firing_trenches(rec, side)
    if not trenches:
        return MustHaveRow(12, side, rec.side_labels[side], MUST_HAVE_TITLES[12], "Unmeasured", "0 firing trenches", {})
    l2_plus = sum(
        1 for t in trenches if any(tok in t.obj_type.upper() for tok in ("IMPROVED", "TRIANGLE_TEST", "ADVANCED"))
    )
    l3 = sum(1 for t in trenches if "ADVANCED" in t.obj_type.upper())
    need_l3 = tl == "late" or (tl == "uneven_atk" and side == 0) or (tl == "uneven_def" and side == 1)
    upgraded = l3 if need_l3 else l2_plus
    start_sup = (
        float(rec.frames[0]["supply"][side]) if rec.frames and len(rec.frames[0].get("supply") or ()) > side else 0.0
    )
    if upgraded == 0 and start_sup < MIN_TRENCH_UPGRADE_SUPPLY:
        return MustHaveRow(
            12,
            side,
            rec.side_labels[side],
            MUST_HAVE_TITLES[12],
            "Unmeasured",
            f"low starting supply ({start_sup:.0f})",
            {},
        )
    detail = f"tech={tl}: {l2_plus}/{len(trenches)} >=L2, {l3}/{len(trenches)} L3 (t0 supply={start_sup:.0f})"
    return MustHaveRow(
        12,
        side,
        rec.side_labels[side],
        MUST_HAVE_TITLES[12],
        "Measured",
        detail,
        {"tech_level": tl, "total": len(trenches), "l2_plus": l2_plus, "l3": l3, "t0_supply": start_sup},
    )


def summarize_order_kinds(rec: BattleRecording, sides: list[int]) -> dict[int, dict[str, int]]:
    """Count recorded company orders (`attack`, `move`, `garrison`, `retreat`) per side."""
    counts = {s: {"attack": 0, "move": 0, "garrison": 0, "retreat": 0} for s in sides}
    for fr in rec.frames:
        for u in fr.get("units") or ():
            if len(u) <= ORDER_FIELD_IDX or int(u[3]) not in counts:
                continue
            order = u[ORDER_FIELD_IDX]
            if order and order[0] in counts[int(u[3])]:
                counts[int(u[3])][order[0]] += 1
    return counts


def evaluate_must_haves(rec: BattleRecording, side: int = 0) -> list[MustHaveRow]:
    """Evaluate AI-MUST-HAVES points 1 to 12 for one side (`0` or `1`) of `rec`."""
    return [
        _eval_p1_t0_trenches(rec, side),
        _eval_p2_edge_reinforcements(rec, side),
        _eval_p3_reserve_triangles(rec, side),
        _eval_p4_ends_and_flanks(rec, side),
        _eval_p5_flags_never_empty(rec, side),
        _eval_p6_lost_flag_response(rec, side),
        _eval_p7_grouped_attack_and_support(rec, side),
        _eval_p8_call_off_failing_attack(rec, side),
        _eval_p9_watches_own_line(rec, side),
        _eval_p10_fight_from_trenches(rec, side),
        _eval_p11_combined_arms_usage(rec, side),
        _eval_p12_trench_upgrades(rec, side),
    ]


def format_markdown_table(rec: BattleRecording, rows_by_side: dict[int, list[MustHaveRow]]) -> str:
    """Format extracted evidence for points 1 to 12 (Prep owns Yes/No verdicts)."""
    sides = sorted(rows_by_side)
    orders = summarize_order_kinds(rec, sides)
    order_summary = ", ".join(
        f"{rec.side_labels[s]}: atk={orders[s]['attack']} mov={orders[s]['move']} "
        f"gar={orders[s]['garrison']} ret={orders[s]['retreat']}"
        for s in sides
    )
    header_cols = " | ".join(rec.side_labels[s] for s in sides)
    sep_cols = " | ".join("---" for _ in sides)
    lines = [
        f"# AI-MUST-HAVES Evidence · {rec.battle_label} ({rec.source_kind})",
        f"_Evidence only — Prep owns Yes/No verdicts. Orders: {order_summary}._",
        "",
        f"| # | Must be true | {header_cols} |",
        f"|---|---|{sep_cols}|",
    ]
    for idx in range(12):
        num = idx + 1
        title = MUST_HAVE_TITLES[num]
        cells = [f"**{rows_by_side[s][idx].status}**: {rows_by_side[s][idx].detail}" for s in sides]
        lines.append(f"| {num} | {title} | {' | '.join(cells)} |")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Measure AI-MUST-HAVES points 1 to 12 from any recording.")
    parser.add_argument("recording", help="Path to simulator .json/.html recording or real-game step4-*.log")
    parser.add_argument(
        "--side", default="both", choices=("0", "1", "both"), help="Side index to audit (default: both)"
    )
    parser.add_argument("--battle", default=None, help="Battle name filter for multi-battle real-game logs")
    parser.add_argument(
        "--json", action="store_true", dest="as_json", help="Emit full JSON with raw IDs and timestamps"
    )
    args = parser.parse_args(argv)
    rec = load_recording(args.recording, battle_name=args.battle)
    sides = [0, 1] if args.side == "both" else [int(args.side)]
    rows_by_side = {s: evaluate_must_haves(rec, side=s) for s in sides}
    if args.as_json:
        orders = summarize_order_kinds(rec, sides)
        payload = {
            "source_kind": rec.source_kind,
            "source_path": rec.source_path,
            "battle_label": rec.battle_label,
            "tech_level": rec.tech_level,
            "capabilities": sorted(rec.capabilities),
            "order_counts": {rec.side_labels[s]: orders[s] for s in sides},
            "sides": {rec.side_labels[s]: [r.to_dict() for r in rows_by_side[s]] for s in sides},
        }
        print(json.dumps(payload, indent=2))
    else:
        print(format_markdown_table(rec, rows_by_side))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
