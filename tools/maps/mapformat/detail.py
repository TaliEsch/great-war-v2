"""Offline battlefield scenery detailing for finished maps.

Reads a finished map read-only and writes a detailed copy into a separate
output directory, adding destructible SOB structures, passive TED decorations,
a natural-colour top-down picture, and an editor rebake checklist.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import struct
import time
import xml.etree.ElementTree as ET
from collections import Counter
from dataclasses import asdict, dataclass
from hashlib import sha256
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw

from tools.maps import editor
from tools.twwf.validation import require, unique

from . import approach, cpd, road_strip, scene, scenery, sob, ted
from . import ted_container as chunks
from .ted_content import SHORT, _name, fields

DEFAULT_CONFIG = Path(__file__).with_suffix(".json")
HALF = 0.5
TWO_PI = 2.0 * math.pi
FULL_CIRCLE_DEG = 360.0
HALF_CIRCLE_DEG = 180.0
MIN_POLY_NODES = 3
COORD_AXES = 2
BUILDING_CATEGORIES = frozenset({"building_intact", "building_ruin", "church_intact", "church_ruin"})
DIG_GUARD_CATEGORIES = BUILDING_CATEGORIES | frozenset({"wall"})
SOB_CHUNK_140_RE = re.compile(rb'<Chunk\s+Name="140"[^>]*>')
SOB_CHUNK_TAG_RE = re.compile(rb"<(/?)Chunk\b[^>]*?(/?)>")
WGS84_A = 6378137.0
WGS84_INV_F = 298.257222101
L93_PHI0_DEG = 46.5
L93_PHI1_DEG = 44.0
L93_PHI2_DEG = 49.0
L93_LAM0_DEG = 3.0
L93_X0 = 700000.0
L93_Y0 = 6600000.0
MIN_SEG_LEN = 1e-3
MIN_AXIS_LEN = 1.0
RGB_MAX = 255


def load_config(path: Path | None = None) -> dict[str, Any]:
    """Load fixed detailing parameters and tier recipes from the data file."""
    target = DEFAULT_CONFIG if path is None else Path(path)
    data = json.loads(target.read_text(encoding="utf-8"))
    require(isinstance(data, dict) and "tiers" in data and "guards" in data, "invalid detail config")
    return data


def wgs84_to_lambert93(lon_deg: np.ndarray, lat_deg: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Project WGS84 longitude/latitude arrays into EPSG:2154 (Lambert-93) metres."""
    flat = 1.0 / WGS84_INV_F
    ecc = math.sqrt(2.0 * flat - flat * flat)

    def iso_scalar(phi: float) -> float:
        es = ecc * math.sin(phi)
        return math.log(math.tan(math.pi / 4.0 + phi / 2.0) * ((1.0 - es) / (1.0 + es)) ** (ecc * HALF))

    def m_scalar(phi: float) -> float:
        s = math.sin(phi)
        return math.cos(phi) / math.sqrt(1.0 - ecc * ecc * s * s)

    phi0 = math.radians(L93_PHI0_DEG)
    phi1 = math.radians(L93_PHI1_DEG)
    phi2 = math.radians(L93_PHI2_DEG)
    lam0 = math.radians(L93_LAM0_DEG)
    exp_n = (math.log(m_scalar(phi1)) - math.log(m_scalar(phi2))) / (iso_scalar(phi2) - iso_scalar(phi1))
    const_c = (WGS84_A * m_scalar(phi1) * math.exp(exp_n * iso_scalar(phi1))) / exp_n
    y_pole = L93_Y0 + const_c * math.exp(-exp_n * iso_scalar(phi0))

    phi = np.radians(np.asarray(lat_deg, dtype=float))
    lam = np.radians(np.asarray(lon_deg, dtype=float))
    es = ecc * np.sin(phi)
    iso = np.log(np.tan(math.pi / 4.0 + phi * HALF) * ((1.0 - es) / (1.0 + es)) ** (ecc * HALF))
    rho = const_c * np.exp(-exp_n * iso)
    theta = exp_n * (lam - lam0)
    return L93_X0 + rho * np.sin(theta), y_pole - rho * np.cos(theta)


@dataclass(frozen=True)
class PeriodSheet:
    """Georeferenced pre-1914 map sheet used to reject post-1914 settlements."""

    rgb: np.ndarray
    en_bbox: tuple[float, float, float, float]
    kind: str = "etatmajor"

    def carmine_mask(self, cfg: dict[str, Any]) -> np.ndarray:
        """Return boolean mask of pre-1914 carmine building ink on an Etat-Major sheet."""
        ps = cfg["period_sheet"]
        rgb = self.rgb.astype(np.int16)
        r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
        return (
            (r >= ps["etatmajor_min_r"])
            & (r - g >= ps["etatmajor_min_r_minus_g"])
            & (r - b >= ps["etatmajor_min_r_minus_b"])
            & ((g - b) <= ps["etatmajor_max_g_minus_b"])
            & (g <= ps["etatmajor_max_g"])
        )

    def ink_count(self, mask: np.ndarray, east: float, north: float, radius_m: float) -> int | None:
        """Count period building pixels within radius_m of (east, north), or None if uncovered."""
        e_min, n_min, e_max, n_max = self.en_bbox
        if not (e_min <= east <= e_max and n_min <= north <= n_max):
            return None
        height, width = mask.shape
        px_x = (e_max - e_min) / max(1, width - 1)
        px_y = (n_max - n_min) / max(1, height - 1)
        col = round((east - e_min) / px_x)
        row = round((n_max - north) / px_y)
        rad_x = max(1, round(radius_m / px_x))
        rad_y = max(1, round(radius_m / px_y))
        patch = mask[
            max(0, row - rad_y) : min(height, row + rad_y + 1), max(0, col - rad_x) : min(width, col + rad_x + 1)
        ]
        return int(patch.sum())


def load_period_sheet(
    image_path: Path, en_bbox: tuple[float, float, float, float], kind: str = "etatmajor"
) -> PeriodSheet:
    """Load a period map sheet PNG and its EPSG:2154 bounding box read-only."""
    with Image.open(image_path) as img:
        rgb = np.asarray(img.convert("RGB"))
    e_min, n_min, e_max, n_max = map(float, en_bbox)
    require(e_max > e_min and n_max > n_min, "invalid period sheet bbox")
    return PeriodSheet(rgb=rgb, en_bbox=(e_min, n_min, e_max, n_max), kind=kind)


@dataclass(frozen=True)
class PlacedProp:
    """Single placed or inherited scenery object."""

    layer: str
    category: str
    prop_type: str
    x: float
    y: float
    z: float
    yaw_deg: float
    extent_xy: tuple[float, float]
    zone: str
    inherited: bool = False
    village: str = ""


@dataclass(frozen=True)
class DetailInputs:
    """Read-only input bundle for detailing one finished map."""

    source_dir: Path
    layout_path: Path
    osm_path: Path
    tier: str
    survey_path: Path | None = None
    period_sheet: PeriodSheet | None = None
    prior_dir: Path | None = None
    config_path: Path | None = None


@dataclass
class _RoadNetwork:
    """Sampled paved road curves extracted from the baked TED."""

    roads: list[dict[str, Any]]
    pts: np.ndarray
    tangs: np.ndarray
    widths: np.ndarray
    surface: np.ndarray

    def nearest(self, x: float, y: float) -> tuple[float, int]:
        """Return distance and sample index to the closest road centreline point."""
        dx = self.pts[:, 0] - x
        dy = self.pts[:, 1] - y
        d2 = dx * dx + dy * dy
        idx = int(np.argmin(d2))
        return math.sqrt(float(d2[idx])), idx


@dataclass
class _FieldContext:
    """Mutable working state while detailing one map."""

    cfg: dict[str, Any]
    recipe: dict[str, Any]
    layout: dict[str, Any]
    terrain: ted.Terrain
    z: np.ndarray
    mov: np.ndarray
    play_free: np.ndarray
    reserve: np.ndarray
    road_net: _RoadNetwork
    bldg_blocked: np.ndarray
    dress_blocked: np.ndarray
    front_setback: np.ndarray
    hqs: list[tuple[float, float, str]]
    flags: list[tuple[float, float, str, str]]
    entrances: list[tuple[float, float, str]]
    hqs_rc: list[tuple[int, int]]
    flags_rc: list[tuple[int, int]]
    gates_rc: list[tuple[int, int]]
    fl_xs: np.ndarray
    fl_mid: np.ndarray
    seam_y: float | None
    inherited_strip_locked: bool
    existing_trees: int
    sob_occ: np.ndarray
    rng: np.random.Generator
    placed: list[PlacedProp]
    placed_bldgs_xy: list[tuple[float, float]]
    flag_ring_counts: Counter[str]
    sob_count: int = 0
    ted_count: int = 0


def _world_to_rc(shape: tuple[int, int], x: float, y: float, cell_size: float) -> tuple[int, int]:
    h, w = shape
    c = round(x / cell_size + (w - 1) * HALF)
    r = round(y / cell_size + (h - 1) * HALF)
    return max(0, min(h - 1, r)), max(0, min(w - 1, c))


def _bilinear_z(z: np.ndarray, x: float, y: float, cell_size: float) -> float:
    h, w = z.shape
    c = float(np.clip(x / cell_size + (w - 1) * HALF, 0.0, w - 1.0))
    r = float(np.clip(y / cell_size + (h - 1) * HALF, 0.0, h - 1.0))
    r0, c0 = math.floor(r), math.floor(c)
    r1, c1 = min(r0 + 1, h - 1), min(c0 + 1, w - 1)
    fr, fc = r - r0, c - c0
    low = (1.0 - fc) * z[r0, c0] + fc * z[r0, c1]
    high = (1.0 - fc) * z[r1, c0] + fc * z[r1, c1]
    return float((1.0 - fr) * low + fr * high)


def _foundation_dev(
    z: np.ndarray, prop_xy_yaw: tuple[float, float, float], extent_xy: tuple[float, float], cell_size: float
) -> float:
    x, y, yaw_deg = prop_xy_yaw
    ex, ey = extent_xy
    zc = _bilinear_z(z, x, y, cell_size)
    th = math.radians(yaw_deg)
    ct, st = math.cos(th), math.sin(th)
    hx, hy = ex * HALF, ey * HALF
    max_dev = 0.0
    for sx in (-1.0, 0.0, 1.0):
        for sy in (-1.0, 0.0, 1.0):
            if sx == 0.0 and sy == 0.0:
                continue
            dx = sx * hx * ct - sy * hy * st
            dy = sx * hx * st + sy * hy * ct
            max_dev = max(max_dev, abs(_bilinear_z(z, x + dx, y + dy, cell_size) - zc))
    return max_dev


def _box_window(
    shape: tuple[int, int], xy: tuple[float, float], extent_xy: tuple[float, float], pad_u: float, cell_size: float
) -> tuple[int, int, int]:
    rad = HALF * math.hypot(extent_xy[0], extent_xy[1]) + pad_u
    n = math.ceil(rad / cell_size)
    r, c = _world_to_rc(shape, xy[0], xy[1], cell_size)
    return r, c, n


def _stamp_box(
    mask: np.ndarray, xy: tuple[float, float], extent_xy: tuple[float, float], pad_u: float, cell_size: float
) -> None:
    h, w = mask.shape
    r, c, n = _box_window((h, w), xy, extent_xy, pad_u, cell_size)
    mask[max(0, r - n) : min(h, r + n + 1), max(0, c - n) : min(w, c + n + 1)] = True


def _box_hits(
    mask: np.ndarray, xy: tuple[float, float], extent_xy: tuple[float, float], pad_u: float, cell_size: float
) -> bool:
    h, w = mask.shape
    r, c, n = _box_window((h, w), xy, extent_xy, pad_u, cell_size)
    if r - n < 0 or r + n >= h or c - n < 0 or c + n >= w:
        return True
    return bool(mask[r - n : r + n + 1, c - n : c + n + 1].any())


def _erode_box(mask: np.ndarray, radius: int) -> np.ndarray:
    h, w = mask.shape
    out = np.zeros((h, w), dtype=bool)
    win = 2 * radius + 1
    if h < win or w < win:
        return out
    sat = np.pad(mask.astype(np.int32), ((1, 0), (1, 0))).cumsum(0).cumsum(1)
    total = sat[win:, win:] - sat[:-win, win:] - sat[win:, :-win] + sat[:-win, :-win]
    out[radius : h - radius, radius : w - radius] = total == win * win
    return out


def _dilate_box(mask: np.ndarray, radius: int) -> np.ndarray:
    if radius <= 0:
        return mask.copy()
    padded = np.pad(mask.astype(np.int32), ((radius, radius), (radius, radius)))
    sat = np.pad(padded, ((1, 0), (1, 0))).cumsum(0).cumsum(1)
    win = 2 * radius + 1
    total = sat[win:, win:] - sat[:-win, win:] - sat[win:, :-win] + sat[:-win, :-win]
    return total > 0


