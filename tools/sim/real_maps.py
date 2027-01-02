"""Real authored maps (height, woods, water, roads, HQs, flags) and game trench template loading.

Reads public authored field metadata from `maps/<region>/<map_id>.json` (and optional analytic relief
from `maps/*/relief.json`), and loads matching `TrenchTemplates/<FAMILY>_TMP_{NORTH,SOUTH}_*.lua`
from local modtools at runtime when present (never embedding stock template extracts in git).
"""

from __future__ import annotations

import hashlib
import json
import math
import os
import random
import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from . import deployment, earthworks, firing_arcs, sim_truth


def _default_maps_dir() -> Path:
    env = os.environ.get("TWWF_MAPS_DIR")
    if env:
        return Path(env)
    repo_maps = Path(__file__).resolve().parents[2] / "maps"
    if repo_maps.is_dir():
        return repo_maps
    for parent in Path(__file__).resolve().parents:
        candidate = parent / "maps"
        if (candidate / "provins").is_dir():
            return candidate
    return repo_maps


REPO_ROOT = Path(__file__).resolve().parents[2]
MAPS_DIR = _default_maps_dir()
DEFAULT_MAP_ID = "provins-d2"

METRES_TO_WORLD_Z = 10.0
EYE_HEIGHT_INFANTRY = 14.0
EYE_HEIGHT_TRENCH = 12.0
EYE_HEIGHT_TURRET = 18.0
EYE_HEIGHT_TANK = 22.0
EYE_HEIGHT_HQ = 24.0
EYE_HEIGHT_BALLOON = 850.0
EYE_HEIGHT_AIRCRAFT = 1200.0
LOS_CLEARANCE_Z = 6.0
LOS_SAMPLES = 8

WOODS_INFANTRY_MULT = 1.0
WOODS_TANK_MULT = 0.0
STREAM_OPEN_MULT = 0.55
STREAM_DEEP_MULT = 0.25
FORD_RADIUS = 320.0
MIN_WOOD_RADIUS = 420.0
MAX_WOOD_RADIUS = 920.0
GEOM_EPS = 1e-6
MIN_WOOD_PCT = 0.05
MIN_POLYLINE_PTS = 2

_FLOAT_PAT = r"[-+]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][-+]?\d+)?"
_BLOCK_RE = re.compile(r"\{[^{}]*\{\s*[^{}]*\}[^{}]*\}")
_X_RE = re.compile(rf'\["X"\]\s*=\s*({_FLOAT_PAT})')
_Y_RE = re.compile(rf'\["Y"\]\s*=\s*({_FLOAT_PAT})')
_F_RE = re.compile(rf'\["Facing"\]\s*=\s*({_FLOAT_PAT})')
_O_RE = re.compile(r'\["ObjectType"\]\s*=\s*"([^"]+)"')
FOREST_SPOT_RADIUS = sim_truth.FOREST_SPOT_RADIUS
FOREST_FIRE_REVEAL_RADIUS = 900.0


@dataclass(frozen=True)
class WoodCopse:
    x: float
    y: float
    radius: float
    blocking: bool


@dataclass(frozen=True)
class StreamCourse:
    name: str
    width_u: float
    movement: str
    pts_xy: tuple[tuple[float, float], ...]


@dataclass(frozen=True)
class MapEntrance:
    name: str
    edge: str
    x: float
    y: float