def _uf_find(parent: list[int], idx: int) -> int:
    while parent[idx] != idx:
        parent[idx] = parent[parent[idx]]
        idx = parent[idx]
    return idx


def _extract_row_runs(mask: np.ndarray) -> tuple[list[list[tuple[int, int, int]]], int]:
    h, w = mask.shape
    padded = np.zeros((h, w + 2), dtype=np.int8)
    padded[:, 1:-1] = mask
    diff = np.diff(padded, axis=1)
    start_r, start_c = np.nonzero(diff == 1)
    _, end_c = np.nonzero(diff == -1)
    row_runs: list[list[tuple[int, int, int]]] = [[] for _ in range(h)]
    for run_id, (r, s, e) in enumerate(zip(start_r.tolist(), start_c.tolist(), end_c.tolist(), strict=True)):
        row_runs[r].append((s, e, run_id))
    return row_runs, len(start_r)


def _link_adjacent_rows(row_runs: list[list[tuple[int, int, int]]], parent: list[int]) -> None:
    for r in range(len(row_runs) - 1):
        upper = row_runs[r]
        lower = row_runs[r + 1]
        i = j = 0
        while i < len(upper) and j < len(lower):
            s0, e0, id0 = upper[i]
            s1, e1, id1 = lower[j]
            if s0 < e1 and s1 < e0:
                r0, r1 = _uf_find(parent, id0), _uf_find(parent, id1)
                if r0 != r1:
                    parent[r1] = r0
            if e0 <= e1:
                i += 1
            else:
                j += 1


def _connected_4(mask: np.ndarray, points: list[tuple[int, int]]) -> bool:
    if not points:
        return True
    if not all(mask[r, c] for r, c in points):
        return False
    row_runs, n_runs = _extract_row_runs(mask)
    parent = list(range(n_runs))
    _link_adjacent_rows(row_runs, parent)
    roots: set[int] = set()
    for r, c in points:
        hit = next((rid for s, e, rid in row_runs[r] if s <= c < e), -1)
        if hit < 0:
            return False
        roots.add(_uf_find(parent, hit))
    return len(roots) == 1


def _verify_routes(ctx: _FieldContext, sob_occ: np.ndarray) -> dict[str, Any]:
    clear_all = ctx.play_free & ~sob_occ
    foot = _erode_box(clear_all, approach.FOOT)
    foot_ok = _connected_4(foot, ctx.hqs_rc + ctx.flags_rc + ctx.gates_rc)

    interior = ctx.play_free & ~ctx.reserve & ~sob_occ
    foot_int = _erode_box(interior, approach.FOOT)
    tank_int = _erode_box(interior, approach.ARMOUR)
    obj_pts = ctx.hqs_rc + ctx.flags_rc
    tank_ok = _connected_4(tank_int, obj_pts)

    paired_failures = [idx for idx, (r, c) in enumerate(obj_pts) if approach.paired(tank_int, foot_int, (c, r)) is None]
    return {
        "foot_5cell_connected": foot_ok,
        "tank_11cell_connected": tank_ok,
        "paired_approaches_ok": len(paired_failures) == 0,
        "paired_failures": paired_failures,
        "all_pass": foot_ok and tank_ok and len(paired_failures) == 0,
    }


def _extract_roads(terrain: ted.Terrain, cfg: dict[str, Any]) -> _RoadNetwork:
    step_u = float(cfg["road_sample_step_u"])
    cell_size = float(cfg["cell_size_u"])
    extra_clear = float(cfg["guards"]["road_extra_clear_u"])
    h, w = terrain.shape
    roads: list[dict[str, Any]] = []
    for node in scene.splines(terrain):
        tex = road_strip.texture(node)
        if tex == road_strip.GRAVEL:
            kind = "gravel"
        elif tex.startswith("sp_dirtpath_") or tex == "sp_gravelroad_01.tga":
            kind = "track"
        else:
            continue
        knots = scene.knots(node)
        pts, tangs, widths = _sample_spline(knots, step_u)
        if pts:
            roads.append(
                {
                    "kind": kind,
                    "pts": np.array(pts, dtype=float),
                    "tangs": np.array(tangs, dtype=float),
                    "widths": np.array(widths, dtype=float),
                }
            )
    surface = np.zeros((h, w), dtype=bool)
    for road in roads:
        for (px, py), rw in zip(road["pts"], road["widths"], strict=True):
            rr, cc = _world_to_rc((h, w), float(px), float(py), cell_size)
            rad_c = math.ceil((float(rw) * HALF + extra_clear) / cell_size)
            surface[max(0, rr - rad_c) : min(h, rr + rad_c + 1), max(0, cc - rad_c) : min(w, cc + rad_c + 1)] = True
    if roads:
        all_pts = np.vstack([r["pts"] for r in roads])
        all_tangs = np.vstack([r["tangs"] for r in roads])
        all_widths = np.concatenate([r["widths"] for r in roads])
    else:
        all_pts = np.zeros((0, 2), dtype=float)
        all_tangs = np.zeros((0, 2), dtype=float)
        all_widths = np.zeros(0, dtype=float)
    return _RoadNetwork(roads=roads, pts=all_pts, tangs=all_tangs, widths=all_widths, surface=surface)


def _sample_spline(
    knots: list[tuple[float, float, float, float]], step_u: float
) -> tuple[list[tuple[float, float]], list[tuple[float, float]], list[float]]:
    pts: list[tuple[float, float]] = []
    tangs: list[tuple[float, float]] = []
    widths: list[float] = []
    for i in range(len(knots) - 1):
        x0, y0, _, w0 = knots[i]
        x1, y1, _, w1 = knots[i + 1]
        seg = math.hypot(x1 - x0, y1 - y0)
        if seg < MIN_SEG_LEN:
            continue
        tx, ty = (x1 - x0) / seg, (y1 - y0) / seg
        steps = max(1, math.ceil(seg / step_u))
        for s in range(steps):
            t = s / steps
            pts.append((x0 + t * (x1 - x0), y0 + t * (y1 - y0)))
            tangs.append((tx, ty))
            widths.append(w0 + t * (w1 - w0))
    return pts, tangs, widths


def _layout_frame(layout: dict[str, Any]) -> tuple[float, float, float, float, float]:
    e0, n0 = layout["grid"]["origin_en_epsg2154"]
    cy = float(layout["grid"]["corridor_y_center"])
    th = math.radians(float(layout["region"]["attack_bearing_deg"]))
    return float(e0), float(n0), cy, math.cos(th), math.sin(th)


def _local_to_en(layout: dict[str, Any], x: float, y: float, units_per_m: float) -> tuple[float, float]:
    e0, n0, cy, ct, st = _layout_frame(layout)
    xm, ym = x / units_per_m, (y + cy) / units_per_m
    return float(e0 + xm * ct + ym * st), float(n0 - xm * st + ym * ct)


def _project_osm_way(
    nds: list[tuple[float, float]], layout: dict[str, Any], units_per_m: float
) -> tuple[np.ndarray, np.ndarray]:
    e0, n0, cy, ct, st = _layout_frame(layout)
    lons = np.array([p[0] for p in nds], dtype=float)
    lats = np.array([p[1] for p in nds], dtype=float)
    ee, nn = wgs84_to_lambert93(lons, lats)
    xs = ((ee - e0) * ct - (nn - n0) * st) * units_per_m
    ys = ((ee - e0) * st + (nn - n0) * ct) * units_per_m - cy
    return xs, ys


def _nearest_village(cx: float, cy_pt: float, v_centers: list[tuple[str, float, float]], max_rad: float) -> str:
    vname = "Outlying Farm"
    best_d = max_rad
    for vn, vx, vy in v_centers:
        d = math.hypot(cx - vx, cy_pt - vy)
        if d <= best_d:
            best_d = d
            vname = vn
    return vname


def _extract_osm_features(
    osm_path: Path, layout: dict[str, Any], survey: dict[str, Any] | None, cfg: dict[str, Any]
) -> tuple[list[dict[str, Any]], list[dict[str, Any]], dict[str, int]]:
    osm = json.loads(osm_path.read_text(encoding="utf-8"))
    nodes = {el["id"]: (float(el["lon"]), float(el["lat"])) for el in osm["elements"] if el["type"] == "node"}
    v_centers = _survey_village_centers(survey)
    modern_tags = frozenset(cfg["modern_building_tags"])
    modern_prefixes = tuple(cfg["modern_key_prefixes"])
    units_per_m = float(cfg["units_per_metre"])
    inset = float(cfg["guards"]["edge_inset_u"])
    min_area = float(cfg["min_building_area_m2"])
    v_rad = float(cfg["guards"]["village_match_radius_u"])
    (pw, plo), (pe, phi) = layout["grid"]["playable_bounds_xy"]

    churches: list[dict[str, Any]] = []
    buildings: list[dict[str, Any]] = []
    stats = {"modern_tag_skipped": 0, "small_shed_skipped": 0}
    for el in osm["elements"]:
        if el.get("type") != "way":
            continue
        tags = el.get("tags") or {}
        btag = tags.get("building")
        if not btag:
            continue
        if btag in modern_tags or any(k.startswith(modern_prefixes) for k in tags):
            stats["modern_tag_skipped"] += 1
            continue
        nds = [nodes[i] for i in el.get("nodes", []) if i in nodes]
        if len(nds) < MIN_POLY_NODES:
            continue
        rec = _osm_building_record(
            nds, tags, layout, (units_per_m, inset, min_area, v_rad), ((pw, plo, pe, phi), v_centers)
        )
        if rec is None:
            stats["small_shed_skipped"] += 1
            continue
        if rec.pop("is_church"):
            churches.append(rec)
        else:
            buildings.append(rec)
    return buildings, churches, stats


def _survey_village_centers(survey: dict[str, Any] | None) -> list[tuple[str, float, float]]:
    if not survey:
        return []
    sites = survey.get("terrain_features", {}).get("villages_and_historic_sites", {})
    return [
        (str(v["name"]), float(v["world_xy_local"][0]), float(v["world_xy_local"][1]))
        for v in sites.get("villages_and_hamlets", [])
    ]


def _osm_building_record(
    nds: list[tuple[float, float]],
    tags: dict[str, Any],
    layout: dict[str, Any],
    params: tuple[float, float, float, float],
    bounds_villages: tuple[tuple[float, float, float, float], list[tuple[str, float, float]]],
) -> dict[str, Any] | None:
    units_per_m, inset, min_area, v_rad = params
    (pw, plo, pe, phi), v_centers = bounds_villages
    xs, ys = _project_osm_way(nds, layout, units_per_m)
    cx, cy_pt = float(xs.mean()), float(ys.mean())
    if not (pw + inset <= cx <= pe - inset and plo + inset <= cy_pt <= phi - inset):
        return None
    area_m2 = HALF * abs(float(np.dot(xs, np.roll(ys, -1)) - np.dot(ys, np.roll(xs, -1)))) / (units_per_m * units_per_m)
    if area_m2 < min_area:
        return None
    dx, dy = xs - cx, ys - cy_pt
    cov = np.cov(np.vstack([dx, dy]))
    _, eigvecs = np.linalg.eigh(cov)
    major = eigvecs[:, 1]
    yaw_deg = math.degrees(math.atan2(float(major[1]), float(major[0]))) % HALF_CIRCLE_DEG
    btag = str(tags.get("building", ""))
    return {
        "x": cx,
        "y": cy_pt,
        "yaw_deg": yaw_deg,
        "area_m2": area_m2,
        "btag": btag,
        "village": _nearest_village(cx, cy_pt, v_centers, v_rad),
        "is_church": btag in ("church", "chapel") or tags.get("amenity") == "place_of_worship",
        "historic_core": False,
    }


def _cluster_indices(points: list[tuple[float, float]], eps_u: float) -> list[list[int]]:
    n = len(points)
    visited = [False] * n
    clusters: list[list[int]] = []
    eps2 = eps_u * eps_u
    for i in range(n):
        if visited[i]:
            continue
        comp: list[int] = []
        stack = [i]
        visited[i] = True
        while stack:
            u = stack.pop()
            comp.append(u)
            ux, uy = points[u]
            for v in range(n):
                if not visited[v]:
                    vx, vy = points[v]
                    if (ux - vx) ** 2 + (uy - vy) ** 2 <= eps2:
                        visited[v] = True
                        stack.append(v)
        clusters.append(comp)
    return clusters


def _filter_by_period_sheet(
    buildings: list[dict[str, Any]],
    sheet: PeriodSheet | None,
    layout: dict[str, Any],
    cfg: dict[str, Any],
) -> tuple[list[dict[str, Any]], dict[str, int]]:
    stats = {"period_sheet_rejected_villages": 0, "period_sheet_rejected_buildings": 0, "historic_core_buildings": 0}
    if sheet is None or sheet.kind != "etatmajor" or not buildings:
        return buildings, stats
    ps = cfg["period_sheet"]
    units_per_m = float(cfg["units_per_metre"])
    ink_mask = sheet.carmine_mask(cfg)
    clusters = _cluster_indices([(b["x"], b["y"]) for b in buildings], float(ps["cluster_radius_m"]) * units_per_m)

    keep: list[dict[str, Any]] = []
    for comp in clusters:
        if len(comp) >= int(ps["village_min_buildings"]):
            covered, ink_total = _cluster_sheet_ink(
                buildings, comp, sheet, ink_mask, (layout, units_per_m, float(ps["village_ink_radius_m"]))
            )
            if covered and ink_total < int(ps["village_min_ink_pixels"]):
                stats["period_sheet_rejected_villages"] += 1
                stats["period_sheet_rejected_buildings"] += len(comp)
                continue
        for idx in comp:
            rec = buildings[idx]
            east, north = _local_to_en(layout, rec["x"], rec["y"], units_per_m)
            cnt = sheet.ink_count(ink_mask, east, north, float(ps["building_core_radius_m"]))
            if cnt is not None and cnt >= int(ps["building_core_min_pixels"]):
                rec["historic_core"] = True
                stats["historic_core_buildings"] += 1
            keep.append(rec)
    return keep, stats


def _cluster_sheet_ink(
    buildings: list[dict[str, Any]],
    comp: list[int],
    sheet: PeriodSheet,
    ink_mask: np.ndarray,
    proj: tuple[dict[str, Any], float, float],
) -> tuple[bool, int]:
    layout, units_per_m, rad_m = proj
    covered = False
    max_ink = 0
    for idx in comp:
        east, north = _local_to_en(layout, buildings[idx]["x"], buildings[idx]["y"], units_per_m)
        cnt = sheet.ink_count(ink_mask, east, north, rad_m)
        if cnt is not None:
            covered = True
            max_ink = max(max_ink, cnt)
    return covered, max_ink


def _zone_of(ctx: _FieldContext, x: float, y: float) -> str:
    dist_f = abs(y - float(np.interp(x, ctx.fl_xs, ctx.fl_mid)))
    guards = ctx.cfg["guards"]
    if dist_f <= float(guards["zone_front_max_u"]):
        return "front"
    if dist_f <= float(guards["zone_mid_max_u"]):
        return "mid"
    return "rear"


def _dist_to_front_mid(ctx: _FieldContext, x: float, y: float) -> float:
    return abs(y - float(np.interp(x, ctx.fl_xs, ctx.fl_mid)))


def _is_in_captured_strip(ctx: _FieldContext, y: float) -> bool:
    return ctx.seam_y is not None and y < ctx.seam_y


def _try_admit_sob(ctx: _FieldContext, x: float, y: float, extent_xy: tuple[float, float]) -> bool:
    cell_size = float(ctx.cfg["cell_size_u"])
    pad_u = float(ctx.cfg["guards"]["sob_route_pad_u"])
    rx, ry = round(x, 1), round(y, 1)
    trial = ctx.sob_occ.copy()
    _stamp_box(trial, (rx, ry), extent_xy, pad_u, cell_size)
    if not _verify_routes(ctx, trial)["all_pass"]:
        return False
    ctx.sob_occ[:] = trial
    return True


def _classify_prop_type(prop_type: str, cfg: dict[str, Any]) -> str:
    pools = cfg["pools"]
    lookup = {
        pools["church_intact"]: "church_intact",
        pools["church_ruin"]: "church_ruin",
        pools["small_house"]: "building_intact",
        pools["barn"]: "building_intact",
        pools["ruin_sob"]: "building_ruin",
        pools["ruin_frag_sob"]: "ruin_frag",
        pools["ruin_frag_ted"]: "ruin_frag",
        pools["garden"]: "garden",
        pools["tree_dead"]: "tree_dead",
        pools["tree_live"]: "tree_live",
        pools["pole"]: "pole",
        **dict.fromkeys(pools["intact_houses"], "building_intact"),
        **dict.fromkeys(pools["ruin_ted"], "building_ruin"),
        **dict.fromkeys(pools["walls"], "wall"),
        **dict.fromkeys(pools["farm_props"], "farm_prop"),
        **dict.fromkeys(pools["wrecks"], "wreck"),
    }
    if prop_type in lookup:
        return lookup[prop_type]
    if prop_type.upper().startswith("P_TREE_"):
        return "tree_live"
    return "camp"


def _read_sob_destructibles(sob_path: Path, cfg: dict[str, Any]) -> list[dict[str, Any]]:
    raw = sob_path.read_bytes()
    root = ET.fromstring(raw.decode("utf-8-sig"))
    extents = cfg["destructible_extents"]
    found: list[dict[str, Any]] = []
    for obj in root.findall('.//Chunk[@Name="125"]'):
        otype = obj.findtext(
            'Chunk[@Name="126"]/MicroChunk[@Name="GameModeClass::MAP_OBJECT_TYPE_NAME_MICROCHUNK"]/String'
        )
        if not otype or otype not in extents:
            continue
        pos_txt = obj.findtext('Chunk[@Name="141"]/Chunk/MicroChunk[@Name="POSITION_DATAPACK_CHUNK"]/Vector3')
        face_txt = obj.findtext('Chunk[@Name="141"]/Chunk/MicroChunk[@Name="FACING_DATAPACK_CHUNK"]/Facing')
        if not pos_txt:
            continue
        px, py, pz = (float(v) for v in pos_txt.split())
        yaw = float(face_txt.split()[-1]) if face_txt else 0.0
        found.append({"type": otype, "x": px, "y": py, "z": pz, "yaw_deg": yaw})
    return found


def _inherit_prior_strip(ctx: _FieldContext, prior_dir: Path) -> dict[str, int]:
    """Carry SOB destructibles and TED decorations from prior depth into y < seam_y."""
    stats = {"inherited_sob": 0, "inherited_sob_skipped": 0, "inherited_ted": 0}
    if ctx.seam_y is None:
        return stats
    shift_u = float(ctx.layout.get("shift", {}).get("units", 0.0))
    if shift_u <= 0.0:
        return stats
    (pw, plo), (pe, _) = ctx.layout["grid"]["playable_bounds_xy"]
    cell_size = float(ctx.cfg["cell_size_u"])
    extents = ctx.cfg["destructible_extents"]

    prior_sobs = sorted(prior_dir.glob("*_SHARED.sob"))
    require(len(prior_sobs) == 1, "expected one prior _SHARED.sob")
    for rec in _read_sob_destructibles(prior_sobs[0], ctx.cfg):
        ny = round(rec["y"] - shift_u, 1)
        nx = round(rec["x"], 1)
        if not (pw <= nx <= pe and plo <= ny < ctx.seam_y):
            continue
        ex, ey = map(float, extents[rec["type"]])
        cat = _classify_prop_type(rec["type"], ctx.cfg)
        guard_mask = ctx.bldg_blocked if cat in BUILDING_CATEGORIES else ctx.dress_blocked
        if _box_hits(guard_mask, (nx, ny), (ex, ey), 0.0, cell_size) or not _try_admit_sob(ctx, nx, ny, (ex, ey)):
            stats["inherited_sob_skipped"] += 1
            continue
        nz = round(_bilinear_z(ctx.z, nx, ny, cell_size), 2)
        ctx.placed.append(
            PlacedProp(
                "SOB",
                cat,
                rec["type"],
                nx,
                ny,
                nz,
                round(rec["yaw_deg"], 1),
                (ex, ey),
                _zone_of(ctx, nx, ny),
                True,
                "Inherited",
            )
        )
        ctx.sob_count += 1
        stats["inherited_sob"] += 1
        if cat in BUILDING_CATEGORIES:
            ctx.placed_bldgs_xy.append((nx, ny))

    stats["inherited_ted"] = _inherit_prior_ted(ctx, prior_dir, shift_u)
    return stats


def _inherit_prior_ted(ctx: _FieldContext, prior_dir: Path, shift_u: float) -> int:
    prior_teds = sorted(prior_dir.glob("*.ted"))
    require(len(prior_teds) == 1, "expected one prior .ted")
    prior_terrain = ted.Terrain(prior_teds[0].read_bytes())
    (pw, plo), (pe, _) = ctx.layout["grid"]["playable_bounds_xy"]
    cell_size = float(ctx.cfg["cell_size_u"])
    dedup_u = float(ctx.cfg["guards"]["inherit_dedup_u"])
    existing_xy = [
        (_name(fields(scene._child(item, scenery.HEADER))[3]), xyz[0], xyz[1])
        for _, xyz, item, _ in scene._props(ctx.terrain)
    ]
    added = 0
    for _, (px, py, _), item, comp in scene._props(prior_terrain):
        ny = round(py - shift_u, 1)
        nx = round(px, 1)
        if not (pw <= nx <= pe and plo <= ny < float(ctx.seam_y)):
            continue
        kind = _name(fields(scene._child(item, scenery.HEADER))[3])
        if any(k == kind and math.hypot(nx - ex, ny - ey) <= dedup_u for k, ex, ey in existing_xy):
            continue
        pos_f = fields(scene._child(comp, scene.TRANSFORM))
        yaw = float(scene.XYZ.unpack(pos_f[1])[2]) if 1 in pos_f else 0.0
        cat = _classify_prop_type(kind, ctx.cfg)
        ext = tuple(map(float, ctx.cfg["decoration_extents"].get(cat, [70.0, 70.0])))
        nz = round(_bilinear_z(ctx.z, nx, ny, cell_size), 2)
        ctx.placed.append(
            PlacedProp("TED", cat, kind, nx, ny, nz, round(yaw, 1), ext, _zone_of(ctx, nx, ny), True, "Inherited")
        )
        ctx.ted_count += 1
        added += 1
    return added


def _place_churches(ctx: _FieldContext, osm_churches: list[dict[str, Any]]) -> None:
    guards = ctx.cfg["guards"]
    cell_size = float(ctx.cfg["cell_size_u"])
    max_slope = float(guards["max_foundation_dev_u"]) + float(guards["church_slope_bonus_u"])
    radii = [float(r) for r in guards["church_search_radii_u"]]
    step_deg = int(guards["church_search_step_deg"])
    for ch_rec in osm_churches:
        cx, cy_pt = ch_rec["x"], ch_rec["y"]
        if ctx.inherited_strip_locked and _is_in_captured_strip(ctx, cy_pt):
            continue
        ruined = _dist_to_front_mid(ctx, cx, cy_pt) <= float(ctx.recipe["church_ruined_within_u"])
        ptype = ctx.cfg["pools"]["church_ruin"] if ruined else ctx.cfg["pools"]["church_intact"]
        ex, ey = map(float, ctx.cfg["destructible_extents"][ptype])
        _try_place_one_church(ctx, ch_rec, ptype, (ex, ey), (radii, step_deg, max_slope, cell_size, ruined))


def _try_place_one_church(
    ctx: _FieldContext,
    ch_rec: dict[str, Any],
    ptype: str,
    extent_xy: tuple[float, float],
    params: tuple[list[float], int, float, float, bool],
) -> None:
    radii, step_deg, max_slope, cell_size, ruined = params
    cx, cy_pt = ch_rec["x"], ch_rec["y"]
    for rad in radii:
        angles = [0] if rad == 0.0 else list(range(0, int(FULL_CIRCLE_DEG), step_deg))
        for ang in angles:
            tx = cx + rad * math.cos(math.radians(ang))
            ty = cy_pt + rad * math.sin(math.radians(ang))
            if ctx.inherited_strip_locked and _is_in_captured_strip(ctx, ty):
                continue
            if _box_hits(ctx.bldg_blocked, (tx, ty), extent_xy, 0.0, cell_size):
                continue
            if _foundation_dev(ctx.z, (tx, ty, ch_rec["yaw_deg"]), extent_xy, cell_size) > max_slope:
                continue
            if not _try_admit_sob(ctx, tx, ty, extent_xy):
                continue
            nz = round(_bilinear_z(ctx.z, tx, ty, cell_size), 2)
            ctx.placed.append(
                PlacedProp(
                    "SOB",
                    "church_ruin" if ruined else "church_intact",
                    ptype,
                    round(tx, 1),
                    round(ty, 1),
                    nz,
                    round(ch_rec["yaw_deg"], 1),
                    extent_xy,
                    _zone_of(ctx, tx, ty),
                    _is_in_captured_strip(ctx, ty),
                    ch_rec["village"],
                )
            )
            ctx.placed_bldgs_xy.append((tx, ty))
            ctx.sob_count += 1
            return