@dataclass(frozen=True)
class BattlefieldMap:
    """Authored battlefield geometry, elevation, woods, water, roads, and stock family linkage."""

    map_id: str
    label: str
    stock_map_family: str
    bounds_xy: tuple[tuple[float, float], tuple[float, float]]
    north_hq: tuple[float, float]
    south_hq: tuple[float, float]
    north_flags: tuple[tuple[str, float, float], ...]
    south_flags: tuple[tuple[str, float, float], ...]
    front_lines: tuple[tuple[float, float, float], ...]
    roads: tuple[tuple[tuple[float, float], ...], ...]
    streams: tuple[StreamCourse, ...]
    fords: tuple[tuple[float, float, float], ...]
    woods: tuple[WoodCopse, ...]
    elevation_points: tuple[tuple[float, float, float], ...]
    relief_hills: tuple[tuple[float, ...], ...] = field(default_factory=tuple)
    north_entrances: tuple[MapEntrance, ...] = field(default_factory=tuple)
    south_entrances: tuple[MapEntrance, ...] = field(default_factory=tuple)

    def elevation_at(self, x: float, y: float) -> float:
        """Smooth deterministic terrain height in world units (1 m ~= 10 u)."""
        z = 0.0
        if self.elevation_points:
            num = 0.0
            den = 0.0
            for px, py, pz in self.elevation_points:
                d2 = (x - px) ** 2 + (y - py) ** 2
                if d2 < 1.0:
                    z = pz
                    break
                w = 1.0 / (d2 + 1.2e6)
                num += w * pz
                den += w
            else:
                z = num / den if den > 0.0 else 0.0
        for hill in self.relief_hills:
            amp, hx, hy, sx, sy, ang = hill[:6]
            ca, sa = math.cos(ang), math.sin(ang)
            rx = (x - hx) * ca + (y - hy) * sa
            ry = -(x - hx) * sa + (y - hy) * ca
            z += amp * math.exp(-((rx / max(1.0, sx)) ** 2 + (ry / max(1.0, sy)) ** 2))
        return z

    def in_woods(self, x: float, y: float, *, blocking_only: bool = False) -> bool:
        for wood in self.woods:
            if blocking_only and not wood.blocking:
                continue
            if (x - wood.x) ** 2 + (y - wood.y) ** 2 <= wood.radius * wood.radius:
                return True
        return False

    def water_speed_mult(self, x: float, y: float) -> float:
        """Return movement multiplier for streams/rivers, or 1.0 on dry land or a road ford."""
        for fx, fy, fr in self.fords:
            if (x - fx) ** 2 + (y - fy) ** 2 <= fr * fr:
                return 1.0
        for stream in self.streams:
            half_w = max(80.0, stream.width_u * 0.65)
            if _point_near_polyline(x, y, stream.pts_xy, half_w):
                return STREAM_OPEN_MULT if stream.movement == "open" else STREAM_DEEP_MULT
        return 1.0

    def has_los(self, src: Any, tgt: Any) -> bool:
        """Check elevation ridge and blocking-woods line of sight between two objects."""
        if getattr(src, "is_aircraft", False) or getattr(tgt, "is_aircraft", False):
            return True
        src_eye = _eye_height(src)
        tgt_eye = _eye_height(tgt)
        sx, sy = float(src.x), float(src.y)
        tx, ty = float(tgt.x), float(tgt.y)
        if (tx - sx) ** 2 + (ty - sy) ** 2 <= 400.0 * 400.0:
            return True
        z0 = self.elevation_at(sx, sy) + src_eye
        z1 = self.elevation_at(tx, ty) + tgt_eye
        aerial = src_eye >= EYE_HEIGHT_BALLOON or tgt_eye >= EYE_HEIGHT_BALLOON
        for step in range(1, LOS_SAMPLES):
            frac = step / LOS_SAMPLES
            mx = sx + (tx - sx) * frac
            my = sy + (ty - sy) * frac
            ray_z = z0 + (z1 - z0) * frac
            if self.elevation_at(mx, my) > ray_z + LOS_CLEARANCE_Z:
                return False
            if (
                not aerial
                and self.in_woods(mx, my, blocking_only=True)
                and not self.in_woods(sx, sy, blocking_only=True)
                and not self.in_woods(tx, ty, blocking_only=True)
            ):
                return False
        return True

    def to_viewer_dict(self) -> dict[str, Any]:
        """Compact terrain summary for the plain HTML viewer."""
        (xmin, ymin), (xmax, ymax) = self.bounds_xy
        grid_nx, grid_ny = 16, 18
        elev_grid = [
            [
                round(
                    self.elevation_at(
                        xmin + (xmax - xmin) * ix / (grid_nx - 1),
                        ymin + (ymax - ymin) * iy / (grid_ny - 1),
                    ),
                    1,
                )
                for ix in range(grid_nx)
            ]
            for iy in range(grid_ny)
        ]
        return {
            "id": self.map_id,
            "label": self.label,
            "bounds": [[round(xmin), round(ymin)], [round(xmax), round(ymax)]],
            "roads": [[[round(x), round(y)] for x, y in r[::2] + (r[-1:] if len(r) > 1 else ())] for r in self.roads],
            "streams": [
                {"name": s.name, "w": round(s.width_u), "pts": [[round(x), round(y)] for x, y in s.pts_xy]}
                for s in self.streams
            ],
            "woods": [[round(w.x), round(w.y), round(w.radius), 1 if w.blocking else 0] for w in self.woods],
            "fords": [[round(x), round(y)] for x, y, _ in self.fords],
            "entrances": {
                "north": [[round(e.x), round(e.y), e.edge, e.name] for e in self.north_entrances],
                "south": [[round(e.x), round(e.y), e.edge, e.name] for e in self.south_entrances],
            },
            "elev": elev_grid,
        }