def _score_building_candidates(
    ctx: _FieldContext, osm_bldgs: list[dict[str, Any]]
) -> list[tuple[float, dict[str, Any]]]:
    if len(ctx.road_net.pts) == 0:
        return []
    guards = ctx.cfg["guards"]
    max_road = float(guards["max_road_distance_u"])
    min_verge = float(guards["min_road_verge_u"])
    ideal_road = float(guards["ideal_road_distance_u"])
    flag_pad = float(guards["flag_inner_pad_u"]) + float(guards["flag_ring_bonus_margin_u"])
    flag_ring = float(guards["flag_capture_ring_u"])
    flag_bonus_val = float(guards["flag_ring_bonus_u"])
    core_bonus_val = float(ctx.cfg["period_sheet"]["historic_core_bonus_u"])
    jitter_max = float(guards["jitter_max_u"])

    scored: list[tuple[float, dict[str, Any]]] = []
    for b in osm_bldgs:
        if ctx.inherited_strip_locked and _is_in_captured_strip(ctx, b["y"]):
            continue
        d_road, r_idx = ctx.road_net.nearest(b["x"], b["y"])
        if d_road > max_road:
            continue
        if d_road - float(ctx.road_net.widths[r_idx]) * HALF < min_verge:
            continue
        score = abs(d_road - ideal_road) + float(ctx.rng.uniform(0.0, jitter_max))
        if b.get("historic_core"):
            score += core_bonus_val
        if ctx.flags:
            min_fd = min(math.hypot(b["x"] - fx, b["y"] - fy) for fx, fy, _, _ in ctx.flags)
            if flag_pad <= min_fd <= flag_ring:
                score += flag_bonus_val
        scored.append((score, b))
    scored.sort(key=lambda item: item[0])
    return scored


def _choose_building_asset(
    ctx: _FieldContext, rec: dict[str, Any], zone: str
) -> tuple[str, str, str, tuple[float, float]]:
    pools = ctx.cfg["pools"]
    is_ruin = float(ctx.rng.random()) < float(ctx.recipe["ruin_prob"][zone])
    if is_ruin:
        if float(ctx.rng.random()) < float(ctx.cfg["guards"]["ruin_ted_share"]):
            pool = pools["ruin_ted"]
            ptype = pool[int(ctx.rng.integers(0, len(pool)))]
            return "TED", "building_ruin", ptype, tuple(map(float, ctx.cfg["decoration_extents"]["building_ruin"]))
        ptype = pools["ruin_sob"]
        return "SOB", "building_ruin", ptype, tuple(map(float, ctx.cfg["destructible_extents"][ptype]))
    if rec["area_m2"] > float(ctx.cfg["barn_min_area_m2"]) and rec["village"] == "Outlying Farm":
        ptype = pools["barn"]
    elif rec["area_m2"] < float(ctx.cfg["small_house_max_area_m2"]):
        ptype = pools["small_house"]
    else:
        pool = pools["intact_houses"]
        ptype = pool[int(ctx.rng.integers(0, len(pool)))]
    return "SOB", "building_intact", ptype, tuple(map(float, ctx.cfg["destructible_extents"][ptype]))


def _place_buildings(ctx: _FieldContext, osm_bldgs: list[dict[str, Any]]) -> None:
    guards = ctx.cfg["guards"]
    cell_size = float(ctx.cfg["cell_size_u"])
    max_bldgs = int(ctx.recipe["max_buildings"])
    min_space = float(ctx.recipe["min_spacing_u"])
    max_slope = float(guards["max_foundation_dev_u"])
    flag_ring = float(guards["flag_capture_ring_u"])
    max_per_flag = int(guards["max_buildings_per_flag_ring"])
    per_village_cap = max(int(guards["per_village_min_cap"]), int(max_bldgs * float(guards["per_village_share"])))
    village_counts: Counter[str] = Counter(p.village for p in ctx.placed if p.category in BUILDING_CATEGORIES)

    for _, rec in _score_building_candidates(ctx, osm_bldgs):
        if len(ctx.placed_bldgs_xy) >= max_bldgs:
            break
        if village_counts[rec["village"]] >= per_village_cap:
            continue
        bx, by = rec["x"], rec["y"]
        if any(math.hypot(bx - px, by - py) < min_space for px, py in ctx.placed_bldgs_xy):
            continue
        near_flag = next((fk for fx, fy, fk, _ in ctx.flags if math.hypot(bx - fx, by - fy) <= flag_ring), None)
        if near_flag is not None and ctx.flag_ring_counts[near_flag] >= max_per_flag:
            continue
        zone = _zone_of(ctx, bx, by)
        layer, cat, ptype, ext = _choose_building_asset(ctx, rec, zone)
        if _box_hits(ctx.bldg_blocked, (bx, by), ext, 0.0, cell_size):
            continue
        if _foundation_dev(ctx.z, (bx, by, rec["yaw_deg"]), ext, cell_size) > max_slope:
            continue
        if layer == "SOB" and (
            ctx.sob_count + 1 >= int(ctx.recipe["max_sob_props"]) or not _try_admit_sob(ctx, bx, by, ext)
        ):
            continue
        if layer == "TED" and ctx.ted_count + 1 >= int(ctx.recipe["max_ted_props"]):
            continue
        nz = round(_bilinear_z(ctx.z, bx, by, cell_size), 2)
        ctx.placed.append(
            PlacedProp(
                layer,
                cat,
                ptype,
                round(bx, 1),
                round(by, 1),
                nz,
                round(rec["yaw_deg"], 1),
                ext,
                zone,
                _is_in_captured_strip(ctx, by),
                rec["village"],
            )
        )
        ctx.placed_bldgs_xy.append((bx, by))
        village_counts[rec["village"]] += 1
        if near_flag is not None:
            ctx.flag_ring_counts[near_flag] += 1
        if layer == "SOB":
            ctx.sob_count += 1
        else:
            ctx.ted_count += 1


def _place_ruin_frags(ctx: _FieldContext, bp: PlacedProp) -> None:
    guards = ctx.cfg["guards"]
    pools = ctx.cfg["pools"]
    cell_size = float(ctx.cfg["cell_size_u"])
    if bp.category not in ("building_ruin", "church_ruin"):
        return
    sob_ext = tuple(map(float, ctx.cfg["destructible_extents"][pools["ruin_frag_sob"]]))
    ted_ext = tuple(map(float, ctx.cfg["decoration_extents"]["ruin_frag"]))
    for k in range(int(ctx.recipe["frags_per_ruin"])):
        ang = float(ctx.rng.uniform(0.0, TWO_PI))
        dist_f = float(ctx.rng.uniform(float(guards["ruin_frag_min_dist_u"]), float(guards["ruin_frag_max_dist_u"])))
        fx, fy = bp.x + dist_f * math.cos(ang), bp.y + dist_f * math.sin(ang)
        if (ctx.inherited_strip_locked and _is_in_captured_strip(ctx, fy)) or _box_hits(
            ctx.dress_blocked, (fx, fy), ted_ext, 0.0, cell_size
        ):
            continue
        use_sob = k == 0 and ctx.sob_count + 1 < int(ctx.recipe["max_sob_props"]) - int(guards["sob_reserve_ruin_frag"])
        yaw = round(float(ctx.rng.uniform(0.0, HALF_CIRCLE_DEG)), 1)
        nz = round(_bilinear_z(ctx.z, fx, fy, cell_size), 2)
        if use_sob and _try_admit_sob(ctx, fx, fy, sob_ext):
            ctx.placed.append(
                PlacedProp(
                    "SOB",
                    "ruin_frag",
                    pools["ruin_frag_sob"],
                    round(fx, 1),
                    round(fy, 1),
                    nz,
                    yaw,
                    sob_ext,
                    bp.zone,
                    bp.inherited,
                    bp.village,
                )
            )
            ctx.sob_count += 1
        elif ctx.ted_count + 1 < int(ctx.recipe["max_ted_props"]):
            ctx.placed.append(
                PlacedProp(
                    "TED",
                    "ruin_frag",
                    pools["ruin_frag_ted"],
                    round(fx, 1),
                    round(fy, 1),
                    nz,
                    yaw,
                    ted_ext,
                    bp.zone,
                    bp.inherited,
                    bp.village,
                )
            )
            ctx.ted_count += 1


def _place_yard_walls(ctx: _FieldContext, bp: PlacedProp, walls_added: int) -> int:
    guards = ctx.cfg["guards"]
    pools = ctx.cfg["pools"]
    cell_size = float(ctx.cfg["cell_size_u"])
    sob_limit = int(ctx.recipe["max_sob_props"]) - int(guards["sob_reserve_wall"])
    if walls_added >= int(ctx.recipe["max_walls"]) or ctx.sob_count + 1 >= sob_limit or len(ctx.road_net.pts) == 0:
        return walls_added
    _, r_idx = ctx.road_net.nearest(bp.x, bp.y)
    rx, ry = float(ctx.road_net.pts[r_idx, 0]), float(ctx.road_net.pts[r_idx, 1])
    ax, ay = bp.x - rx, bp.y - ry
    an = math.hypot(ax, ay)
    if an <= MIN_AXIS_LEN:
        return walls_added
    ax, ay = ax / an, ay / an
    px, py = -ay, ax
    wall_mask = ctx.dress_blocked | ctx.front_setback
    for w_i in range(int(ctx.recipe["walls_per_bldg"])):
        if walls_added >= int(ctx.recipe["max_walls"]) or ctx.sob_count + 1 >= sob_limit:
            break
        off_back = float(guards["wall_back_base_u"]) + (w_i // 2) * float(guards["wall_back_step_u"])
        off_side = (w_i - 1) * float(guards["wall_side_step_u"])
        wx, wy = bp.x + ax * off_back + px * off_side, bp.y + ay * off_back + py * off_side
        if ctx.inherited_strip_locked and _is_in_captured_strip(ctx, wy):
            continue
        wtype = pools["walls"][w_i % len(pools["walls"])]
        wext = tuple(map(float, ctx.cfg["destructible_extents"][wtype]))
        if _box_hits(wall_mask, (wx, wy), wext, 0.0, cell_size) or _box_hits(
            ctx.sob_occ, (wx, wy), wext, 0.0, cell_size
        ):
            continue
        if not _try_admit_sob(ctx, wx, wy, wext):
            continue
        nz = round(_bilinear_z(ctx.z, wx, wy, cell_size), 2)
        ctx.placed.append(
            PlacedProp(
                "SOB",
                "wall",
                wtype,
                round(wx, 1),
                round(wy, 1),
                nz,
                round(bp.yaw_deg, 1),
                wext,
                bp.zone,
                bp.inherited,
                bp.village,
            )
        )
        walls_added += 1
        ctx.sob_count += 1
    return walls_added


def _place_garden_and_orchard(ctx: _FieldContext, bp: PlacedProp) -> None:
    guards = ctx.cfg["guards"]
    pools = ctx.cfg["pools"]
    cell_size = float(ctx.cfg["cell_size_u"])
    g_ext = tuple(map(float, ctx.cfg["decoration_extents"]["garden"]))
    t_ext = tuple(map(float, ctx.cfg["decoration_extents"]["tree_live"]))
    for _ in range(int(ctx.recipe["bushes_per_bldg"])):
        if ctx.ted_count + 1 >= int(ctx.recipe["max_ted_props"]):
            break
        ang = float(ctx.rng.uniform(0.0, TWO_PI))
        dist_g = float(ctx.rng.uniform(float(guards["garden_min_dist_u"]), float(guards["garden_max_dist_u"])))
        gx, gy = bp.x + dist_g * math.cos(ang), bp.y + dist_g * math.sin(ang)
        if (ctx.inherited_strip_locked and _is_in_captured_strip(ctx, gy)) or _box_hits(
            ctx.dress_blocked, (gx, gy), g_ext, 0.0, cell_size
        ):
            continue
        nz = round(_bilinear_z(ctx.z, gx, gy, cell_size), 2)
        ctx.placed.append(
            PlacedProp(
                "TED",
                "garden",
                pools["garden"],
                round(gx, 1),
                round(gy, 1),
                nz,
                round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1),
                g_ext,
                bp.zone,
                bp.inherited,
                bp.village,
            )
        )
        ctx.ted_count += 1
    for _ in range(int(ctx.recipe["trees_per_bldg"])):
        if ctx.ted_count + 1 >= int(ctx.recipe["max_ted_props"]):
            break
        ang = float(ctx.rng.uniform(0.0, TWO_PI))
        dist_t = float(ctx.rng.uniform(float(guards["orchard_min_dist_u"]), float(guards["orchard_max_dist_u"])))
        tx, ty = bp.x + dist_t * math.cos(ang), bp.y + dist_t * math.sin(ang)
        if (ctx.inherited_strip_locked and _is_in_captured_strip(ctx, ty)) or _box_hits(
            ctx.dress_blocked, (tx, ty), t_ext, 0.0, cell_size
        ):
            continue
        dead = float(ctx.rng.random()) < float(ctx.recipe["dead_tree_share"][bp.zone])
        ttype = pools["tree_dead"] if dead else pools["tree_live"]
        nz = round(_bilinear_z(ctx.z, tx, ty, cell_size), 2)
        ctx.placed.append(
            PlacedProp(
                "TED",
                "tree_dead" if dead else "tree_live",
                ttype,
                round(tx, 1),
                round(ty, 1),
                nz,
                round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1),
                t_ext,
                bp.zone,
                bp.inherited,
                bp.village,
            )
        )
        ctx.ted_count += 1


def _place_farm_prop(ctx: _FieldContext, bp: PlacedProp, farm_added: int) -> int:
    guards = ctx.cfg["guards"]
    pools = ctx.cfg["pools"]
    cell_size = float(ctx.cfg["cell_size_u"])
    sob_limit = int(ctx.recipe["max_sob_props"]) - int(guards["sob_reserve_farm"])
    if farm_added >= int(ctx.recipe["farm_props_target"]) or ctx.sob_count + 1 >= sob_limit:
        return farm_added
    ftype = pools["farm_props"][farm_added % len(pools["farm_props"])]
    fext = tuple(map(float, ctx.cfg["destructible_extents"][ftype]))
    for try_k in range(int(guards["farm_tries"])):
        ang = float(ctx.rng.uniform(0.0, TWO_PI))
        rad_f = float(guards["farm_base_dist_u"]) + float(guards["farm_step_dist_u"]) * try_k
        fx, fy = round(bp.x + rad_f * math.cos(ang), 1), round(bp.y + rad_f * math.sin(ang), 1)
        if ctx.inherited_strip_locked and _is_in_captured_strip(ctx, fy):
            continue
        if not _box_hits(ctx.dress_blocked | ctx.sob_occ, (fx, fy), fext, 0.0, cell_size) and _try_admit_sob(
            ctx, fx, fy, fext
        ):
            nz = round(_bilinear_z(ctx.z, fx, fy, cell_size), 2)
            ctx.placed.append(
                PlacedProp(
                    "SOB",
                    "farm_prop",
                    ftype,
                    fx,
                    fy,
                    nz,
                    round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1),
                    fext,
                    bp.zone,
                    bp.inherited,
                    bp.village,
                )
            )
            ctx.sob_count += 1
            return farm_added + 1
    return farm_added


def _place_building_dressing(ctx: _FieldContext) -> None:
    buildings = [
        p for p in ctx.placed if p.category in BUILDING_CATEGORIES and not (ctx.inherited_strip_locked and p.inherited)
    ]
    walls_added = 0
    farm_added = 0
    for bp in buildings:
        _place_ruin_frags(ctx, bp)
        walls_added = _place_yard_walls(ctx, bp, walls_added)
        _place_garden_and_orchard(ctx, bp)
        farm_added = _place_farm_prop(ctx, bp, farm_added)


def _place_roadside_poles_and_trees(ctx: _FieldContext) -> None:
    guards = ctx.cfg["guards"]
    pools = ctx.cfg["pools"]
    cell_size = float(ctx.cfg["cell_size_u"])
    pole_ext = tuple(map(float, ctx.cfg["decoration_extents"]["pole"]))
    pole_pts: list[tuple[float, float]] = []
    for road in ctx.road_net.roads:
        if road["kind"] != "gravel":
            continue
        acc = 0.0
        for i in range(1, len(road["pts"])):
            p0, p1 = road["pts"][i - 1], road["pts"][i]
            acc += math.hypot(float(p1[0] - p0[0]), float(p1[1] - p0[1]))
            if acc < float(ctx.recipe["pole_step_u"]):
                continue
            acc = 0.0
            tx, ty = float(road["tangs"][i, 0]), float(road["tangs"][i, 1])
            off = float(road["widths"][i]) * HALF + float(guards["pole_road_offset_u"])
            px, py = float(p1[0] - ty * off), float(p1[1] + tx * off)
            if (ctx.inherited_strip_locked and _is_in_captured_strip(ctx, py)) or _dist_to_front_mid(
                ctx, px, py
            ) < float(ctx.recipe["pole_front_skip_u"]):
                continue
            if _box_hits(ctx.dress_blocked, (px, py), pole_ext, 0.0, cell_size) or any(
                math.hypot(px - qx, py - qy) < float(guards["pole_min_gap_u"]) for qx, qy in pole_pts
            ):
                continue
            if ctx.ted_count + 1 >= int(ctx.recipe["max_ted_props"]):
                break
            nz = round(_bilinear_z(ctx.z, px, py, cell_size), 2)
            ctx.placed.append(
                PlacedProp(
                    "TED",
                    "pole",
                    pools["pole"],
                    round(px, 1),
                    round(py, 1),
                    nz,
                    round(math.degrees(math.atan2(ty, tx)), 1),
                    pole_ext,
                    _zone_of(ctx, px, py),
                    _is_in_captured_strip(ctx, py),
                    "",
                )
            )
            pole_pts.append((px, py))
            ctx.ted_count += 1
    _place_roadside_trees(ctx)


def _place_roadside_trees(ctx: _FieldContext) -> None:
    if len(ctx.road_net.pts) == 0:
        return
    guards = ctx.cfg["guards"]
    pools = ctx.cfg["pools"]
    cell_size = float(ctx.cfg["cell_size_u"])
    t_ext = tuple(map(float, ctx.cfg["decoration_extents"]["tree_live"]))
    target = int(ctx.recipe["roadside_trees_target"])
    rt_added = 0
    for _ in range(target * int(guards["farm_tries"])):
        if rt_added >= target or ctx.ted_count + 1 >= int(ctx.recipe["max_ted_props"]):
            break
        r_idx = int(ctx.rng.integers(0, len(ctx.road_net.pts)))
        rx, ry = float(ctx.road_net.pts[r_idx, 0]), float(ctx.road_net.pts[r_idx, 1])
        tx, ty = float(ctx.road_net.tangs[r_idx, 0]), float(ctx.road_net.tangs[r_idx, 1])
        side_s = 1.0 if rt_added % 2 == 0 else -1.0
        off = float(ctx.road_net.widths[r_idx]) * HALF + float(
            ctx.rng.uniform(float(guards["roadside_tree_min_off_u"]), float(guards["roadside_tree_max_off_u"]))
        )
        px, py = rx + side_s * (-ty) * off, ry + side_s * tx * off
        if (ctx.inherited_strip_locked and _is_in_captured_strip(ctx, py)) or _box_hits(
            ctx.dress_blocked, (px, py), t_ext, 0.0, cell_size
        ):
            continue
        zname = _zone_of(ctx, px, py)
        dead = float(ctx.rng.random()) < float(ctx.recipe["dead_tree_share"][zname])
        ttype = pools["tree_dead"] if dead else pools["tree_live"]
        nz = round(_bilinear_z(ctx.z, px, py, cell_size), 2)
        ctx.placed.append(
            PlacedProp(
                "TED",
                "tree_dead" if dead else "tree_live",
                ttype,
                round(px, 1),
                round(py, 1),
                nz,
                round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1),
                t_ext,
                zname,
                _is_in_captured_strip(ctx, py),
                "",
            )
        )
        rt_added += 1
        ctx.ted_count += 1


def _place_wrecks_and_camps(ctx: _FieldContext) -> None:
    guards = ctx.cfg["guards"]
    pools = ctx.cfg["pools"]
    cell_size = float(ctx.cfg["cell_size_u"])
    (pw, plo), (pe, phi) = ctx.layout["grid"]["playable_bounds_xy"]
    w_ext = tuple(map(float, ctx.cfg["decoration_extents"]["wreck"]))
    w_margin = float(guards["wreck_edge_margin_u"])
    w_target = int(ctx.recipe["wrecks_target"])
    wrecks_added = 0
    if pe - pw > 2.0 * w_margin and phi - plo > 2.0 * w_margin:
        for _ in range(w_target * 2 * int(guards["farm_tries"])):
            if wrecks_added >= w_target or ctx.ted_count + 1 >= int(ctx.recipe["max_ted_props"]):
                break
            wx = float(ctx.rng.uniform(pw + w_margin, pe - w_margin))
            wy = float(np.interp(wx, ctx.fl_xs, ctx.fl_mid)) + float(
                ctx.rng.normal(0.0, float(guards["wreck_front_sigma_u"]))
            )
            if not (plo + w_margin <= wy <= phi - w_margin) or (
                ctx.inherited_strip_locked and _is_in_captured_strip(ctx, wy)
            ):
                continue
            if _box_hits(ctx.dress_blocked, (wx, wy), w_ext, 0.0, cell_size):
                continue
            wtype = pools["wrecks"][wrecks_added % len(pools["wrecks"])]
            nz = round(_bilinear_z(ctx.z, wx, wy, cell_size), 2)
            ctx.placed.append(
                PlacedProp(
                    "TED",
                    "wreck",
                    wtype,
                    round(wx, 1),
                    round(wy, 1),
                    nz,
                    round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1),
                    w_ext,
                    _zone_of(ctx, wx, wy),
                    _is_in_captured_strip(ctx, wy),
                    "",
                )
            )
            wrecks_added += 1
            ctx.ted_count += 1
    _place_camps(ctx)


def _place_camps(ctx: _FieldContext) -> None:
    guards = ctx.cfg["guards"]
    pools = ctx.cfg["pools"]
    cell_size = float(ctx.cfg["cell_size_u"])
    target = int(ctx.recipe["camp_props_target"])
    camp_added = 0
    per_hq = max(1, target // 3)
    for hx, hy, _ in ctx.hqs:
        hq_added = 0
        for _ in range(per_hq * int(guards["farm_tries"])):
            if camp_added >= target or hq_added >= per_hq or ctx.sob_count + 1 >= int(ctx.recipe["max_sob_props"]):
                break
            ang = float(ctx.rng.uniform(0.0, TWO_PI))
            rad = float(ctx.rng.uniform(float(guards["hq_camp_min_radius_u"]), float(guards["hq_camp_max_radius_u"])))
            cx, cy_p = hx + rad * math.cos(ang), hy + rad * math.sin(ang)
            if abs(cy_p - hy) < float(guards["hq_socket_half_width_u"]) or (
                ctx.inherited_strip_locked and _is_in_captured_strip(ctx, cy_p)
            ):
                continue
            ctype = pools["camp_rear"][camp_added % len(pools["camp_rear"])]
            cext = tuple(map(float, ctx.cfg["destructible_extents"][ctype]))
            if _box_hits(ctx.dress_blocked | ctx.sob_occ, (cx, cy_p), cext, 0.0, cell_size) or not _try_admit_sob(
                ctx, cx, cy_p, cext
            ):
                continue
            nz = round(_bilinear_z(ctx.z, cx, cy_p, cell_size), 2)
            ctx.placed.append(
                PlacedProp(
                    "SOB",
                    "camp",
                    ctype,
                    round(cx, 1),
                    round(cy_p, 1),
                    nz,
                    round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1),
                    cext,
                    _zone_of(ctx, cx, cy_p),
                    _is_in_captured_strip(ctx, cy_p),
                    "",
                )
            )
            camp_added += 1
            hq_added += 1
            ctx.sob_count += 1
    _place_forward_sandbags(ctx, camp_added)


def _place_forward_sandbags(ctx: _FieldContext, camp_added: int) -> None:
    guards = ctx.cfg["guards"]
    pools = ctx.cfg["pools"]
    cell_size = float(ctx.cfg["cell_size_u"])
    target = int(ctx.recipe["camp_props_target"])
    (pw, _), (pe, _) = ctx.layout["grid"]["playable_bounds_xy"]
    sb_type = pools["camp_forward"]
    sb_ext = tuple(map(float, ctx.cfg["destructible_extents"][sb_type]))
    edge_u = float(guards["forward_sandbag_edge_u"])
    if pe - pw <= 2.0 * edge_u:
        return
    sb_mask = ctx.dress_blocked | ctx.front_setback
    for _ in range(target * 4):
        if camp_added >= target or ctx.sob_count + 1 >= int(ctx.recipe["max_sob_props"]):
            break
        wx = float(ctx.rng.uniform(pw + edge_u, pe - edge_u))
        side_sign = -1.0 if camp_added % 2 == 0 else 1.0
        wy = float(np.interp(wx, ctx.fl_xs, ctx.fl_mid)) + side_sign * float(
            ctx.rng.uniform(float(guards["forward_sandbag_min_u"]), float(guards["forward_sandbag_max_u"]))
        )
        if (ctx.inherited_strip_locked and _is_in_captured_strip(ctx, wy)) or _box_hits(
            sb_mask | ctx.sob_occ, (wx, wy), sb_ext, 0.0, cell_size
        ):
            continue
        if not _try_admit_sob(ctx, wx, wy, sb_ext):
            continue
        nz = round(_bilinear_z(ctx.z, wx, wy, cell_size), 2)
        ctx.placed.append(
            PlacedProp(
                "SOB",
                "camp",
                sb_type,
                round(wx, 1),
                round(wy, 1),
                nz,
                round(float(ctx.rng.uniform(0.0, HALF_CIRCLE_DEG)), 1),
                sb_ext,
                _zone_of(ctx, wx, wy),
                _is_in_captured_strip(ctx, wy),
                "",
            )
        )
        camp_added += 1
        ctx.sob_count += 1


def _pack_len_str(text: str) -> bytes:
    raw = text.encode("ascii")
    return SHORT.pack(len(raw)) + raw