def _eye_height(obj: Any) -> float:
    height = EYE_HEIGHT_INFANTRY
    if getattr(obj, "is_aircraft", False):
        height = EYE_HEIGHT_AIRCRAFT
    elif getattr(obj, "is_balloon", False):
        height = EYE_HEIGHT_BALLOON
    elif getattr(obj, "is_tank", False):
        height = EYE_HEIGHT_TANK
    elif getattr(obj, "is_turret", False):
        height = EYE_HEIGHT_TURRET
    elif deployment.is_hq_object(obj):
        height = EYE_HEIGHT_HQ
    elif getattr(obj, "occupied_trench_id", None) is not None:
        height = EYE_HEIGHT_TRENCH
    return height


def dist_point_to_segment_sq(pt: tuple[float, float], seg_a: tuple[float, float], seg_b: tuple[float, float]) -> float:
    px, py = pt
    ax, ay = seg_a
    bx, by = seg_b
    dx, dy = bx - ax, by - ay
    denom = dx * dx + dy * dy
    if denom <= GEOM_EPS:
        return (px - ax) ** 2 + (py - ay) ** 2
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / denom))
    cx, cy = ax + t * dx, ay + t * dy
    return (px - cx) ** 2 + (py - cy) ** 2


def _point_near_polyline(px: float, py: float, pts: tuple[tuple[float, float], ...], radius: float) -> bool:
    r2 = radius * radius
    return any(dist_point_to_segment_sq((px, py), pts[i], pts[i + 1]) <= r2 for i in range(len(pts) - 1))


def _segment_intersection(
    a0: tuple[float, float], a1: tuple[float, float], b0: tuple[float, float], b1: tuple[float, float]
) -> tuple[float, float] | None:
    ax, ay = a1[0] - a0[0], a1[1] - a0[1]
    bx, by = b1[0] - b0[0], b1[1] - b0[1]
    denom = ax * by - ay * bx
    if abs(denom) < GEOM_EPS:
        return None
    dx, dy = b0[0] - a0[0], b0[1] - a0[1]
    t = (dx * by - dy * bx) / denom
    u = (dx * ay - dy * ax) / denom
    if 0.0 <= t <= 1.0 and 0.0 <= u <= 1.0:
        return (a0[0] + t * ax, a0[1] + t * ay)
    return None


def _compute_fords(
    roads: tuple[tuple[tuple[float, float], ...], ...], streams: tuple[StreamCourse, ...]
) -> tuple[tuple[float, float, float], ...]:
    fords: list[tuple[float, float, float]] = []
    for stream in streams:
        spts = stream.pts_xy
        for road in roads:
            for i in range(len(road) - 1):
                for j in range(len(spts) - 1):
                    hit = _segment_intersection(road[i], road[i + 1], spts[j], spts[j + 1])
                    if hit is None:
                        continue
                    if all((hit[0] - fx) ** 2 + (hit[1] - fy) ** 2 > 360.0 * 360.0 for fx, fy, _ in fords):
                        fords.append((hit[0], hit[1], FORD_RADIUS))
    return tuple(fords)


def _generate_woods(
    map_id: str,
    bounds: tuple[tuple[float, float], tuple[float, float]],
    summary: dict[str, Any],
    obstacles: tuple[list[tuple[float, float]], tuple[tuple[tuple[float, float], ...], ...], tuple[StreamCourse, ...]],
) -> tuple[WoodCopse, ...]:
    keep_clear, roads, streams = obstacles
    blocking_pct = float(summary.get("kept_blocking_wood_pct", 0.0) or 0.0)
    open_pct = float(summary.get("open_trees_pct", 0.0) or 0.0)
    if blocking_pct <= MIN_WOOD_PCT and open_pct <= MIN_WOOD_PCT:
        return ()
    (xmin, ymin), (xmax, ymax) = bounds
    area = max(1.0, (xmax - xmin) * (ymax - ymin))
    seed = int.from_bytes(hashlib.sha256(map_id.encode("utf-8")).digest()[:8], "little")
    rng = random.Random(seed)
    copses: list[WoodCopse] = []
    for pct, blocking in ((blocking_pct, True), (open_pct, False)):
        target_area = area * min(0.12, pct / 100.0)
        placed = 0.0
        for _ in range(90):
            if placed >= target_area:
                break
            rad = rng.uniform(MIN_WOOD_RADIUS, MAX_WOOD_RADIUS)
            wx = rng.uniform(xmin + rad + 600.0, xmax - rad - 600.0)
            wy = rng.uniform(ymin + rad + 1800.0, ymax - rad - 1800.0)
            if any((wx - kx) ** 2 + (wy - ky) ** 2 < (rad + 1100.0) ** 2 for kx, ky in keep_clear):
                continue
            if any(_point_near_polyline(wx, wy, s.pts_xy, rad + 250.0) for s in streams):
                continue
            if any(_point_near_polyline(wx, wy, r, rad * 0.75) for r in roads):
                continue
            copses.append(WoodCopse(wx, wy, rad, blocking))
            placed += math.pi * rad * rad
    return tuple(copses)