def _pack_field(key: int, payload: bytes) -> bytes:
    return bytes((key, len(payload))) + payload


def _build_ted_prop(prop: PlacedProp, uid: int, seq: int, cfg: dict[str, Any]) -> tuple[int, list[tuple[int, Any]]]:
    td = cfg["ted_defaults"]
    color = scene.XYZ.pack(*(float(v) for v in td["color"]))
    packed_uid = scene.UINT.pack(uid)
    header = (
        _pack_field(3, _pack_len_str(prop.prop_type))
        + _pack_field(30, packed_uid)
        + _pack_field(32, _pack_len_str(str(td["faction"])))
    )
    actor = (
        _pack_field(0, b"\x00")
        + _pack_field(1, b"\x00")
        + _pack_field(2, scene.UINT.pack(0))
        + _pack_field(3, b"\x00")
        + _pack_field(7, b"\x01")
        + _pack_field(5, b"\x00")
        + _pack_field(6, color)
    )
    name = (
        _pack_field(0, _pack_len_str(f"{prop.prop_type}_{seq:03d}"))
        + _pack_field(1, SHORT.pack(0))
        + _pack_field(2, SHORT.pack(0))
        + _pack_field(3, packed_uid)
        + _pack_field(4, color)
        + _pack_field(5, scene.UINT.pack(int(td["campaign_start_marker_id"])))
        + _pack_field(6, b"\x00")
        + _pack_field(7, struct.pack("<i", int(td["campaign_team_id"])))
    )
    pos = (
        _pack_field(0, scene.XYZ.pack(prop.x, prop.y, prop.z))
        + _pack_field(1, scene.XYZ.pack(0.0, 0.0, prop.yaw_deg))
        + _pack_field(2, b"\x00")
        + _pack_field(3, struct.pack("<f", 0.0))
    )
    blocks = (actor, name, pos)
    node = (
        scene.OBJECT,
        [
            (scenery.HEADER, header),
            *(
                (scene.COMPONENT, [(scenery.LABEL, _pack_len_str(label)), (tag, block)])
                for (tag, label), block in zip(scenery.COMPONENTS, blocks, strict=True)
            ),
        ],
    )
    return scenery.with_uid(node, uid)


def _write_ted_with_props(terrain: ted.Terrain, new_props: list[PlacedProp], cfg: dict[str, Any]) -> bytes:
    existing_nodes = [item for _, _, item, _ in scene._props(terrain)]
    last_uid = max((scenery.uid(item) for item in existing_nodes), default=0)
    added_nodes = [_build_ted_prop(prop, last_uid + i, i, cfg) for i, prop in enumerate(new_props, 1)]
    all_nodes = existing_nodes + added_nodes
    groups = list(terrain.groups)
    groups[2] = chunks.streams((140, all_nodes))
    data = chunks.encode(groups)
    verify = ted.Terrain(data)
    placed_nodes = [item for _, _, item, _ in scene._props(verify)]
    unique((scenery.uid(item), item) for item in placed_nodes)
    require(len(placed_nodes) == len(all_nodes), "ted scenery count mismatch")
    return data


def _find_chunk_140_close(raw: bytes) -> int:
    start_m = SOB_CHUNK_140_RE.search(raw)
    require(start_m is not None, "missing Chunk 140 in _SHARED.sob")
    depth = 1
    for m in SOB_CHUNK_TAG_RE.finditer(raw, start_m.end()):
        is_close = bool(m.group(1))
        is_self = bool(m.group(2))
        if is_self:
            continue
        depth += -1 if is_close else 1
        if depth == 0:
            return m.start()
    require(False, "unclosed Chunk 140 in _SHARED.sob")
    return -1


def _format_sob_prop_xml(prop: PlacedProp, editor_id: int, seq: int, cfg: dict[str, Any], nl: str) -> str:
    sd = cfg["sob_defaults"]
    col = " ".join(f"{float(v):.6f}" for v in sd["color"])
    name_str = f"{prop.prop_type}_{seq:03d}"
    lines = [
        '\t\t<Chunk Name="125" Id="125">',
        '\t\t\t<Chunk Name="126" Id="126">',
        '\t\t\t\t<MicroChunk Name="GameModeClass::MAP_OBJECT_TYPE_NAME_MICROCHUNK" Id="3">',
        f"\t\t\t\t\t<String>{prop.prop_type}</String>",
        "\t\t\t\t</MicroChunk>",
        '\t\t\t\t<MicroChunk Name="GameModeClass::MAP_OBJECT_EDITOR_ID_MICROCHUNK" Id="30">',
        f"\t\t\t\t\t<Int32>{editor_id}</Int32>",
        "\t\t\t\t</MicroChunk>",
        '\t\t\t\t<MicroChunk Name="GameModeClass::MAP_OBJECT_FACTION_NAME_MICROCHUNK" Id="32">',
        f"\t\t\t\t\t<String>{sd['faction']}</String>",
        "\t\t\t\t</MicroChunk>",
        "\t\t\t</Chunk>",
        '\t\t\t<Chunk Name="141" Id="141">',
        '\t\t\t\t<Chunk Name="142" Id="142">',
        "\t\t\t\t\t<String>PositionComponent</String>",
        "\t\t\t\t</Chunk>",
        '\t\t\t\t<Chunk Name="-280295719" Id="-280295719">',
        '\t\t\t\t\t<MicroChunk Name="POSITION_DATAPACK_CHUNK" Id="0">',
        f"\t\t\t\t\t\t<Vector3>{prop.x:.6f} {prop.y:.6f} {prop.z:.6f}</Vector3>",
        "\t\t\t\t\t</MicroChunk>",
        '\t\t\t\t\t<MicroChunk Name="FACING_DATAPACK_CHUNK" Id="1">',
        f"\t\t\t\t\t\t<Facing>0.000000 0.000000 {prop.yaw_deg:.6f}</Facing>",
        "\t\t\t\t\t</MicroChunk>",
        '\t\t\t\t\t<MicroChunk Name="HIDE_DATAPACK_CHUNK" Id="2">',
        "\t\t\t\t\t\t<Bool>false</Bool>",
        "\t\t\t\t\t</MicroChunk>",
        '\t\t\t\t\t<MicroChunk Name="Z_OFFSET_DATAPACK_CHUNK" Id="3">',
        "\t\t\t\t\t\t<Float>0.000000</Float>",
        "\t\t\t\t\t</MicroChunk>",
        "\t\t\t\t</Chunk>",
        "\t\t\t</Chunk>",
        '\t\t\t<Chunk Name="141" Id="141">',
        '\t\t\t\t<Chunk Name="142" Id="142">',
        "\t\t\t\t\t<String>ActorAnimationComponent</String>",
        "\t\t\t\t</Chunk>",
        '\t\t\t\t<Chunk Name="806420605" Id="806420605">',
        '\t\t\t\t\t<MicroChunk Name="REFLECTS_DATAPACK_CHUNK" Id="0"><Bool>false</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="REFRACTS_DATAPACK_CHUNK" Id="1"><Bool>false</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="LOD_CUTOFF_DATAPACK_CHUNK" Id="2"><Int32>0</Int32></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="USE_ALTERNATE_MODEL_DATAPACK_CHUNK" Id="3"><Bool>false</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="ADD_TO_SCENE_DATAPACK_CHUNK" Id="7"><Bool>true</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="NEAR_CAMERA_FADE_CHUNK" Id="5"><Bool>false</Bool></MicroChunk>',
        f'\t\t\t\t\t<MicroChunk Name="MODEL_COLORIZATION_VALUE_CHUNK" Id="6"><Vector3>{col}</Vector3></MicroChunk>',
        "\t\t\t\t</Chunk>",
        "\t\t\t</Chunk>",
        '\t\t\t<Chunk Name="141" Id="141">',
        '\t\t\t\t<Chunk Name="142" Id="142">',
        "\t\t\t\t\t<String>NameComponent</String>",
        "\t\t\t\t</Chunk>",
        '\t\t\t\t<Chunk Name="2053167279" Id="2053167279">',
        f'\t\t\t\t\t<MicroChunk Name="NAME_DATAPACK_MICROCHUNK" Id="0"><String>{name_str}</String></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="GROUP_NAME_DATAPACK_MICROCHUNK" Id="1"><String></String></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="HINT_NAME_DATAPACK_MICROCHUNK" Id="2"><String></String></MicroChunk>',
        f'\t\t\t\t\t<MicroChunk Name="EDITOR_ID_DATAPACK_MICROCHUNK" Id="3"><Int32>{editor_id}</Int32></MicroChunk>',
        f'\t\t\t\t\t<MicroChunk Name="SOB_OBJ_COLOR_DATAPACK_MICROCHUNK" Id="4"><Vector3>{col}</Vector3></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="CAMPAIGN_START_MARKER_ID_MICROCHUNK" Id="5">',
        f"\t\t\t\t\t\t<Int32>{int(sd['campaign_start_marker_id'])}</Int32>",
        "\t\t\t\t\t</MicroChunk>",
        '\t\t\t\t\t<MicroChunk Name="IS_CAMPAIGN_START_MARKER_MICROCHUNK" Id="6"><Bool>false</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="CAMPAIGN_TEAM_ID_MICROCHUNK" Id="7">',
        f"\t\t\t\t\t\t<Int32>{int(sd['campaign_team_id'])}</Int32>",
        "\t\t\t\t\t</MicroChunk>",
        "\t\t\t\t</Chunk>",
        "\t\t\t</Chunk>",
        '\t\t\t<Chunk Name="141" Id="141">',
        '\t\t\t\t<Chunk Name="142" Id="142">',
        "\t\t\t\t\t<String>StructureComponent</String>",
        "\t\t\t\t</Chunk>",
        '\t\t\t\t<Chunk Name="-376668946" Id="-376668946">',
        '\t\t\t\t\t<MicroChunk Name="NAME_DATAPACK_CHUNK" Id="0"><String></String></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="SKIP_PLACEMENT_CHECKS_CHUNK" Id="1"><Bool>false</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="SKIP_FRIENDLY_REGION_CHECK_CHUNK" Id="2"><Bool>false</Bool></MicroChunk>',
        "\t\t\t\t</Chunk>",
        "\t\t\t</Chunk>",
        "\t\t</Chunk>",
    ]
    return nl.join(lines) + nl


def _append_sob_props(sob_path: Path, raw: bytes, props: list[PlacedProp], cfg: dict[str, Any]) -> bytes:
    original = sob.Objects(sob_path, raw)
    if not props:
        return original.serialize()
    used_ids = [int(obj["id"].rsplit("#", 1)[1]) for obj in original.doc["objects"]]
    next_id = max(used_ids, default=0) + 1
    nl = "\r\n" if b"\r\n" in raw else "\n"
    insert_at = _find_chunk_140_close(raw)
    chunks_xml = "".join(_format_sob_prop_xml(prop, next_id + i, i + 1, cfg, nl) for i, prop in enumerate(props))
    prefix = b"" if raw[:insert_at].endswith((b"\n", b"\r")) else nl.encode("ascii")
    updated_raw = raw[:insert_at] + prefix + chunks_xml.encode("utf-8") + raw[insert_at:]
    updated = sob.Objects(sob_path, updated_raw)
    require(updated.serialize() == updated_raw, "sob round-trip mismatch")
    require(updated.doc["bounds"] == original.doc["bounds"], "sob bounds changed")
    require(updated.doc["regions"] == original.doc["regions"], "sob regions changed")
    require(np.array_equal(updated.cells, original.cells), "sob region grid changed")
    require(len(updated.doc["objects"]) == len(original.doc["objects"]) + len(props), "sob object count mismatch")
    return updated_raw


def render_natural_png(
    terrain: ted.Terrain,
    mov: np.ndarray,
    road_net: _RoadNetwork,
    placed: list[PlacedProp],
    meta: tuple[dict[str, Any], str, dict[str, Any], Path],
) -> Path:
    """Write a natural-colour top-down aerial picture with no technical labels."""
    layout, tier, cfg, out_png = meta
    rcfg = cfg["render"]
    scale = int(rcfg["scale"])
    cell_size = float(cfg["cell_size_u"])
    h, w = terrain.shape
    z = terrain.heights[ted.BASE].astype(float) * ted.STEP

    gy, gx = np.gradient(z, cell_size)
    shade = np.clip(0.84 + 0.34 * (-gx * 0.7 + gy * 0.7) / (np.hypot(gx, gy) + 0.25), 0.50, 1.12)
    tint = np.array(rcfg["ground_tint"][tier], dtype=float)
    ted_rgb = terrain.bgra[..., :3][:, :, ::-1].astype(float) / float(RGB_MAX)
    base = tint[None, None, :] * (0.45 + 0.55 * ted_rgb)
    img_arr = np.clip(base * shade[:, :, None], 0, RGB_MAX)

    play = (mov & cpd.OUTSIDE) == 0
    woods = ((mov & (cpd.MOVEMENT | cpd.BRUSH)) != 0) & play
    water = ((mov & cpd.PIT) != 0) & play
    img_arr[woods] = img_arr[woods] * 0.42 + np.array(rcfg["woods_rgb"], dtype=float) * 0.58
    img_arr[water] = img_arr[water] * 0.25 + np.array(rcfg["water_rgb"], dtype=float) * 0.75

    (pw, plo), (pe, phi) = layout["grid"]["playable_bounds_xy"]
    r0, c0 = _world_to_rc((h, w), pw, plo, cell_size)
    r1, c1 = _world_to_rc((h, w), pe, phi, cell_size)
    crop = img_arr[r0 : r1 + 1, c0 : c1 + 1][::-1].astype(np.uint8)
    image = Image.fromarray(crop, mode="RGB").resize(
        (crop.shape[1] * scale, crop.shape[0] * scale), Image.Resampling.BILINEAR
    )
    draw = ImageDraw.Draw(image)
    out_w, out_h = image.size

    def to_px(x: float, y: float) -> tuple[float, float]:
        u = (x - pw) / max(1.0, pe - pw) * (out_w - 1)
        v = (phi - y) / max(1.0, phi - plo) * (out_h - 1)
        return u, v

    u_per_px = (pe - pw) / max(1.0, out_w - 1)
    _draw_natural_roads(draw, road_net, to_px, u_per_px, rcfg)
    _draw_natural_existing_trees(draw, terrain, to_px, u_per_px, rcfg)
    _draw_natural_props(draw, placed, to_px, u_per_px, rcfg)
    image.save(out_png)
    return out_png


def _draw_natural_roads(
    draw: ImageDraw.ImageDraw, road_net: _RoadNetwork, to_px: Any, u_per_px: float, rcfg: dict[str, Any]
) -> None:
    for road in road_net.roads:
        col = tuple(rcfg["road_gravel_rgb"] if road["kind"] == "gravel" else rcfg["road_track_rgb"])
        width_px = max(2, round(float(np.median(road["widths"])) / u_per_px))
        pts = [to_px(float(x), float(y)) for x, y in road["pts"]]
        if len(pts) >= COORD_AXES:
            draw.line(pts, fill=col, width=width_px, joint="curve")


def _draw_natural_existing_trees(
    draw: ImageDraw.ImageDraw, terrain: ted.Terrain, to_px: Any, u_per_px: float, rcfg: dict[str, Any]
) -> None:
    live_col = tuple(rcfg["tree_live_rgb"])
    dead_col = tuple(rcfg["tree_dead_rgb"])
    rad = max(2.0, 55.0 / u_per_px)
    for _, (tx, ty, _), item, _ in scene._props(terrain):
        kind = _name(fields(scene._child(item, scenery.HEADER))[3]).upper()
        if not kind.startswith("P_TREE_"):
            continue
        u, v = to_px(tx, ty)
        col = dead_col if "DEAD" in kind else live_col
        draw.ellipse((u - rad, v - rad, u + rad, v + rad), fill=col)


def _rot_rect_poly(cx: float, cy: float, half_w: float, half_h: float, yaw_deg: float) -> list[tuple[float, float]]:
    th = math.radians(-yaw_deg)
    ct, st = math.cos(th), math.sin(th)
    corners = [(-half_w, -half_h), (half_w, -half_h), (half_w, half_h), (-half_w, half_h)]
    return [(cx + dx * ct - dy * st, cy + dx * st + dy * ct) for dx, dy in corners]


def _draw_natural_props(
    draw: ImageDraw.ImageDraw, placed: list[PlacedProp], to_px: Any, u_per_px: float, rcfg: dict[str, Any]
) -> None:
    order = (
        "garden",
        "tree_live",
        "tree_dead",
        "pole",
        "wall",
        "ruin_frag",
        "farm_prop",
        "camp",
        "wreck",
        "building_ruin",
        "building_intact",
        "church_ruin",
        "church_intact",
    )
    by_cat: dict[str, list[PlacedProp]] = {}
    for prop in placed:
        by_cat.setdefault(prop.category, []).append(prop)
    shadow = tuple(rcfg["shadow_rgb"])
    for cat in order:
        for prop in by_cat.get(cat, []):
            u, v = to_px(prop.x, prop.y)
            hw = max(1.5, prop.extent_xy[0] * HALF / u_per_px)
            hh = max(1.5, prop.extent_xy[1] * HALF / u_per_px)
            if cat in BUILDING_CATEGORIES:
                fill = tuple(rcfg[f"{cat}_rgb"])
                outline = tuple(rcfg["building_intact_outline_rgb" if "intact" in cat else "building_ruin_outline_rgb"])
                draw.polygon(_rot_rect_poly(u + 1.5, v + 1.5, hw, hh, prop.yaw_deg), fill=shadow)
                draw.polygon(_rot_rect_poly(u, v, hw, hh, prop.yaw_deg), fill=fill, outline=outline)
            elif cat in ("tree_live", "tree_dead", "garden"):
                rad = max(2.0, hw * 1.15)
                draw.ellipse((u - rad, v - rad, u + rad, v + rad), fill=tuple(rcfg[f"{cat}_rgb"]))
            else:
                draw.polygon(
                    _rot_rect_poly(u, v, max(1.2, hw), max(1.2, hh), prop.yaw_deg), fill=tuple(rcfg[f"{cat}_rgb"])
                )


def _build_context(
    inputs: DetailInputs, cfg: dict[str, Any]
) -> tuple[_FieldContext, dict[str, Any], bytes, bytes, bytes, str]:
    require(inputs.tier in cfg["tiers"], f"unknown scenery tier: {inputs.tier}")
    layout = json.loads(inputs.layout_path.read_text(encoding="utf-8"))
    leaf = str(layout["leaf"])
    ted_bytes = (inputs.source_dir / f"{leaf}.ted").read_bytes()
    cpd_bytes = (inputs.source_dir / f"{leaf}_SHARED.cpd").read_bytes()
    sob_bytes = (inputs.source_dir / f"{leaf}_SHARED.sob").read_bytes()
    terrain = ted.Terrain(ted_bytes)
    pass_obj = cpd.Passability(cpd_bytes)
    h, w = terrain.shape
    cell_size = float(cfg["cell_size_u"])
    z = terrain.heights[ted.BASE].astype(float) * ted.STEP

    mov = pass_obj.movement.T
    reserve = pass_obj.primary[:, :, cpd.RESERVE_LANE].T != 0
    outside = (mov & cpd.OUTSIDE) != 0
    play_mask = ~outside
    woods_water = ((mov & (cpd.MOVEMENT | cpd.BRUSH | cpd.PIT)) != 0) & play_mask
    play_free = (mov == 0) & play_mask
    road_net = _extract_roads(terrain, cfg)

    masks = _build_guard_masks(layout, (h, w), (outside, reserve, woods_water, road_net.surface), cfg)
    sites = _extract_sites(layout, (h, w), cell_size)
    fl = np.asarray(layout["front_lines"], dtype=float)
    depth = int(layout["depth"])
    seam_y = layout.get("shift", {}).get("captured_seam_y")
    if seam_y is None and depth > 0:
        seam_y = float(cfg["default_seam_y_u"])
    seam_val = float(seam_y) if seam_y is not None else None

    existing_nodes = [item for _, _, item, _ in scene._props(terrain)]
    existing_trees = sum(
        1
        for item in existing_nodes
        if _name(fields(scene._child(item, scenery.HEADER))[3]).upper().startswith("P_TREE_")
    )
    guards = cfg["guards"]
    seed = (
        int(guards["seed_region_mul"]) * int(layout["region"]["region_id"])
        + int(guards["seed_depth_mul"]) * depth
        + int(guards["seed_offset"])
    )

    ctx = _FieldContext(
        cfg=cfg,
        recipe=cfg["tiers"][inputs.tier],
        layout=layout,
        terrain=terrain,
        z=z,
        mov=mov,
        play_free=play_free,
        reserve=reserve,
        road_net=road_net,
        bldg_blocked=masks["bldg_blocked"],
        dress_blocked=masks["dress_blocked"],
        front_setback=masks["front_setback"],
        hqs=sites["hqs"],
        flags=sites["flags"],
        entrances=sites["entrances"],
        hqs_rc=sites["hqs_rc"],
        flags_rc=sites["flags_rc"],
        gates_rc=sites["gates_rc"],
        fl_xs=fl[:, 0],
        fl_mid=HALF * (fl[:, 1] + fl[:, 2]),
        seam_y=seam_val,
        inherited_strip_locked=inputs.prior_dir is not None and seam_val is not None,
        existing_trees=existing_trees,
        sob_occ=np.zeros((h, w), dtype=bool),
        rng=np.random.default_rng(seed),
        placed=[],
        placed_bldgs_xy=[],
        flag_ring_counts=Counter(),
        sob_count=0,
        ted_count=existing_trees,
    )
    return ctx, layout, cpd_bytes, sob_bytes, ted_bytes, leaf


def _build_guard_masks(
    layout: dict[str, Any],
    shape: tuple[int, int],
    layers: tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray],
    cfg: dict[str, Any],
) -> dict[str, np.ndarray]:
    h, w = shape
    outside, reserve, woods_water, road_surface = layers
    cell_size = float(cfg["cell_size_u"])
    guards = cfg["guards"]
    xs_grid = (np.arange(w)[None, :] - (w - 1) * HALF) * cell_size
    ys_grid = (np.arange(h)[:, None] - (h - 1) * HALF) * cell_size

    bldg_blocked = outside | reserve | road_surface | _dilate_box(woods_water, int(guards["woods_buffer_cells"]))
    fl = np.asarray(layout["front_lines"], dtype=float)
    south_row = np.interp(xs_grid[0], fl[:, 0], fl[:, 1])[None, :]
    north_row = np.interp(xs_grid[0], fl[:, 0], fl[:, 2])[None, :]
    setback = float(guards["front_trench_setback_u"])
    front_setback = (np.abs(ys_grid - south_row) <= setback) | (np.abs(ys_grid - north_row) <= setback)
    bldg_blocked |= front_setback

    fb_hx, fb_hy = float(guards["firing_bank_half_x_u"]), float(guards["firing_bank_half_y_u"])
    for fb_xy in layout.get("firing_banks", {}).values():
        bldg_blocked |= (np.abs(xs_grid - float(fb_xy[0])) <= fb_hx) & (np.abs(ys_grid - float(fb_xy[1])) <= fb_hy)

    hq_pad2 = float(guards["hq_building_pad_u"]) ** 2
    flag_pad2 = float(guards["flag_inner_pad_u"]) ** 2
    ent_pad2 = float(guards["entrance_pad_u"]) ** 2
    dress_flag2 = float(guards["flag_dress_pad_u"]) ** 2
    dress_blocked = outside | reserve | road_surface | woods_water

    for hq in layout["hqs"].values():
        bldg_blocked |= (xs_grid - float(hq["xy"][0])) ** 2 + (ys_grid - float(hq["xy"][1])) ** 2 <= hq_pad2
    for side in ("attacker", "defender"):
        for flag in layout["flags"][side].values():
            d2 = (xs_grid - float(flag["xy"][0])) ** 2 + (ys_grid - float(flag["xy"][1])) ** 2
            bldg_blocked |= d2 <= flag_pad2
            dress_blocked |= d2 <= dress_flag2
        for ent in layout["entrances"][side]:
            d2 = (xs_grid - float(ent["xy"][0])) ** 2 + (ys_grid - float(ent["xy"][1])) ** 2
            bldg_blocked |= d2 <= ent_pad2
            dress_blocked |= d2 <= ent_pad2
    return {"bldg_blocked": bldg_blocked, "dress_blocked": dress_blocked, "front_setback": front_setback}


def _extract_sites(layout: dict[str, Any], shape: tuple[int, int], cell_size: float) -> dict[str, Any]:
    hqs = [(float(v["xy"][0]), float(v["xy"][1]), k) for k, v in layout["hqs"].items()]
    flags = [
        (float(v["xy"][0]), float(v["xy"][1]), k, side)
        for side in ("attacker", "defender")
        for k, v in layout["flags"][side].items()
    ]
    entrances = [
        (float(e["xy"][0]), float(e["xy"][1]), str(e["edge"]))
        for side in ("attacker", "defender")
        for e in layout["entrances"][side]
    ]
    return {
        "hqs": hqs,
        "flags": flags,
        "entrances": entrances,
        "hqs_rc": [_world_to_rc(shape, hx, hy, cell_size) for hx, hy, _ in hqs],
        "flags_rc": [_world_to_rc(shape, fx, fy, cell_size) for fx, fy, _, _ in flags],
        "gates_rc": [_world_to_rc(shape, ex, ey, cell_size) for ex, ey, _ in entrances],
    }