def find_map_json(map_id: str, maps_dir: Path = MAPS_DIR) -> Path:
    """Locate `<maps_dir>/<region>/<map_id>.json` by map id."""
    direct = maps_dir / map_id
    if direct.is_file():
        return direct
    slug = map_id.split("-")[0]
    candidate = maps_dir / slug / f"{map_id}.json"
    if candidate.is_file():
        return candidate
    matches = sorted(maps_dir.glob(f"*/{map_id}.json"))
    if matches:
        return matches[0]
    msg = f"Unknown map id {map_id!r} under {maps_dir}"
    raise FileNotFoundError(msg)


def load_battlefield_map(map_id: str = DEFAULT_MAP_ID, maps_dir: Path = MAPS_DIR) -> BattlefieldMap:
    """Load an authored battlefield JSON (and optional relief.json) into a `BattlefieldMap`."""
    path = find_map_json(map_id, maps_dir)
    doc = json.loads(path.read_text(encoding="utf-8"))
    raw_bounds = doc.get("grid", {}).get("playable_bounds_xy", [[-12440, -13860], [12440, 13860]])
    bounds = (
        (float(raw_bounds[0][0]), float(raw_bounds[0][1])),
        (float(raw_bounds[1][0]), float(raw_bounds[1][1])),
    )
    hqs = doc["hqs"]
    north_hq = (float(hqs["N"]["xy"][0]), float(hqs["N"]["xy"][1]))
    south_hq = (float(hqs["S"]["xy"][0]), float(hqs["S"]["xy"][1]))

    north_flags: list[tuple[str, float, float]] = []
    south_flags: list[tuple[str, float, float]] = []
    elev_pts: list[tuple[float, float, float]] = []

    for hq_side in ("N", "S"):
        info = hqs[hq_side]
        if "elevation_m" in info:
            elev_pts.append(
                (float(info["xy"][0]), float(info["xy"][1]), float(info["elevation_m"]) * METRES_TO_WORLD_Z)
            )

    for group in doc.get("flags", {}).values():
        for name, info in sorted(group.items()):
            fx, fy = float(info["xy"][0]), float(info["xy"][1])
            (north_flags if fy >= 0.0 else south_flags).append((name, fx, fy))
            if "elevation_m" in info:
                elev_pts.append((fx, fy, float(info["elevation_m"]) * METRES_TO_WORLD_Z))

    roads = tuple(
        tuple((float(p[0]), float(p[1])) for p in r.get("pts_xy", ()))
        for r in doc.get("roads", ())
        if len(r.get("pts_xy", ())) >= MIN_POLYLINE_PTS
    )
    streams = tuple(
        StreamCourse(
            name=str(s.get("name", "stream")),
            width_u=float(s.get("width_u", 140.0)),
            movement=str(s.get("movement", "open")),
            pts_xy=tuple((float(p[0]), float(p[1])) for p in s.get("pts_xy", ())),
        )
        for s in doc.get("streams", ())
        if len(s.get("pts_xy", ())) >= MIN_POLYLINE_PTS
    )
    if elev_pts and streams:
        valley_z = min(z for _, _, z in elev_pts) - 45.0
        for s in streams:
            for pt in s.pts_xy[::4]:
                elev_pts.append((pt[0], pt[1], valley_z))

    fords = _compute_fords(roads, streams)
    keep_clear = [north_hq, south_hq] + [(x, y) for _, x, y in north_flags + south_flags]
    woods = _generate_woods(
        doc.get("map_id", map_id),
        bounds,
        doc.get("woods_and_water_summary", {}),
        (keep_clear, roads, streams),
    )
    relief_path = path.parent / "relief.json"
    relief_hills: tuple[tuple[float, ...], ...] = ()
    if relief_path.is_file():
        rdoc = json.loads(relief_path.read_text(encoding="utf-8"))
        relief_hills = tuple(tuple(float(v) for v in row) for row in rdoc.get("hills", ()))

    front_lines = tuple((float(r[0]), float(r[1]), float(r[2])) for r in doc.get("front_lines", ()))
    family = str(doc.get("region", {}).get("stock_map_family") or "")
    north_ent, south_ent = _load_entrances(doc.get("entrances"), bounds)
    return BattlefieldMap(
        map_id=str(doc.get("map_id", map_id)),
        label=str(doc.get("label", map_id)),
        stock_map_family=family,
        bounds_xy=bounds,
        north_hq=north_hq,
        south_hq=south_hq,
        north_flags=tuple(north_flags),
        south_flags=tuple(south_flags),
        front_lines=front_lines,
        roads=roads,
        streams=streams,
        fords=fords,
        woods=woods,
        elevation_points=tuple(elev_pts),
        relief_hills=relief_hills,
        north_entrances=north_ent,
        south_entrances=south_ent,
    )


def _load_entrances(
    raw: Any, bounds: tuple[tuple[float, float], tuple[float, float]]
) -> tuple[tuple[MapEntrance, ...], tuple[MapEntrance, ...]]:
    north: list[MapEntrance] = []
    south: list[MapEntrance] = []
    if isinstance(raw, dict):
        for rows in raw.values():
            if not isinstance(rows, list):
                continue
            for item in rows:
                if not isinstance(item, dict) or "xy" not in item:
                    continue
                ex, ey = float(item["xy"][0]), float(item["xy"][1])
                ent = MapEntrance(
                    name=str(item.get("id", "EDGE")),
                    edge=str(item.get("edge", "north" if ey >= 0.0 else "south")),
                    x=ex,
                    y=ey,
                )
                (north if ey >= 0.0 else south).append(ent)
    if not north or not south:
        def_n, def_s = deployment.default_entrances_for_bounds(bounds)
        if not north:
            north = [MapEntrance(n, e, x, y) for n, e, x, y in def_n]
        if not south:
            south = [MapEntrance(n, e, x, y) for n, e, x, y in def_s]
    return tuple(north), tuple(south)


def parse_trench_template_lua(text: str) -> list[dict[str, Any]]:
    """Parse a stock `FAR_*_TMP_*.lua` table into `V2_BestAI_PurchaseTrenches` site rows."""
    rows: list[dict[str, Any]] = []
    for block in _BLOCK_RE.findall(text):
        xm = _X_RE.search(block)
        ym = _Y_RE.search(block)
        fm = _F_RE.search(block)
        om = _O_RE.search(block)
        if not (xm and ym and fm and om):
            continue
        rows.append(
            {
                "ObjectType": om.group(1),
                "Position": {"X": float(xm.group(1)), "Y": float(ym.group(1))},
                "Facing": float(fm.group(1)),
            }
        )
    return rows


def load_game_trench_template(
    modtools_lua: Path | None,
    stock_map_family: str,
    side: str,
    variant: int = 0,
) -> list[dict[str, Any]] | None:
    """Load the matching real game trench template for `stock_map_family` and `NORTH`/`SOUTH`."""
    if modtools_lua is None or not stock_map_family:
        return None
    tpl_dir = modtools_lua / "lua" / "TrenchTemplates"
    if not tpl_dir.is_dir():
        return None
    target_lower = f"{stock_map_family}_tmp_{side}_{variant:03d}.lua".lower()
    for candidate in sorted(tpl_dir.iterdir()):
        if candidate.name.lower() == target_lower:
            rows = parse_trench_template_lua(candidate.read_text(encoding="utf-8", errors="ignore"))
            return rows or None
    prefix_lower = f"{stock_map_family}_tmp_{side}_".lower()
    for candidate in sorted(tpl_dir.iterdir()):
        name_l = candidate.name.lower()
        if name_l.startswith(prefix_lower) and name_l.endswith(".lua") and "player" not in name_l:
            rows = parse_trench_template_lua(candidate.read_text(encoding="utf-8", errors="ignore"))
            return rows or None
    return None


def _move_obj(obj: Any, x: float, y: float) -> None:
    obj.x = float(x)
    obj.y = float(y)


def _reposition_flags(world: Any, cps: list[Any], targets: tuple[tuple[str, float, float], ...]) -> list[Any]:
    kept: list[Any] = []
    for cp, (_name, fx, fy) in zip(cps, targets, strict=False):
        _move_obj(cp, fx, fy)
        kept.append(cp)
    for extra in cps[len(targets) :]:
        world.kill_object(extra.id, count_as_loss=False)
    return kept


def _is_plain_defender_trench(obj: Any, owner_id: int) -> bool:
    return (
        obj.valid
        and obj.owner_id == owner_id
        and obj.classification == "Building"
        and not deployment.is_hq_object(obj)
        and not deployment.is_cp_object(obj)
        and deployment.MAGNET_STATE not in obj.states
        and not getattr(obj, "is_comm_trench", False)
        and int(getattr(obj, "max_occupation", 0) or 0) > 0
        and not (obj.is_wire or obj.is_turret or obj.is_balloon or getattr(obj, "is_mortar_spur", False))
    )