def _evaluate_checks(
    ctx: _FieldContext, baseline_routes: dict[str, Any], cpd_unchanged: bool
) -> tuple[dict[str, Any], dict[str, Any]]:
    cell_size = float(ctx.cfg["cell_size_u"])
    guards = ctx.cfg["guards"]
    final_sob_occ = np.zeros(ctx.z.shape, dtype=bool)
    for p in ctx.placed:
        if p.layer == "SOB":
            _stamp_box(final_sob_occ, (p.x, p.y), p.extent_xy, 0.0, cell_size)
    final_routes = _verify_routes(ctx, final_sob_occ)

    bldgs = [p for p in ctx.placed if p.category in BUILDING_CATEGORIES]
    dig_props = [p for p in ctx.placed if p.category in DIG_GUARD_CATEGORIES and not p.inherited]
    tol = float(guards["pad_tolerance_u"])
    min_flag_d = min((min(math.hypot(p.x - fx, p.y - fy) for fx, fy, _, _ in ctx.flags) for p in bldgs), default=None)
    min_hq_d = min((min(math.hypot(p.x - hx, p.y - hy) for hx, hy, _ in ctx.hqs) for p in bldgs), default=None)
    min_ent_d = min(
        (min(math.hypot(p.x - ex, p.y - ey) for ex, ey, _ in ctx.entrances) for p in ctx.placed if not p.inherited),
        default=None,
    )
    max_dev = max(
        (_foundation_dev(ctx.z, (p.x, p.y, p.yaw_deg), p.extent_xy, cell_size) for p in bldgs if not p.inherited),
        default=0.0,
    )
    road_scale = float(guards["road_overlap_scale"])
    road_hits = sum(
        1
        for p in ctx.placed
        if not p.inherited
        and _box_hits(
            ctx.road_net.surface, (p.x, p.y), (p.extent_xy[0] * road_scale, p.extent_xy[1] * road_scale), 0.0, cell_size
        )
    )
    dig_ok = _check_digging(ctx, dig_props, cpd_unchanged)
    layer_counts = Counter(p.layer for p in ctx.placed)
    total_ted = ctx.existing_trees + layer_counts["TED"]
    total_sob = layer_counts["SOB"]
    checks = {
        "baseline_routes_pass": baseline_routes["all_pass"],
        "final_routes_pass": final_routes["all_pass"],
        "foot_5cell_connected": final_routes["foot_5cell_connected"],
        "tank_11cell_connected": final_routes["tank_11cell_connected"],
        "paired_approaches_ok": final_routes["paired_approaches_ok"],
        "zero_road_overlaps": road_hits == 0,
        "flag_inner_pad_ok": min_flag_d is None or min_flag_d >= float(guards["flag_inner_pad_u"]) - tol,
        "hq_pad_ok": min_hq_d is None or min_hq_d >= float(guards["hq_building_pad_u"]) - tol,
        "entrances_clear_ok": min_ent_d is None or min_ent_d >= float(guards["entrance_pad_u"]) - tol,
        "foundation_slope_ok": max_dev <= float(guards["max_foundation_dev_u"]) + float(guards["church_slope_bonus_u"]),
        "ted_under_cap": total_ted <= int(ctx.recipe["max_ted_props"]),
        "sob_under_cap": total_sob <= int(ctx.recipe["max_sob_props"]),
        **dig_ok,
    }
    checks["all_passed"] = all(checks.values())
    metrics = {
        "total_ted": total_ted,
        "total_sob": total_sob,
        "bldgs_in_flag_1000u_ring": sum(
            1
            for p in bldgs
            if min(math.hypot(p.x - fx, p.y - fy) for fx, fy, _, _ in ctx.flags) <= float(guards["flag_capture_ring_u"])
        ),
        "min_building_to_flag_u": round(min_flag_d, 1) if min_flag_d is not None else None,
        "min_building_to_hq_u": round(min_hq_d, 1) if min_hq_d is not None else None,
        "max_foundation_dev_u": round(max_dev, 2),
        "road_overlaps": road_hits,
    }
    return checks, metrics


def _check_digging(ctx: _FieldContext, dig_props: list[PlacedProp], cpd_unchanged: bool) -> dict[str, bool]:
    cell_size = float(ctx.cfg["cell_size_u"])
    guards = ctx.cfg["guards"]
    fb_hx, fb_hy = float(guards["firing_bank_half_x_u"]), float(guards["firing_bank_half_y_u"])
    front_ok = all(not _box_hits(ctx.front_setback, (p.x, p.y), p.extent_xy, 0.0, cell_size) for p in dig_props)
    banks_ok = True
    for fb_xy in ctx.layout.get("firing_banks", {}).values():
        fx, fy = float(fb_xy[0]), float(fb_xy[1])
        if any(abs(p.x - fx) <= fb_hx and abs(p.y - fy) <= fb_hy for p in dig_props):
            banks_ok = False
    sock_hw = float(guards["hq_socket_half_width_u"])
    camp_max = float(guards["hq_camp_max_radius_u"])
    hq_socket_ok = all(
        abs(p.y - hy) >= sock_hw or math.hypot(p.x - hx, p.y - hy) > camp_max
        for p in ctx.placed
        if p.layer == "SOB" and p.category == "camp" and not p.inherited
        for hx, hy, _ in ctx.hqs
    )
    known_dest = set(ctx.cfg["destructible_extents"])
    dest_ok = all(p.prop_type in known_dest for p in ctx.placed if p.layer == "SOB")
    return {
        "front_trench_setback_ok": front_ok,
        "firing_banks_clear_ok": banks_ok,
        "hq_socket_axis_clear_ok": hq_socket_ok,
        "cpd_untouched_ok": cpd_unchanged,
        "destructible_types_ok": dest_ok,
    }


def _copy_untouched_files(source_dir: Path, out_dir: Path, leaf: str) -> dict[str, str]:
    digests: dict[str, str] = {}
    for suffix in ("_SHARED.cpd", "_CTRL.sob", ".tga"):
        src = source_dir / f"{leaf}{suffix}"
        if src.is_file():
            data = src.read_bytes()
            dst = out_dir / src.name
            dst.write_bytes(data)
            digests[src.name] = sha256(data).hexdigest()
    return digests


def _write_editor_checklist(out_dir: Path, leaf: str, tier: str, sob_added: int, cfg: dict[str, Any]) -> list[str]:
    steps = [line.replace("<leaf>", leaf) for line in cfg["editor_todo"]]
    md = [
        f"# Editor Run Checklist — {leaf} ({tier})",
        "",
        f"New destructible SOB objects awaiting navigation rebake: **{sob_added}**.",
        "",
        *[f"{i}. {step}" for i, step in enumerate(steps, 1)],
        "",
    ]
    (out_dir / f"{leaf}_editor_todo.md").write_text("\n".join(md), encoding="utf-8")
    return steps


def detail_map(inputs: DetailInputs, out_dir: Path) -> dict[str, Any]:
    """Detail one finished map read-only and write a verified copy to out_dir."""
    t0 = time.perf_counter()
    src_resolved = inputs.source_dir.resolve()
    out_resolved = out_dir.resolve()
    require(
        out_resolved != src_resolved and src_resolved not in out_resolved.parents,
        "out_dir must be separate from source_dir",
    )

    cfg = load_config(inputs.config_path)
    ctx, layout, cpd_bytes, sob_bytes, ted_bytes, leaf = _build_context(inputs, cfg)
    baseline_routes = _verify_routes(ctx, ctx.sob_occ)

    inherit_stats = (
        _inherit_prior_strip(ctx, inputs.prior_dir)
        if inputs.prior_dir is not None
        else {"inherited_sob": 0, "inherited_ted": 0}
    )
    survey = json.loads(inputs.survey_path.read_text(encoding="utf-8")) if inputs.survey_path is not None else None
    osm_bldgs, osm_churches, osm_stats = _extract_osm_features(inputs.osm_path, layout, survey, cfg)
    osm_bldgs, sheet_stats = _filter_by_period_sheet(osm_bldgs, inputs.period_sheet, layout, cfg)

    _place_churches(ctx, osm_churches)
    _place_buildings(ctx, osm_bldgs)
    _place_building_dressing(ctx)
    _place_roadside_poles_and_trees(ctx)
    _place_wrecks_and_camps(ctx)

    out_dir.mkdir(parents=True, exist_ok=True)
    untouched_digests = _copy_untouched_files(inputs.source_dir, out_dir, leaf)
    new_ted_props = [p for p in ctx.placed if p.layer == "TED"]
    new_sob_props = [p for p in ctx.placed if p.layer == "SOB"]
    ted_out = _write_ted_with_props(ctx.terrain, new_ted_props, cfg)
    sob_out = _append_sob_props(inputs.source_dir / f"{leaf}_SHARED.sob", sob_bytes, new_sob_props, cfg)

    (out_dir / f"{leaf}.ted").write_bytes(ted_out)
    (out_dir / f"{leaf}_SHARED.sob").write_bytes(sob_out)
    cpd_unchanged = (out_dir / f"{leaf}_SHARED.cpd").read_bytes() == cpd_bytes
    require(
        editor.parse_sob(out_dir / f"{leaf}_SHARED.sob", sob_out)[1]["sha256"] == sha256(sob_out).hexdigest(),
        "sob parse verify",
    )

    png_path = render_natural_png(
        ctx.terrain, ctx.mov, ctx.road_net, ctx.placed, (layout, inputs.tier, cfg, out_dir / f"{leaf}_natural.png")
    )
    editor_steps = _write_editor_checklist(out_dir, leaf, inputs.tier, len(new_sob_props), cfg)
    checks, metrics = _evaluate_checks(ctx, baseline_routes, cpd_unchanged)
    elapsed_s = round(time.perf_counter() - t0, 3)

    report = {
        "leaf": leaf,
        "map_id": layout["map_id"],
        "region": layout["region"]["name"],
        "depth": int(layout["depth"]),
        "tier": inputs.tier,
        "seam_y": ctx.seam_y,
        "inherited_from_prior": ctx.inherited_strip_locked,
        "inheritance_counts": inherit_stats,
        "filtering_counts": {**osm_stats, **sheet_stats},
        "existing_baked_trees": ctx.existing_trees,
        "added_ted_props": len(new_ted_props),
        "total_ted_props": metrics["total_ted"],
        "added_sob_props": len(new_sob_props),
        "total_sob_props": metrics["total_sob"],
        "caps": {"max_ted": int(ctx.recipe["max_ted_props"]), "max_sob": int(ctx.recipe["max_sob_props"])},
        "counts_by_category": dict(Counter(p.category for p in ctx.placed)),
        "buildings_in_flag_1000u_ring": metrics["bldgs_in_flag_1000u_ring"],
        "min_building_to_flag_u": metrics["min_building_to_flag_u"],
        "min_building_to_hq_u": metrics["min_building_to_hq_u"],
        "max_foundation_dev_u": metrics["max_foundation_dev_u"],
        "road_overlaps": metrics["road_overlaps"],
        "checks": checks,
        "timing_seconds": elapsed_s,
        "natural_picture": png_path.name,
        "editor_todo": editor_steps,
        "source_sha256": {
            f"{leaf}.ted": sha256(ted_bytes).hexdigest(),
            f"{leaf}_SHARED.sob": sha256(sob_bytes).hexdigest(),
            f"{leaf}_SHARED.cpd": sha256(cpd_bytes).hexdigest(),
        },
        "output_sha256": {
            f"{leaf}.ted": sha256(ted_out).hexdigest(),
            f"{leaf}_SHARED.sob": sha256(sob_out).hexdigest(),
            **untouched_digests,
        },
        "props": [asdict(p) for p in ctx.placed],
    }
    (out_dir / f"{leaf}_detail_report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    return report


def main(argv: list[str] | None = None) -> int:
    """CLI entry point for offline battlefield detailing."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-dir", type=Path, required=True)
    parser.add_argument("--layout", type=Path, required=True)
    parser.add_argument("--osm", type=Path, required=True)
    parser.add_argument("--tier", choices=("intact", "damaged", "front"), required=True)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--survey", type=Path, default=None)
    parser.add_argument("--prior-dir", type=Path, default=None)
    parser.add_argument("--period-sheet", type=Path, default=None)
    parser.add_argument("--period-bbox", type=float, nargs=4, default=None)
    parser.add_argument("--period-kind", default="etatmajor")
    args = parser.parse_args(argv)

    sheet = (
        load_period_sheet(args.period_sheet, tuple(args.period_bbox), args.period_kind)
        if args.period_sheet and args.period_bbox
        else None
    )
    report = detail_map(
        DetailInputs(
            source_dir=args.source_dir,
            layout_path=args.layout,
            osm_path=args.osm,
            tier=args.tier,
            survey_path=args.survey,
            period_sheet=sheet,
            prior_dir=args.prior_dir,
        ),
        args.out_dir,
    )
    print(
        json.dumps(
            {
                "leaf": report["leaf"],
                "tier": report["tier"],
                "total_ted_props": report["total_ted_props"],
                "total_sob_props": report["total_sob_props"],
                "all_passed": report["checks"]["all_passed"],
                "timing_seconds": report["timing_seconds"],
            }
        )
    )
    return 0 if report["checks"]["all_passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