def _slot_companies_into_trenches(
    world: Any,
    comps: list[Any],
    trenches: list[Any],
    hq: Any,
    hq_offset: tuple[float, float],
) -> None:
    hq_dx, hq_dy = hq_offset
    for tr in trenches:
        if hasattr(tr, "occupants"):
            tr.occupants.clear()
    for comp in comps:
        old_tid = getattr(comp, "occupied_trench_id", None)
        if old_tid is not None:
            old_tr = world.objects.get(old_tid)
            if old_tr is not None and hasattr(old_tr, "occupants") and comp.id in old_tr.occupants:
                old_tr.occupants.remove(comp.id)
        comp.occupied_trench_id = None
        comp.states.discard("InTrench")
        comp.states.discard("ManningTrench")
    slots: list[Any] = []
    for tr in trenches:
        if getattr(tr, "is_comm_trench", False):
            continue
        cap = int(getattr(tr, "max_occupation", 0) or 0)
        if cap <= 0:
            continue
        slots.extend([tr] * cap)
    for idx, comp in enumerate(comps):
        if idx < len(slots):
            tr = slots[idx]
            _move_obj(comp, tr.x, tr.y)
            comp.occupied_trench_id = tr.id
            comp.states.add("InTrench")
            if hasattr(tr, "occupants") and comp.id not in tr.occupants:
                tr.occupants.append(comp.id)
        else:
            _move_obj(comp, hq.x + (idx - len(slots)) * hq_dx, hq.y + hq_dy)


def _reposition_defender_garrison(world: Any, handles: Any) -> None:
    south_flags = handles.enemy_cps
    if not south_flags:
        return
    owner_id = handles.human_player.id
    def_comps = [
        o
        for o in world.objects.values()
        if o.valid
        and o.owner_id == owner_id
        and o.classification == "Company"
        and not (o.is_artillery or o.is_tank or o.is_aircraft)
    ]
    def_trenches = [o for o in world.objects.values() if _is_plain_defender_trench(o, owner_id)]
    kept_trs: list[Any] = []
    for idx, flag in enumerate(south_flags):
        if idx < len(def_trenches):
            tr = def_trenches[idx]
            _move_obj(tr, flag.x, flag.y + 420.0)
            tr.facing = 90.0
            kept_trs.append(tr)
    for idx, flag in enumerate(south_flags):
        rear_idx = len(south_flags) + idx
        if rear_idx < len(def_trenches):
            tr = def_trenches[rear_idx]
            _move_obj(tr, flag.x, flag.y - 680.0)
            tr.facing = 90.0
            kept_trs.append(tr)
    kept_ids = {t.id for t in kept_trs}
    for tr in def_trenches:
        if tr.id not in kept_ids:
            world.kill_object(tr.id, count_as_loss=False)
    _slot_companies_into_trenches(world, def_comps, kept_trs, handles.enemy_hq, (240.0, 300.0))


def _reposition_duel_mgs(world: Any, handles: Any) -> None:
    for obj in list(handles.enemy_wires):
        if obj.valid:
            world.kill_object(obj.id, count_as_loss=False)
    handles.enemy_wires.clear()
    kept_turrets: list[Any] = []
    mg_turrets = [t for t in handles.enemy_turrets if t.valid and not getattr(t, "is_at_turret", False)]
    for idx, flag in enumerate(handles.enemy_cps):
        offset_x = 520.0 if idx % 2 == 0 else -520.0
        if idx < len(mg_turrets):
            tur = mg_turrets[idx]
            _move_obj(tur, flag.x + offset_x, flag.y + 380.0)
            tur.facing = 115.0 if offset_x > 0 else 65.0
            kept_turrets.append(tur)
    for extra in list(handles.enemy_turrets):
        if extra.valid and extra not in kept_turrets:
            world.kill_object(extra.id, count_as_loss=False)
    handles.enemy_turrets[:] = kept_turrets
    north_mg_type = "TURRET_MG_GERMAN" if handles.ai_player.faction == "Faction2" else "TURRET_MG_VICKERS"
    for idx, flag in enumerate(handles.ai_cps):
        offset_x = 520.0 if idx % 2 == 0 else -520.0
        tur = world.add_turret(
            name=f"NORTH_MG_{idx + 1}",
            obj_type=north_mg_type,
            owner_id=handles.ai_player.id,
            x=flag.x + offset_x,
            y=flag.y - 380.0,
        )
        tur.facing = 245.0 if offset_x > 0 else 295.0


def _reposition_scripted_defences(handles: Any) -> None:
    south_flags = handles.enemy_cps
    if not south_flags:
        return
    for idx, tur in enumerate(handles.enemy_turrets):
        if not tur.valid:
            continue
        flag = south_flags[idx % len(south_flags)]
        side_sign = 1.0 if idx % 2 == 0 else -1.0
        _move_obj(tur, flag.x + side_sign * 520.0, flag.y + 380.0)
        tur.facing = 115.0 if side_sign > 0 else 65.0
    for idx, wire in enumerate(handles.enemy_wires):
        if not wire.valid:
            continue
        flag = south_flags[idx % len(south_flags)]
        band = (idx // len(south_flags)) - 1
        _move_obj(wire, flag.x + band * 480.0, flag.y + 920.0)
        wire.facing = 90.0


def _reposition_attacker_staging(world: Any, handles: Any) -> None:
    owner_id = handles.ai_player.id
    north_hq = handles.ai_hq
    atk_trenches = [o for o in world.objects.values() if _is_plain_defender_trench(o, owner_id)]
    for idx, tr in enumerate(atk_trenches):
        anchor = handles.ai_cps[idx % len(handles.ai_cps)] if handles.ai_cps else north_hq
        _move_obj(tr, anchor.x + (idx // max(1, len(handles.ai_cps))) * 600.0, anchor.y - 420.0)
        tr.facing = 270.0
    atk_comps = [
        o
        for o in world.objects.values()
        if o.valid
        and o.owner_id == owner_id
        and o.classification == "Company"
        and not (o.is_artillery or o.is_aircraft or o.is_tank)
    ]
    _slot_companies_into_trenches(world, atk_comps, atk_trenches, north_hq, (260.0, -320.0))


def _reposition_side_assets(world: Any, handles: Any, bmap: BattlefieldMap, *, duel: bool) -> None:
    north_hq, south_hq = bmap.north_hq, bmap.south_hq
    _move_obj(handles.ai_hq, *north_hq)
    _move_obj(handles.enemy_hq, *south_hq)
    handles.ai_hq.facing = 270.0
    handles.enemy_hq.facing = 90.0
    (xmin, ymin), (xmax, ymax) = bmap.bounds_xy
    if hasattr(world, "playable_bounds"):
        world.playable_bounds = (xmin, ymin, xmax, ymax)
    deployment.spawn_map_entrances(world, handles.ai_player, handles.human_player, bmap)
    handles.ai_cps = _reposition_flags(world, list(handles.ai_cps), bmap.north_flags)
    handles.enemy_cps = _reposition_flags(world, list(handles.enemy_cps), bmap.south_flags)
    for i, gun in enumerate(list(handles.ai_heavy_arty) + list(handles.ai_light_arty)):
        _move_obj(gun, north_hq[0] + (i - 1.5) * 1800.0, min(bmap.bounds_xy[1][1] - 600.0, north_hq[1] + 700.0))
    if handles.ai_balloon is not None:
        _move_obj(handles.ai_balloon, north_hq[0] - 1200.0, north_hq[1] - 1800.0)
    for i, gun in enumerate(list(handles.human_arty)):
        _move_obj(gun, south_hq[0] + (i - 0.5) * 2000.0, max(bmap.bounds_xy[0][1] + 600.0, south_hq[1] - 700.0))
    if handles.enemy_balloon is not None:
        _move_obj(handles.enemy_balloon, south_hq[0] + 1200.0, south_hq[1] + 1800.0)
    _reposition_attacker_staging(world, handles)
    _reposition_defender_garrison(world, handles)
    if duel:
        _reposition_duel_mgs(world, handles)
    else:
        _reposition_scripted_defences(handles)


def _step_terrain_movement(world: Any, bmap: BattlefieldMap, prev_positions: dict[int, tuple[float, float]]) -> None:
    for obj in world.objects.values():
        if not obj.valid or obj.classification != "Company" or obj.is_aircraft or obj.is_artillery:
            continue
        if obj.occupied_trench_id is not None:
            obj.states.discard("IsInBrush")
            obj.states.discard("InCoverRegion")
            prev_positions[obj.id] = (obj.x, obj.y)
            continue
        prev = prev_positions.get(obj.id)
        if prev is not None and obj.x == prev[0] and obj.y == prev[1]:
            continue
        in_blocking_wood = bmap.in_woods(obj.x, obj.y, blocking_only=True)
        if (
            obj.is_tank
            and in_blocking_wood
            and prev is not None
            and not bmap.in_woods(prev[0], prev[1], blocking_only=True)
        ):
            # Stock PassabilityClassTypeDefs excludes DenseWoods from TankPassability.
            obj.x, obj.y = prev[0], prev[1]
            in_blocking_wood = False
        in_wood = in_blocking_wood or bmap.in_woods(obj.x, obj.y)
        if in_wood and not obj.is_tank and bool(getattr(world, "forest_hiding_enabled", True)):
            obj.states.add("IsInBrush")
            obj.states.add("InCoverRegion")
        else:
            obj.states.discard("IsInBrush")
            obj.states.discard("InCoverRegion")
        mult = (WOODS_TANK_MULT if obj.is_tank and in_blocking_wood else WOODS_INFANTRY_MULT) if in_wood else 1.0
        mult *= bmap.water_speed_mult(obj.x, obj.y)
        if prev is not None and mult < 1.0:
            obj.x = prev[0] + (obj.x - prev[0]) * mult
            obj.y = prev[1] + (obj.y - prev[1]) * mult
        prev_positions[obj.id] = (obj.x, obj.y)


def install_terrain_physics(world: Any, bmap: BattlefieldMap, *, forest_hiding: bool = True) -> None:
    """Wire elevation LOS, blocking woods, IsInBrush concealment, and stream crossing slows onto `world`."""
    world._terrain_bmap = bmap
    world._terrain_los_fn = bmap.has_los
    world.forest_hiding_enabled = bool(forest_hiding)
    prev_positions: dict[int, tuple[float, float]] = {}
    world.add_physics_hook(lambda w, _dt: _step_terrain_movement(w, bmap, prev_positions))

    raw_smoke = getattr(world, "_smoke_los_raw", None)
    base_smoke_los = firing_arcs.unwrap_directional_arc_los(
        raw_smoke if callable(raw_smoke) else world.is_los_blocked_by_smoke
    )
    world._smoke_los_raw = base_smoke_los
    r_fire2 = FOREST_FIRE_REVEAL_RADIUS * FOREST_FIRE_REVEAL_RADIUS

    def terrain_and_smoke_blocked(
        x0: float, y0: float, x1: float, y1: float, is_aircraft_observer: bool = False
    ) -> bool:
        if base_smoke_los(x0, y0, x1, y1, is_aircraft_observer=is_aircraft_observer):
            return True
        if is_aircraft_observer:
            return False
        if (
            getattr(world, "forest_hiding_enabled", True)
            and (x1 - x0) ** 2 + (y1 - y0) ** 2 > r_fire2
            and bmap.in_woods(x1, y1)
            and not bmap.in_woods(x0, y0)
        ):
            return True
        return not bmap.has_los(sim_truth.GroundPoint(x0, y0), sim_truth.GroundPoint(x1, y1))

    world.is_los_blocked_by_smoke = terrain_and_smoke_blocked
    if getattr(world, "_sim_truth_installed", False):
        firing_arcs.install_directional_combat_arcs(world)

    if not getattr(world, "_sim_truth_installed", False):

        def terrain_can_see(player_id: int, x: float, y: float) -> bool:
            if getattr(world, "custom_visibility", None) is not None:
                return bool(world.custom_visibility(player_id, x, y))
            if world.always_visible:
                return True
            return sim_truth.player_can_see_point(world, player_id, x, y, bmap=bmap)

        world.can_see_position = terrain_can_see


def synthetic_battlefield_map(
    map_id: str = "synthetic-test",
    *,
    woods: tuple[WoodCopse, ...] = (),
) -> BattlefieldMap:
    """Create a minimal deterministic `BattlefieldMap` fixture for unit and LOS tests."""
    return BattlefieldMap(
        map_id=map_id,
        label=map_id,
        stock_map_family="",
        bounds_xy=((-10000.0, -10000.0), (10000.0, 10000.0)),
        north_hq=(0.0, 8000.0),
        south_hq=(0.0, -8000.0),
        north_flags=(),
        south_flags=(),
        front_lines=(),
        roads=(),
        streams=(),
        fords=(),
        woods=woods,
        elevation_points=(),
    )


def apply_real_map(
    handles: Any,
    bmap: BattlefieldMap,
    *,
    modtools_lua: Path | None = None,
    duel: bool = True,
    variant: int = 0,
) -> dict[int, list[dict[str, Any]]]:
    """Apply real map geometry, terrain physics, and real game trench templates to `handles`."""
    earthworks.apply_trench_capacities(handles.world)
    _reposition_side_assets(handles.world, handles, bmap, duel=duel)
    install_terrain_physics(handles.world, bmap)
    templates: dict[int, list[dict[str, Any]]] = {}
    north_tpl = load_game_trench_template(modtools_lua, bmap.stock_map_family, "NORTH", variant=variant)
    south_tpl = load_game_trench_template(modtools_lua, bmap.stock_map_family, "SOUTH", variant=variant)
    if north_tpl:
        templates[handles.ai_player.id] = north_tpl
    if south_tpl:
        templates[handles.human_player.id] = south_tpl
    return templates
