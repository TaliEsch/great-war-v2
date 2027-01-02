"""Offline battlefield scenery detailing for finished maps.

Reads a finished map read-only and writes a detailed copy into a separate
output directory, adding destructible SOB structures, passive TED decorations,
a natural-colour top-down picture, and an editor rebake checklist.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import time
from collections import Counter
from dataclasses import asdict, dataclass
from hashlib import sha256
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw

from tools.twwf.validation import require, unique

from . import cpd, defence, hamlet, scene, scenery, sob, street, ted, zones
from .ted_content import _name, fields

DEFAULT_CONFIG = Path(__file__).with_suffix(".json")
DEFAULT_PINS_ROOT = Path(__file__).resolve().parents[3] / "maps"
SOURCE_PIN_SUFFIXES = (".ted", "_SHARED.sob", "_SHARED.cpd")
SHA256_HEX_LEN = 64
HEX_CHARS = frozenset("0123456789abcdef")
HALF = 0.5
TWO_PI = 2.0 * math.pi
FULL_CIRCLE_DEG = 360.0
HALF_CIRCLE_DEG = 180.0
QUARTER_CIRCLE_DEG = 90.0
MIN_POLY_NODES = 3
COORD_AXES = 2
BUILDING_CATEGORIES = frozenset({"building_intact", "building_ruin", "church_intact", "church_ruin"})
CHURCH_CATEGORIES = frozenset({"church_intact", "church_ruin"})
DIG_GUARD_CATEGORIES = BUILDING_CATEGORIES | frozenset({"wall"})
WALL_CLEAR_CATEGORIES = BUILDING_CATEGORIES | frozenset({"wall", "ruin_frag"})
OUTLYING_FARM = "Outlying Farm"
INHERITED_LABEL = "Inherited"
WGS84_A = 6378137.0
WGS84_INV_F = 298.257222101
L93_PHI0_DEG = 46.5
L93_PHI1_DEG = 44.0
L93_PHI2_DEG = 49.0
L93_LAM0_DEG = 3.0
L93_X0 = 700000.0
L93_Y0 = 6600000.0
MIN_AXIS_LEN = 1.0
RGB_MAX = 255
DIR_MODE = 0o700
FILE_MODE = 0o600


def load_config(path: Path | None = None) -> dict[str, Any]:
    """Load fixed detailing parameters and tier recipes from the data file."""
    target = DEFAULT_CONFIG if path is None else Path(path)
    data = json.loads(target.read_text(encoding="utf-8"))
    require(isinstance(data, dict) and "tiers" in data and "guards" in data, "invalid detail config")
    return data


def _load_unique_json_object(path: Path) -> dict[str, Any]:
    data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)
    require(isinstance(data, dict), f"expected JSON object in {path}")
    return data


def _is_sha256_hex(value: Any) -> bool:
    return isinstance(value, str) and len(value) == SHA256_HEX_LEN and set(value) <= HEX_CHARS


def _extract_pin_triple(pin_path: Path) -> tuple[str, dict[str, str]]:
    data = _load_unique_json_object(pin_path)
    ted_keys = [key for key in data if key.lower().endswith(".ted")]
    require(len(ted_keys) == 1, f"expected one .ted pin in {pin_path}, got {len(ted_keys)}")
    leaf = ted_keys[0][:-4]
    triple: dict[str, str] = {}
    for suffix in SOURCE_PIN_SUFFIXES:
        fname = f"{leaf}{suffix}"
        require(fname in data, f"missing signed pin {fname} in {pin_path}")
        digest = data[fname]
        require(_is_sha256_hex(digest), f"invalid sha256 pin for {fname} in {pin_path}")
        triple[fname] = str(digest)
    return leaf, triple


def load_signed_source_pins(pins_root: Path | None = None) -> dict[str, tuple[Path, dict[str, str]]]:
    """Load signed TED, _SHARED.sob and _SHARED.cpd SHA-256 triples from maps/*/{revised,land}.json."""
    root = DEFAULT_PINS_ROOT if pins_root is None else Path(pins_root)
    require(root.is_dir(), f"missing signed pins directory: {root}")
    by_leaf: dict[str, tuple[Path, dict[str, str]]] = {}
    for entry in sorted(root.iterdir()):
        if not entry.is_dir():
            continue
        revised = entry / "revised.json"
        land = entry / "land.json"
        pin_path = revised if revised.is_file() else (land if land.is_file() else None)
        if pin_path is None:
            continue
        leaf, triple = _extract_pin_triple(pin_path)
        key = leaf.upper()
        if key in by_leaf:
            raise ValueError(f"duplicate signed pin record for {leaf}: {by_leaf[key][0]} and {pin_path}")
        by_leaf[key] = (pin_path, triple)
    require(bool(by_leaf), f"no signed pin records found under {root}")
    return by_leaf


def verify_source_hashes(
    leaf: str, actual: dict[str, str], pins_root: Path | None = None, *, label: str = "source"
) -> tuple[Path, dict[str, str]]:
    """Verify TED, _SHARED.sob and _SHARED.cpd SHA-256 digests against signed master pins."""
    pin_index = load_signed_source_pins(pins_root)
    key = leaf.upper()
    require(key in pin_index, f"missing signed pin record for {label} leaf {leaf}")
    pin_path, expected = pin_index[key]
    for suffix in SOURCE_PIN_SUFFIXES:
        fname = f"{leaf}{suffix}"
        require(fname in expected, f"missing expected pin {fname} in {pin_path}")
        require(fname in actual, f"missing {label} digest for {fname}")
        require(
            actual[fname] == expected[fname],
            f"stale {label} {fname}: actual {actual[fname]} != signed {expected[fname]} ({pin_path})",
        )
    return pin_path, expected


def _relative_pin_path(pin_path: Path, pins_root: Path) -> str:
    root = pins_root.resolve()
    resolved = pin_path.resolve()
    if root.parent in resolved.parents:
        return resolved.relative_to(root.parent).as_posix()
    return str(pin_path)


def _verify_ancestor_chain(chain: Any, pins_root: Path, seen: set[str] | None = None) -> dict[str, Any]:
    require(isinstance(chain, dict), "prior detail report missing prior_source_pins for inherited strip")
    anc_leaf = str(chain.get("leaf", ""))
    require(bool(anc_leaf), "ancestor prior_source_pins missing leaf")
    visited = set() if seen is None else set(seen)
    anc_key = anc_leaf.upper()
    require(anc_key not in visited, f"cyclic prior_source_pins chain at {anc_leaf}")
    visited.add(anc_key)
    anc_expected = chain.get("expected_source_sha256")
    require(isinstance(anc_expected, dict), f"ancestor prior_source_pins missing expected_source_sha256 for {anc_leaf}")
    anc_pin_path, verified_expected = verify_source_hashes(anc_leaf, anc_expected, pins_root, label="ancestor source")
    nested = chain.get("prior_source_pins")
    verified_nested = _verify_ancestor_chain(nested, pins_root, visited) if nested is not None else None
    return {
        "leaf": anc_leaf,
        "source_pins_path": _relative_pin_path(anc_pin_path, pins_root),
        "expected_source_sha256": verified_expected,
        "prior_source_pins": verified_nested,
    }


def _verify_prior_dir_pins(prior_dir: Path, pins_root: Path, previous_map: str | None = None) -> dict[str, Any]:
    reports = sorted(prior_dir.glob("*_detail_report.json"))
    require(len(reports) == 1, f"expected one prior detail report in {prior_dir}, got {len(reports)}")
    require(len(sorted(prior_dir.glob("*.ted"))) == 1, f"expected one prior .ted in {prior_dir}")
    require(len(sorted(prior_dir.glob("*_SHARED.sob"))) == 1, f"expected one prior _SHARED.sob in {prior_dir}")
    rep = _load_unique_json_object(reports[0])
    prior_leaf = str(rep.get("leaf", ""))
    require(bool(prior_leaf), f"prior detail report missing leaf: {reports[0]}")
    if previous_map and not previous_map.startswith("FAR_"):
        prior_map_id = rep.get("map_id")
        require(
            previous_map in {prior_map_id, prior_leaf},
            f"prior_dir map mismatch: expected {previous_map}, got map_id={prior_map_id!r} leaf={prior_leaf!r}",
        )
    prior_src = rep.get("source_sha256")
    require(isinstance(prior_src, dict), f"prior detail report missing source_sha256: {reports[0]}")
    pin_path, expected = verify_source_hashes(prior_leaf, prior_src, pins_root, label="prior source")
    ancestor_pins = (
        _verify_ancestor_chain(rep.get("prior_source_pins"), pins_root, {prior_leaf.upper()})
        if rep.get("inherited_from_prior")
        else None
    )
    prior_out = rep.get("output_sha256")
    require(isinstance(prior_out, dict), f"prior detail report missing output_sha256: {reports[0]}")
    for suffix in (".ted", "_SHARED.sob"):
        fname = f"{prior_leaf}{suffix}"
        fpath = prior_dir / fname
        require(fpath.is_file(), f"missing prior output file: {fpath}")
        require(fname in prior_out, f"prior detail report missing output_sha256 for {fname}")
        disk_sha = sha256(fpath.read_bytes()).hexdigest()
        require(
            disk_sha == prior_out[fname],
            f"prior output mismatch for {fname}: disk {disk_sha} != report {prior_out[fname]}",
        )
    return {
        "leaf": prior_leaf,
        "source_pins_path": _relative_pin_path(pin_path, pins_root),
        "expected_source_sha256": expected,
        "prior_source_pins": ancestor_pins,
    }


def wgs84_to_lambert93(lon_deg: np.ndarray, lat_deg: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Project WGS84 longitude/latitude arrays into EPSG:2154 (Lambert-93) metres."""
    flat = 1.0 / WGS84_INV_F
    ecc = math.sqrt(2.0 * flat - flat * flat)

    def iso_scalar(phi: float) -> float:
        es = ecc * math.sin(phi)
        return math.log(math.tan(math.pi / 4.0 + phi * HALF) * ((1.0 - es) / (1.0 + es)) ** (ecc * HALF))

    def m_scalar(phi: float) -> float:
        s = math.sin(phi)
        return math.cos(phi) / math.sqrt(1.0 - ecc * ecc * s * s)

    phi0, phi1, phi2 = map(math.radians, (L93_PHI0_DEG, L93_PHI1_DEG, L93_PHI2_DEG))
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
            max(0, row - rad_y) : min(height, row + rad_y + 1),
            max(0, col - rad_x) : min(width, col + rad_x + 1),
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
    places_path: Path | None = None
    period_sheet: PeriodSheet | None = None
    prior_dir: Path | None = None
    config_path: Path | None = None
    copy_untouched: bool = True
    pins_root: Path = DEFAULT_PINS_ROOT


@dataclass
class _FieldContext:
    """Mutable working state while detailing one map."""

    cfg: dict[str, Any]
    recipe: dict[str, Any]
    layout: dict[str, Any]
    terrain: ted.Terrain
    pass_obj: cpd.Passability
    z: np.ndarray
    mov: np.ndarray
    play_free: np.ndarray
    reserve: np.ndarray
    roads: list[dict[str, Any]]
    roadside: street.Roadside | None
    road_segs: dict[str, np.ndarray]
    gravel_segs: dict[str, np.ndarray]
    track_segs: dict[str, np.ndarray]
    road_stations: list[np.ndarray]
    road_sample_offsets: list[int]
    bldg_blocked: np.ndarray
    dress_blocked: np.ndarray
    front_setback: np.ndarray
    dead_tree_allowed: np.ndarray
    wall_bush_blocked: np.ndarray
    hqs: list[tuple[float, float, str]]
    flags: list[tuple[float, float, str, str]]
    entrances: list[tuple[float, float, str]]
    hqs_rc: list[tuple[int, int]]
    flags_rc: list[tuple[int, int]]
    gates_rc: list[tuple[int, int]]
    fl_xs: np.ndarray
    fl_south: np.ndarray
    fl_north: np.ndarray
    fl_mid: np.ndarray
    seam_y: float | None
    south_advance: bool
    inherited_strip_locked: bool
    existing_ted_props: int
    existing_trees: int
    existing_sob_props: int
    existing_wire: list[tuple[float, float, float, tuple[float, float]]]
    existing_sob_occ: np.ndarray
    source_pins_path: str
    expected_source_sha256: dict[str, str]
    baseline_river: dict[str, Any]
    baseline_foot_pairs: frozenset[tuple[int, int]]
    baseline_tank_pairs: frozenset[tuple[int, int]]
    baseline_paired_failures: frozenset[int]
    sob_occ: np.ndarray
    bldg_occ: np.ndarray
    rng: np.random.Generator
    placed: list[PlacedProp]
    placed_bldgs: list[tuple[float, float, float]]
    flag_ring_counts: Counter[str]
    sob_count: int = 0
    ted_count: int = 0


def _is_tree_prop(kind: str) -> bool:
    upper = kind.upper()
    return upper.startswith("P_TREE_") and "BUSH" not in upper


def _clamped_rc(shape: tuple[int, int], x: float, y: float) -> tuple[int, int]:
    h, w = shape
    half_x = (w * HALF - 1e-4) * cpd.CELL_SIZE
    half_y = (h * HALF - 1e-4) * cpd.CELL_SIZE
    cx = max(-half_x, min(half_x, float(x)))
    cy = max(-half_y, min(half_y, float(y)))
    col, row = zones.cell((w, h), (cx, cy))
    return row, col


def _height_at(z: np.ndarray, x: float, y: float) -> float:
    h, w = z.shape
    lim_x = ((w - 1) * HALF - 1e-4) * cpd.CELL_SIZE
    lim_y = ((h - 1) * HALF - 1e-4) * cpd.CELL_SIZE
    cx = np.array([max(-lim_x, min(lim_x, float(x)))], dtype=float)
    cy = np.array([max(-lim_y, min(lim_y, float(y)))], dtype=float)
    return float(hamlet._height(z, cx, cy)[0])


def _foundation_dev(z: np.ndarray, prop_xy_yaw: tuple[float, float, float], extent_xy: tuple[float, float]) -> float:
    x, y, yaw_deg = prop_xy_yaw
    ex, ey = extent_xy
    zc = _height_at(z, x, y)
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
            max_dev = max(max_dev, abs(_height_at(z, x + dx, y + dy) - zc))
    return max_dev


def _obb_grid_patch(
    shape: tuple[int, int], pose: tuple[float, float, float], extent_xy: tuple[float, float], pad_u: float
) -> tuple[int, int, int, int, np.ndarray, bool]:
    h, w = shape
    cx, cy, yaw_deg = pose
    hx = extent_xy[0] * HALF + pad_u
    hy = extent_xy[1] * HALF + pad_u
    th = math.radians(yaw_deg)
    ct, st = math.cos(th), math.sin(th)
    ax = abs(hx * ct) + abs(hy * st) + cpd.CELL_SIZE * HALF
    ay = abs(hx * st) + abs(hy * ct) + cpd.CELL_SIZE * HALF
    c0_raw = math.floor((cx - ax) / cpd.CELL_SIZE + (w - 1) * HALF)
    c1_raw = math.ceil((cx + ax) / cpd.CELL_SIZE + (w - 1) * HALF)
    r0_raw = math.floor((cy - ay) / cpd.CELL_SIZE + (h - 1) * HALF)
    r1_raw = math.ceil((cy + ay) / cpd.CELL_SIZE + (h - 1) * HALF)
    oob = r0_raw < 0 or r1_raw >= h or c0_raw < 0 or c1_raw >= w
    r0, r1 = max(0, r0_raw), min(h - 1, r1_raw)
    c0, c1 = max(0, c0_raw), min(w - 1, c1_raw)
    if r0 > r1 or c0 > c1:
        return 0, -1, 0, -1, np.zeros((0, 0), dtype=bool), True
    xs = (np.arange(c0, c1 + 1, dtype=float)[None, :] - (w - 1) * HALF) * cpd.CELL_SIZE - cx
    ys = (np.arange(r0, r1 + 1, dtype=float)[:, None] - (h - 1) * HALF) * cpd.CELL_SIZE - cy
    u = xs * ct + ys * st
    v = -xs * st + ys * ct
    inside = (np.abs(u) <= hx + cpd.CELL_SIZE * HALF) & (np.abs(v) <= hy + cpd.CELL_SIZE * HALF)
    return r0, r1, c0, c1, inside, oob


def _stamp_obb(
    mask: np.ndarray, pose: tuple[float, float, float], extent_xy: tuple[float, float], pad_u: float
) -> None:
    r0, r1, c0, c1, inside, _ = _obb_grid_patch(mask.shape, pose, extent_xy, pad_u)
    if r0 <= r1 and c0 <= c1:
        mask[r0 : r1 + 1, c0 : c1 + 1] |= inside


def _obb_hits_mask(
    mask: np.ndarray, pose: tuple[float, float, float], extent_xy: tuple[float, float], pad_u: float = 0.0
) -> bool:
    r0, r1, c0, c1, inside, oob = _obb_grid_patch(mask.shape, pose, extent_xy, pad_u)
    if oob or r0 > r1 or c0 > c1:
        return True
    return bool(mask[r0 : r1 + 1, c0 : c1 + 1][inside].any())


def _footprint_blocked(
    ctx: _FieldContext,
    mask: np.ndarray,
    pose: tuple[float, float, float],
    extent_xy: tuple[float, float],
    road_clear_u: float | None = None,
) -> bool:
    if _obb_hits_mask(mask, pose, extent_xy, 0.0):
        return True
    clear_u = float(ctx.cfg["guards"]["road_extra_clear_u"]) if road_clear_u is None else road_clear_u
    return street.obb_hits_roads(ctx.road_segs, pose, extent_xy, clear_u)


def _nearest_road_sample(roadside: street.Roadside | None, x: float, y: float) -> tuple[float, int] | None:
    if roadside is None or len(roadside.centres) == 0:
        return None
    dx = roadside.centres[:, 0] - x
    dy = roadside.centres[:, 1] - y
    d2 = dx * dx + dy * dy
    idx = int(np.argmin(d2))
    return math.sqrt(float(d2[idx])), idx


def _road_frame(ctx: _FieldContext, x: float, y: float) -> dict[str, Any] | None:
    """Return local road distance, verge, tangent, rear normal, side, and arc-length station."""
    hit = _nearest_road_sample(ctx.roadside, x, y)
    if hit is None or ctx.roadside is None:
        return None
    dist_u, idx = hit
    road_id = int(ctx.roadside.labels[idx])
    local_i = idx - ctx.road_sample_offsets[road_id]
    road = ctx.roads[road_id]
    rx, ry = float(ctx.roadside.centres[idx, 0]), float(ctx.roadside.centres[idx, 1])
    tx, ty = float(road["tangs"][local_i, 0]), float(road["tangs"][local_i, 1])
    tn = math.hypot(tx, ty)
    if tn <= MIN_AXIS_LEN * 1e-3:
        tx, ty = 1.0, 0.0
    else:
        tx, ty = tx / tn, ty / tn
    half_w = float(road["widths"][local_i]) * HALF
    dx, dy = x - rx, y - ry
    dn = math.hypot(dx, dy)
    if dn > MIN_AXIS_LEN:
        nx, ny = dx / dn, dy / dn
    else:
        nx, ny = -ty, tx
    side = 1 if (tx * dy - ty * dx) >= 0.0 else -1
    return {
        "road_id": road_id,
        "dist": dist_u,
        "half_w": half_w,
        "verge": dist_u - half_w,
        "rx": rx,
        "ry": ry,
        "tx": tx,
        "ty": ty,
        "nx": nx,
        "ny": ny,
        "side": side,
        "station": float(ctx.road_stations[road_id][local_i]),
        "street_yaw": math.degrees(math.atan2(ty, tx)) % HALF_CIRCLE_DEG,
    }


def _angle_diff_180(a_deg: float, b_deg: float) -> float:
    diff = abs((a_deg - b_deg + QUARTER_CIRCLE_DEG) % HALF_CIRCLE_DEG - QUARTER_CIRCLE_DEG)
    return min(diff, HALF_CIRCLE_DEG - diff)


def _axis_dev_90(yaw_deg: float, street_yaw_deg: float) -> float:
    d = _angle_diff_180(yaw_deg, street_yaw_deg)
    return min(d, abs(QUARTER_CIRCLE_DEG - d))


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


def _survey_village_centers(
    survey: dict[str, Any] | None,
    places: list[dict[str, Any]] | None = None,
    dedup_u: float = 600.0,
) -> list[tuple[str, float, float]]:
    centers: list[tuple[str, float, float]] = []
    if survey:
        sites = survey.get("terrain_features", {}).get("villages_and_historic_sites", {})
        centers.extend(
            (str(v["name"]), float(v["world_xy_local"][0]), float(v["world_xy_local"][1]))
            for v in sites.get("villages_and_hamlets", [])
        )
    if places:
        for item in places:
            name = str(item.get("name", "")).strip()
            xy = item.get("xy")
            if not name or not xy or len(xy) < COORD_AXES:
                continue
            px, py = float(xy[0]), float(xy[1])
            if not any(math.hypot(px - vx, py - vy) <= dedup_u for _, vx, vy in centers):
                centers.append((name, px, py))
    return centers


def _osm_place_centers(
    osm: dict[str, Any],
    layout: dict[str, Any],
    existing: list[tuple[str, float, float]],
    params: tuple[float, float],
) -> list[tuple[str, float, float]]:
    """Add named OSM village/hamlet/town nodes inside playable bounds if not already covered."""
    units_per_m, dedup_u = params
    out = list(existing)
    (pw, plo), (pe, phi) = layout["grid"]["playable_bounds_xy"]
    place_kinds = frozenset({"village", "hamlet", "town", "suburb"})
    for el in osm.get("elements", []):
        if el.get("type") != "node":
            continue
        tags = el.get("tags") or {}
        if tags.get("place") not in place_kinds or not tags.get("name"):
            continue
        xs, ys = _project_osm_way([(float(el["lon"]), float(el["lat"]))], layout, units_per_m)
        px, py = float(xs[0]), float(ys[0])
        if not (pw <= px <= pe and plo <= py <= phi):
            continue
        if not any(math.hypot(px - vx, py - vy) <= dedup_u for _, vx, vy in out):
            out.append((str(tags["name"]), px, py))
    return out


def _effective_layout(layout: dict[str, Any], survey: dict[str, Any] | None, cfg: dict[str, Any]) -> dict[str, Any]:
    """Use survey EPSG:2154 origin when a layout carries a stale >origin_fallback_m origin."""
    if not survey:
        return layout
    cf = survey.get("calibration_and_footprint") or {}
    if cf.get("crs") != "EPSG:2154" or not cf.get("origin_en"):
        return layout
    o_lay = layout["grid"]["origin_en_epsg2154"]
    o_srv = cf["origin_en"]
    fallback_m = float(cfg["guards"]["origin_fallback_m"])
    if math.hypot(float(o_lay[0]) - float(o_srv[0]), float(o_lay[1]) - float(o_srv[1])) <= fallback_m:
        return layout
    return {
        **layout,
        "grid": {**layout["grid"], "origin_en_epsg2154": [float(o_srv[0]), float(o_srv[1])]},
    }


def _extract_osm_features(
    osm_path: Path,
    layout: dict[str, Any],
    survey: dict[str, Any] | None,
    cfg: dict[str, Any],
    places: list[dict[str, Any]] | None = None,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]], dict[str, int], list[tuple[str, float, float]]]:
    proj_layout = _effective_layout(layout, survey, cfg)
    osm = json.loads(osm_path.read_text(encoding="utf-8"))
    nodes = {el["id"]: (float(el["lon"]), float(el["lat"])) for el in osm["elements"] if el["type"] == "node"}
    units_per_m = float(cfg["units_per_metre"])
    guards = cfg["guards"]
    base_centers = _survey_village_centers(survey, places, float(guards["places_dedup_u"]))
    v_centers = _osm_place_centers(osm, proj_layout, base_centers, (units_per_m, float(guards["osm_place_dedup_u"])))
    modern_tags = frozenset(cfg["modern_building_tags"])
    modern_prefixes = tuple(cfg["modern_key_prefixes"])
    inset = float(cfg["guards"]["edge_inset_u"])
    min_area = float(cfg["min_building_area_m2"])
    v_rad = float(cfg["guards"]["village_match_radius_u"])
    (pw, plo), (pe, phi) = proj_layout["grid"]["playable_bounds_xy"]

    churches: list[dict[str, Any]] = []
    buildings: list[dict[str, Any]] = []
    stats = {"modern_tag_skipped": 0, "out_of_bounds_skipped": 0, "small_shed_skipped": 0}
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
        status, rec = _osm_building_record(
            nds, tags, proj_layout, (units_per_m, inset, min_area, v_rad), ((pw, plo, pe, phi), v_centers)
        )
        if rec is None:
            stats[status] += 1
            continue
        (churches if rec.pop("is_church") else buildings).append(rec)
    return buildings, churches, stats, v_centers


def _osm_building_record(
    nds: list[tuple[float, float]],
    tags: dict[str, Any],
    layout: dict[str, Any],
    params: tuple[float, float, float, float],
    bounds_villages: tuple[tuple[float, float, float, float], list[tuple[str, float, float]]],
) -> tuple[str, dict[str, Any] | None]:
    units_per_m, inset, min_area, v_rad = params
    (pw, plo, pe, phi), v_centers = bounds_villages
    xs, ys = _project_osm_way(nds, layout, units_per_m)
    cx, cy_pt = float(xs.mean()), float(ys.mean())
    if not (pw + inset <= cx <= pe - inset and plo + inset <= cy_pt <= phi - inset):
        return "out_of_bounds_skipped", None
    area_m2 = HALF * abs(float(np.dot(xs, np.roll(ys, -1)) - np.dot(ys, np.roll(xs, -1)))) / (units_per_m * units_per_m)
    if area_m2 < min_area:
        return "small_shed_skipped", None
    dx, dy = xs - cx, ys - cy_pt
    _, eigvecs = np.linalg.eigh(np.cov(np.vstack([dx, dy])))
    major = eigvecs[:, 1]
    yaw_deg = math.degrees(math.atan2(float(major[1]), float(major[0]))) % HALF_CIRCLE_DEG
    btag = str(tags.get("building", ""))
    return "ok", {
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
                if not visited[v] and (ux - points[v][0]) ** 2 + (uy - points[v][1]) ** 2 <= eps2:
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
            covered, max_ink = _cluster_sheet_ink(
                buildings, comp, sheet, ink_mask, (layout, units_per_m, float(ps["village_ink_radius_m"]))
            )
            if covered and max_ink < int(ps["village_min_ink_pixels"]):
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
    covered, max_ink = False, 0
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


def _in_captured_strip(ctx: _FieldContext, y: float) -> bool:
    if ctx.seam_y is None:
        return False
    return y > ctx.seam_y if ctx.south_advance else y < ctx.seam_y


def _routes_preserved(ctx: _FieldContext, routes: dict[str, Any]) -> bool:
    """Return True if routes keep every baseline connected pair and paired-approach guarantee."""
    if not ctx.baseline_foot_pairs.issubset(routes["foot_connected_pairs"]):
        return False
    if not ctx.baseline_tank_pairs.issubset(routes["tank_connected_pairs"]):
        return False
    return frozenset(routes["paired_failures"]).issubset(ctx.baseline_paired_failures)


def _try_admit_sob(ctx: _FieldContext, pose: tuple[float, float, float], extent_xy: tuple[float, float]) -> bool:
    pad_u = float(ctx.cfg["guards"]["sob_route_pad_u"])
    trial = ctx.sob_occ.copy()
    _stamp_obb(trial, pose, extent_xy, pad_u)
    routes = street.check_routes(ctx.play_free, ctx.reserve, trial, ctx.hqs_rc + ctx.flags_rc, ctx.gates_rc)
    if not _routes_preserved(ctx, routes):
        return False
    ctx.sob_occ[:] = trial
    return True


def _spacing_ok(ctx: _FieldContext, x: float, y: float, extent_xy: tuple[float, float]) -> bool:
    min_space = float(ctx.recipe["min_spacing_u"])
    yard_gap = float(ctx.cfg["guards"]["yard_clear_gap_u"])
    rad = max(extent_xy) * HALF
    for px, py, pr in ctx.placed_bldgs:
        d = math.hypot(x - px, y - py)
        if d < min_space or d - rad - pr < yard_gap:
            return False
    return True


def _snapshot_ctx(ctx: _FieldContext) -> tuple[int, int, int, int, np.ndarray, np.ndarray, np.ndarray, Counter[str]]:
    return (
        len(ctx.placed),
        len(ctx.placed_bldgs),
        ctx.sob_count,
        ctx.ted_count,
        ctx.sob_occ.copy(),
        ctx.bldg_occ.copy(),
        ctx.wall_bush_blocked.copy(),
        ctx.flag_ring_counts.copy(),
    )


def _restore_ctx(
    ctx: _FieldContext, snap: tuple[int, int, int, int, np.ndarray, np.ndarray, np.ndarray, Counter[str]]
) -> None:
    n_placed, n_bldgs, sob_c, ted_c, occ, bocc, wocc, rings = snap
    del ctx.placed[n_placed:]
    del ctx.placed_bldgs[n_bldgs:]
    ctx.sob_count = sob_c
    ctx.ted_count = ted_c
    ctx.sob_occ[:] = occ
    ctx.bldg_occ[:] = bocc
    ctx.wall_bush_blocked[:] = wocc
    ctx.flag_ring_counts = rings


def _add_prop(
    ctx: _FieldContext,
    kind_info: tuple[str, str, str],
    pose: tuple[float, float, float],
    extent_xy: tuple[float, float],
    meta: tuple[bool, str] = (False, ""),
) -> PlacedProp:
    layer, category, prop_type = kind_info
    rx, ry, yaw = round(pose[0], 1), round(pose[1], 1), round(pose[2], 1)
    inherited, village = meta
    prop = PlacedProp(
        layer=layer,
        category=category,
        prop_type=prop_type,
        x=rx,
        y=ry,
        z=round(_height_at(ctx.z, rx, ry), 2),
        yaw_deg=yaw,
        extent_xy=extent_xy,
        zone=_zone_of(ctx, rx, ry),
        inherited=inherited,
        village=village,
    )
    ctx.placed.append(prop)
    if layer == "SOB":
        ctx.sob_count += 1
    else:
        ctx.ted_count += 1
    if category in BUILDING_CATEGORIES:
        ctx.placed_bldgs.append((rx, ry, max(extent_xy) * HALF))
        _stamp_obb(ctx.bldg_occ, (rx, ry, yaw), extent_xy, 0.0)
        flag_ring = float(ctx.cfg["guards"]["flag_capture_ring_u"])
        for fx, fy, fk, _ in ctx.flags:
            if math.hypot(rx - fx, ry - fy) <= flag_ring:
                ctx.flag_ring_counts[fk] += 1
                break
    if category in WALL_CLEAR_CATEGORIES:
        _stamp_obb(ctx.wall_bush_blocked, (rx, ry, yaw), extent_xy, float(ctx.cfg["guards"]["bush_wall_gap_u"]))
    return prop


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
        **dict.fromkeys(pools["compact_houses"], "building_intact"),
        **dict.fromkeys(pools["ruin_ted"], "building_ruin"),
        **dict.fromkeys(pools["walls"], "wall"),
        **dict.fromkeys(pools["farm_props"], "farm_prop"),
        **dict.fromkeys(pools["wrecks"], "wreck"),
    }
    if prop_type in lookup:
        return lookup[prop_type]
    return "tree_live" if _is_tree_prop(prop_type) else "camp"


def _inherit_prior_strip(ctx: _FieldContext, prior_dir: Path) -> dict[str, int]:
    """Carry SOB destructibles and TED decorations from prior depth into the captured strip."""
    require(int(ctx.layout["depth"]) > 0, "prior_dir requires depth > 0")
    require(ctx.seam_y is not None, "prior_dir requires shift.captured_seam_y")
    shift_u = float(ctx.layout.get("shift", {}).get("units", 0.0))
    require(shift_u > 0.0, "prior_dir requires positive shift.units")
    shift_delta = shift_u if ctx.south_advance else -shift_u

    stats = {"inherited_sob": 0, "inherited_sob_skipped": 0, "inherited_ted": 0, "inherited_ted_skipped": 0}
    (pw, plo), (pe, phi) = ctx.layout["grid"]["playable_bounds_xy"]
    extents = ctx.cfg["destructible_extents"]
    prior_sobs = sorted(prior_dir.glob("*_SHARED.sob"))
    require(len(prior_sobs) == 1, "expected one prior _SHARED.sob")
    prior_objs = sob.Objects(prior_sobs[0], prior_sobs[0].read_bytes())

    for rec in prior_objs.destructibles(extents):
        nx, ny = round(rec["x"], 1), round(rec["y"] + shift_delta, 1)
        if not (pw <= nx <= pe and plo <= ny <= phi and _in_captured_strip(ctx, ny)):
            continue
        if ctx.sob_count + 1 > int(ctx.recipe["max_sob_props"]):
            stats["inherited_sob_skipped"] += 1
            continue
        ex, ey = map(float, extents[rec["type"]])
        cat = _classify_prop_type(rec["type"], ctx.cfg)
        pose = (nx, ny, round(float(rec["yaw_deg"]), 1))
        guard_mask = ctx.bldg_blocked if cat in BUILDING_CATEGORIES else ctx.dress_blocked
        if _footprint_blocked(ctx, guard_mask, pose, (ex, ey), 0.0) or not _try_admit_sob(ctx, pose, (ex, ey)):
            stats["inherited_sob_skipped"] += 1
            continue
        _add_prop(ctx, ("SOB", cat, rec["type"]), pose, (ex, ey), (True, INHERITED_LABEL))
        stats["inherited_sob"] += 1

    added, skipped = _inherit_prior_ted(ctx, prior_dir, shift_delta)
    stats["inherited_ted"] = added
    stats["inherited_ted_skipped"] = skipped
    return stats


def _inherit_prior_ted(ctx: _FieldContext, prior_dir: Path, shift_delta: float) -> tuple[int, int]:
    prior_teds = sorted(prior_dir.glob("*.ted"))
    require(len(prior_teds) == 1, "expected one prior .ted")
    prior_terrain = ted.Terrain(prior_teds[0].read_bytes())
    (pw, plo), (pe, phi) = ctx.layout["grid"]["playable_bounds_xy"]
    dedup_u = float(ctx.cfg["guards"]["inherit_dedup_u"])
    existing_xy = [
        (_name(fields(scene._child(item, scenery.HEADER))[3]), xyz[0], xyz[1])
        for _, xyz, item, _ in scene._props(ctx.terrain)
    ]
    added = skipped = 0
    for _, (px, py, _), item, comp in scene._props(prior_terrain):
        nx, ny = round(px, 1), round(py + shift_delta, 1)
        if not (pw <= nx <= pe and plo <= ny <= phi and _in_captured_strip(ctx, ny)):
            continue
        kind = _name(fields(scene._child(item, scenery.HEADER))[3])
        if any(k == kind and math.hypot(nx - ex, ny - ey) <= dedup_u for k, ex, ey in existing_xy):
            continue
        if ctx.ted_count + 1 > int(ctx.recipe["max_ted_props"]):
            skipped += 1
            continue
        cat = _classify_prop_type(kind, ctx.cfg)
        ext = tuple(map(float, ctx.cfg["decoration_extents"].get(cat, [70.0, 70.0])))
        guard_mask = ctx.bldg_blocked if cat in BUILDING_CATEGORIES else ctx.dress_blocked
        pos_f = fields(scene._child(comp, scene.TRANSFORM))
        yaw = round(float(scene.XYZ.unpack(pos_f[1])[2]), 1) if 1 in pos_f else 0.0
        if _footprint_blocked(ctx, guard_mask, (nx, ny, yaw), ext, 0.0):
            skipped += 1
            continue
        _add_prop(ctx, ("TED", cat, kind), (nx, ny, yaw), ext, (True, INHERITED_LABEL))
        added += 1
    return added, skipped


def _flag_ring_available(ctx: _FieldContext, x: float, y: float) -> bool:
    flag_ring = float(ctx.cfg["guards"]["flag_capture_ring_u"])
    max_per_flag = int(ctx.cfg["guards"]["max_buildings_per_flag_ring"])
    near = next((fk for fx, fy, fk, _ in ctx.flags if math.hypot(x - fx, y - fy) <= flag_ring), None)
    return near is None or ctx.flag_ring_counts[near] < max_per_flag


def _align_yaws(ctx: _FieldContext, raw_yaw_deg: float, street_yaw_deg: float) -> list[float]:
    """Keep footprints already within street_axis_keep_deg or align parallel/square to the local bend."""
    guards = ctx.cfg["guards"]
    keep_deg = float(guards["street_axis_keep_deg"])
    jitter = float(guards["street_axis_jitter_deg"])
    if _axis_dev_90(raw_yaw_deg, street_yaw_deg) <= keep_deg:
        base = round(raw_yaw_deg % HALF_CIRCLE_DEG, 1)
        return [base, round((base + QUARTER_CIRCLE_DEG) % HALF_CIRCLE_DEG, 1)]
    diff_par = _angle_diff_180(raw_yaw_deg, street_yaw_deg)
    diff_perp = abs(QUARTER_CIRCLE_DEG - diff_par)
    gable_end = diff_perp < diff_par or float(ctx.rng.random()) < float(guards["gable_end_share"])
    par = (street_yaw_deg + float(ctx.rng.uniform(-jitter, jitter))) % HALF_CIRCLE_DEG
    perp = (par + QUARTER_CIRCLE_DEG) % HALF_CIRCLE_DEG
    first, second = (perp, par) if gable_end else (par, perp)
    return [round(first, 1), round(second, 1)]


def _candidate_models(
    ctx: _FieldContext, rec: dict[str, Any], zone: str, road_info: dict[str, Any]
) -> list[tuple[str, str, str, tuple[float, float]]]:
    """Return ordered model candidates that fit the plot size and available street frontage."""
    pools = ctx.cfg["pools"]
    extents = ctx.cfg["destructible_extents"]
    if float(ctx.rng.random()) < float(ctx.recipe["ruin_prob"][zone]):
        ted_pool = pools["ruin_ted"]
        ted_type = ted_pool[int(ctx.rng.integers(0, len(ted_pool)))]
        ted_opt = ("TED", "building_ruin", ted_type, tuple(map(float, ctx.cfg["decoration_extents"]["building_ruin"])))
        sob_type = pools["ruin_sob"]
        sob_opt = ("SOB", "building_ruin", sob_type, tuple(map(float, extents[sob_type])))
        prefer_ted = float(ctx.rng.random()) < float(ctx.cfg["guards"]["ruin_ted_share"])
        return [ted_opt, sob_opt] if prefer_ted else [sob_opt, ted_opt]

    compact = list(pools["compact_houses"])
    ctx.rng.shuffle(compact)
    avail_depth = road_info["verge"] - float(ctx.cfg["guards"]["road_extra_clear_u"])
    ordered: list[str] = []
    if rec["area_m2"] > float(ctx.cfg["barn_min_area_m2"]) and rec["village"] == OUTLYING_FARM:
        ordered.append(pools["barn"])
    elif rec["area_m2"] < float(ctx.cfg["small_house_max_area_m2"]):
        ordered.append(pools["small_house"])
    elif avail_depth >= float(ctx.cfg["guards"]["compact_avail_depth_u"]):
        full_pool = pools["intact_houses"]
        ordered.append(full_pool[int(ctx.rng.integers(0, len(full_pool)))])
    for name in compact:
        if name not in ordered:
            ordered.append(name)
    return [("SOB", "building_intact", name, tuple(map(float, extents[name]))) for name in ordered]


def _try_place_building(ctx: _FieldContext, rec: dict[str, Any], road_info: dict[str, Any], max_slope: float) -> bool:
    bx, by = round(float(rec["x"]), 1), round(float(rec["y"]), 1)
    if not _flag_ring_available(ctx, bx, by):
        return False
    yaws = _align_yaws(ctx, float(rec["yaw_deg"]), road_info["street_yaw"])
    for layer, cat, ptype, ext in _candidate_models(ctx, rec, _zone_of(ctx, bx, by), road_info):
        if not _spacing_ok(ctx, bx, by, ext):
            continue
        if layer == "SOB" and ctx.sob_count + 1 > int(ctx.recipe["max_sob_props"]):
            continue
        if layer == "TED" and ctx.ted_count + 1 > int(ctx.recipe["max_ted_props"]):
            continue
        for yaw in yaws:
            pose = (bx, by, yaw)
            if _footprint_blocked(ctx, ctx.bldg_blocked, pose, ext):
                continue
            if _foundation_dev(ctx.z, pose, ext) > max_slope:
                continue
            if layer == "SOB" and not _try_admit_sob(ctx, pose, ext):
                continue
            _add_prop(ctx, (layer, cat, ptype), pose, ext, (False, rec["village"]))
            return True
    return False


def _score_church_site(
    ctx: _FieldContext,
    ch_rec: dict[str, Any],
    ext: tuple[float, float],
    max_slope: float,
) -> list[tuple[float, float, float, float]]:
    guards = ctx.cfg["guards"]
    max_road = float(guards["church_max_road_dist_u"])
    min_verge = float(guards["min_road_verge_u"])
    ideal_lo = float(guards["village_ideal_min_u"])
    ideal_hi = float(guards["village_ideal_max_u"])
    radii = [float(r) for r in guards["church_search_radii_u"]]
    step_deg = int(guards["church_search_step_deg"])
    cx, cy_pt = float(ch_rec["x"]), float(ch_rec["y"])
    sites: list[tuple[float, float, float, float]] = []
    for rad in radii:
        angles = [0] if rad == 0.0 else list(range(0, int(FULL_CIRCLE_DEG), step_deg))
        for ang in angles:
            tx = round(cx + rad * math.cos(math.radians(ang)), 1)
            ty = round(cy_pt + rad * math.sin(math.radians(ang)), 1)
            if (ctx.inherited_strip_locked and _in_captured_strip(ctx, ty)) or not _flag_ring_available(ctx, tx, ty):
                continue
            if not _spacing_ok(ctx, tx, ty, ext):
                continue
            rf = _road_frame(ctx, tx, ty)
            if rf is None or rf["dist"] > max_road or rf["verge"] < min_verge:
                continue
            for yaw in _align_yaws(ctx, float(ch_rec["yaw_deg"]), rf["street_yaw"]):
                pose = (tx, ty, yaw)
                if _footprint_blocked(ctx, ctx.bldg_blocked, pose, ext):
                    continue
                if _foundation_dev(ctx.z, pose, ext) <= max_slope:
                    road_pen = max(0.0, ideal_lo - rf["dist"], rf["dist"] - ideal_hi)
                    sites.append((rad * HALF + road_pen, tx, ty, yaw))
                    break
    sites.sort(key=lambda item: item[0])
    return sites


def _place_church_setting(
    ctx: _FieldContext, church_xy: tuple[float, float], osm_bldgs: list[dict[str, Any]], max_slope: float
) -> int:
    guards = ctx.cfg["guards"]
    setting_rad = float(guards["church_setting_radius_u"])
    max_v_road = float(guards["village_max_road_dist_u"])
    min_verge = float(guards["min_road_verge_u"])
    min_need = int(guards["church_min_neighbours"])
    cx, cy_pt = church_xy
    existing = sum(1 for px, py, _ in ctx.placed_bldgs[:-1] if math.hypot(px - cx, py - cy_pt) <= setting_rad)
    if existing >= min_need:
        return existing
    nearby: list[tuple[float, dict[str, Any], dict[str, Any]]] = []
    for rec in osm_bldgs:
        if ctx.inherited_strip_locked and _in_captured_strip(ctx, rec["y"]):
            continue
        d_ch = math.hypot(rec["x"] - cx, rec["y"] - cy_pt)
        if d_ch > setting_rad:
            continue
        rf = _road_frame(ctx, rec["x"], rec["y"])
        if rf is None or rf["dist"] > max_v_road or rf["verge"] < min_verge:
            continue
        nearby.append((d_ch + abs(rf["dist"] - float(guards["ideal_road_distance_u"])) * HALF, rec, rf))
    nearby.sort(key=lambda item: item[0])
    added = existing
    for _, rec, rf in nearby:
        if added >= min_need or len(ctx.placed_bldgs) >= int(ctx.recipe["max_buildings"]):
            break
        if _try_place_building(ctx, rec, rf, max_slope):
            added += 1
    return added


def _try_admit_church_with_setting(
    ctx: _FieldContext,
    church_info: tuple[str, str, tuple[float, float], str],
    sites: list[tuple[float, float, float, float]],
    osm_bldgs: list[dict[str, Any]],
    max_bldg_slope: float,
) -> bool:
    cat, ptype, ext, vname = church_info
    min_need = int(ctx.cfg["guards"]["church_min_neighbours"])
    for _, tx, ty, yaw in sites:
        snap = _snapshot_ctx(ctx)
        if not _try_admit_sob(ctx, (tx, ty, yaw), ext):
            continue
        _add_prop(ctx, ("SOB", cat, ptype), (tx, ty, yaw), ext, (False, vname))
        if _place_church_setting(ctx, (tx, ty), osm_bldgs, max_bldg_slope) >= min_need:
            return True
        _restore_ctx(ctx, snap)
    return False


def _place_churches(ctx: _FieldContext, osm_churches: list[dict[str, Any]], osm_bldgs: list[dict[str, Any]]) -> None:
    guards = ctx.cfg["guards"]
    max_bldg_slope = float(guards["max_foundation_dev_u"])
    max_ch_slope = max_bldg_slope + float(guards["church_slope_bonus_u"])
    max_churches = int(guards["max_churches_per_map"])
    min_ch_gap = float(guards["church_min_spacing_u"])
    placed_villages: set[str] = set()
    church_xy: list[tuple[float, float]] = [(p.x, p.y) for p in ctx.placed if p.category in CHURCH_CATEGORIES]
    ordered = sorted(osm_churches, key=lambda c: (c["village"] == OUTLYING_FARM, -float(c.get("area_m2", 0.0))))
    for ch_rec in ordered:
        if (
            len(church_xy) >= max_churches
            or len(ctx.placed_bldgs) >= int(ctx.recipe["max_buildings"])
            or ctx.sob_count + 1 > int(ctx.recipe["max_sob_props"])
        ):
            break
        vname = ch_rec["village"]
        if vname != OUTLYING_FARM and vname in placed_villages:
            continue
        cx, cy_pt = float(ch_rec["x"]), float(ch_rec["y"])
        if ctx.inherited_strip_locked and _in_captured_strip(ctx, cy_pt):
            continue
        if any(math.hypot(cx - ox, cy_pt - oy) < min_ch_gap for ox, oy in church_xy):
            continue
        ruined = abs(cy_pt - float(np.interp(cx, ctx.fl_xs, ctx.fl_mid))) <= float(ctx.recipe["church_ruined_within_u"])
        ptype = ctx.cfg["pools"]["church_ruin"] if ruined else ctx.cfg["pools"]["church_intact"]
        ext = tuple(map(float, ctx.cfg["destructible_extents"][ptype]))
        sites = [
            s
            for s in _score_church_site(ctx, ch_rec, ext, max_ch_slope)
            if all(math.hypot(s[1] - ox, s[2] - oy) >= min_ch_gap for ox, oy in church_xy)
        ]
        cat = "church_ruin" if ruined else "church_intact"
        if sites and _try_admit_church_with_setting(ctx, (cat, ptype, ext, vname), sites, osm_bldgs, max_bldg_slope):
            placed_villages.add(vname)
            placed_ch = next((p for p in reversed(ctx.placed) if p.category in CHURCH_CATEGORIES), None)
            if placed_ch is not None:
                church_xy.append((placed_ch.x, placed_ch.y))


def _score_candidate(ctx: _FieldContext, rec: dict[str, Any], rf: dict[str, Any]) -> float:
    guards = ctx.cfg["guards"]
    d_road = rf["dist"]
    if rec["village"] == OUTLYING_FARM:
        score = float(ctx.rng.uniform(0.0, float(guards["jitter_max_u"])))
    else:
        ideal_lo, ideal_hi = float(guards["village_ideal_min_u"]), float(guards["village_ideal_max_u"])
        win_lo, win_hi = float(guards["village_front_min_u"]), float(guards["village_front_max_u"])
        if ideal_lo <= d_road <= ideal_hi:
            dist_cost = 0.0
        elif win_lo <= d_road <= win_hi:
            dist_cost = max(ideal_lo - d_road, d_road - ideal_hi)
        else:
            dist_cost = float(guards["village_outside_window_penalty_u"]) + max(win_lo - d_road, d_road - win_hi)
        score = dist_cost + float(ctx.rng.uniform(0.0, float(guards["jitter_max_u"]) * HALF))
    if rec.get("historic_core"):
        score += float(ctx.cfg["period_sheet"]["historic_core_bonus_u"])
    if _axis_dev_90(float(rec["yaw_deg"]), rf["street_yaw"]) <= float(guards["street_axis_keep_deg"]):
        score += float(guards["street_axis_bonus_u"])
    if ctx.flags:
        flag_pad = float(guards["flag_inner_pad_u"]) + float(guards["flag_ring_bonus_margin_u"])
        flag_ring = float(guards["flag_capture_ring_u"])
        min_fd = min(math.hypot(rec["x"] - fx, rec["y"] - fy) for fx, fy, _, _ in ctx.flags)
        if flag_pad <= min_fd <= flag_ring:
            score += float(guards["flag_ring_bonus_u"])
    return score


def _build_street_chains(
    named: list[dict[str, Any]], max_gap_u: float
) -> tuple[list[dict[str, Any]], dict[tuple[str, int, int], list[dict[str, Any]]]]:
    by_side: dict[tuple[str, int, int], list[dict[str, Any]]] = {}
    for item in named:
        key = (item["rec"]["village"], item["rf"]["road_id"], item["rf"]["side"])
        by_side.setdefault(key, []).append(item)
    chains: list[dict[str, Any]] = []
    for key, items in by_side.items():
        items.sort(key=lambda it: it["rf"]["station"])
        cur: list[dict[str, Any]] = []
        for it in items:
            if cur and it["rf"]["station"] - cur[-1]["rf"]["station"] > max_gap_u:
                chains.append({"key": key, "items": cur, "best": min(x["score"] for x in cur)})
                cur = []
            cur.append(it)
        if cur:
            chains.append({"key": key, "items": cur, "best": min(x["score"] for x in cur)})
    return chains, by_side


def _chain_walk_order(items: list[dict[str, Any]]) -> list[int]:
    seed_i = min(range(len(items)), key=lambda idx: items[idx]["score"])
    order = [seed_i]
    left, right = seed_i - 1, seed_i + 1
    while left >= 0 or right < len(items):
        if right < len(items) and (left < 0 or items[right]["score"] <= items[left]["score"]):
            order.append(right)
            right += 1
        elif left >= 0:
            order.append(left)
            left -= 1
    return order


def _place_opposite_return(
    ctx: _FieldContext,
    opp_pool: list[dict[str, Any]],
    station_span: tuple[float, float],
    village_counts: Counter[str],
    caps: tuple[int, int, float],
) -> None:
    max_bldgs, per_village_cap, max_slope = caps
    opp_max = int(ctx.cfg["guards"]["run_opposite_max"])
    opp_pad = float(ctx.cfg["guards"]["opposite_station_pad_u"])
    s_lo, s_hi = station_span[0] - opp_pad, station_span[1] + opp_pad
    opp_items = [it for it in opp_pool if not it["used"] and s_lo <= it["rf"]["station"] <= s_hi]
    opp_items.sort(key=lambda it: it["score"])
    opp_added = 0
    for it in opp_items:
        vname = it["rec"]["village"]
        if opp_added >= opp_max or len(ctx.placed_bldgs) >= max_bldgs or village_counts[vname] >= per_village_cap:
            break
        if _try_place_building(ctx, it["rec"], it["rf"], max_slope):
            it["used"] = True
            village_counts[vname] += 1
            opp_added += 1


def _place_one_run(
    ctx: _FieldContext,
    chain: dict[str, Any],
    by_side: dict[tuple[str, int, int], list[dict[str, Any]]],
    village_counts: Counter[str],
    caps: tuple[int, int, float],
) -> None:
    max_bldgs, per_village_cap, max_slope = caps
    guards = ctx.cfg["guards"]
    run_max = int(guards["run_max_buildings"])
    village, road_id, side = chain["key"]
    items = chain["items"]
    placed_stations: list[float] = []
    placed_items: list[dict[str, Any]] = []
    snap = _snapshot_ctx(ctx)
    for idx in _chain_walk_order(items):
        if len(placed_stations) >= run_max or len(ctx.placed_bldgs) >= max_bldgs:
            break
        if village_counts[village] >= per_village_cap or items[idx]["used"]:
            continue
        if _try_place_building(ctx, items[idx]["rec"], items[idx]["rf"], max_slope):
            items[idx]["used"] = True
            village_counts[village] += 1
            placed_stations.append(items[idx]["rf"]["station"])
            placed_items.append(items[idx])
    if len(placed_items) == 1:
        only = placed_items[0]["rec"]
        pair_max = float(guards["village_pair_max_dist_u"])
        if not any(math.hypot(only["x"] - px, only["y"] - py) <= pair_max for px, py, _ in ctx.placed_bldgs[:-1]):
            _restore_ctx(ctx, snap)
            placed_items[0]["used"] = False
            village_counts[village] -= 1
            return
    if len(placed_stations) >= int(guards["run_min_buildings"]):
        _place_opposite_return(
            ctx,
            by_side.get((village, road_id, -side), []),
            (min(placed_stations), max(placed_stations)),
            village_counts,
            caps,
        )


def _attach_village_pair(
    ctx: _FieldContext,
    it: dict[str, Any],
    rem: list[dict[str, Any]],
    village_counts: Counter[str],
    max_slope: float,
) -> None:
    pair_max = float(ctx.cfg["guards"]["village_pair_max_dist_u"])
    vname = it["rec"]["village"]
    rx, ry = it["rec"]["x"], it["rec"]["y"]
    partners = [
        o
        for o in rem
        if o is not it
        and not o["used"]
        and o["rec"]["village"] == vname
        and math.hypot(rx - o["rec"]["x"], ry - o["rec"]["y"]) <= pair_max
    ]
    if not partners:
        return
    snap = _snapshot_ctx(ctx)
    if not _try_place_building(ctx, it["rec"], it["rf"], max_slope):
        return
    for partner in partners:
        if _try_place_building(ctx, partner["rec"], partner["rf"], max_slope):
            it["used"] = partner["used"] = True
            village_counts[vname] += 2
            return
    _restore_ctx(ctx, snap)


def _place_named_clusters(
    ctx: _FieldContext, named: list[dict[str, Any]], village_counts: Counter[str], caps: tuple[int, int, float]
) -> None:
    max_bldgs, per_village_cap, max_slope = caps
    pair_max = float(ctx.cfg["guards"]["village_pair_max_dist_u"])
    rem = sorted((it for it in named if not it["used"]), key=lambda it: it["score"])
    for it in rem:
        if len(ctx.placed_bldgs) >= max_bldgs:
            break
        vname = it["rec"]["village"]
        if it["used"] or village_counts[vname] >= per_village_cap:
            continue
        rx, ry = it["rec"]["x"], it["rec"]["y"]
        if any(math.hypot(rx - px, ry - py) <= pair_max for px, py, _ in ctx.placed_bldgs) and _try_place_building(
            ctx, it["rec"], it["rf"], max_slope
        ):
            it["used"] = True
            village_counts[vname] += 1
    for it in rem:
        if len(ctx.placed_bldgs) + 1 >= max_bldgs:
            break
        vname = it["rec"]["village"]
        if it["used"] or village_counts[vname] + 1 >= per_village_cap:
            continue
        rx, ry = it["rec"]["x"], it["rec"]["y"]
        if any(math.hypot(rx - px, ry - py) <= pair_max for px, py, _ in ctx.placed_bldgs):
            if _try_place_building(ctx, it["rec"], it["rf"], max_slope):
                it["used"] = True
                village_counts[vname] += 1
        else:
            _attach_village_pair(ctx, it, rem, village_counts, max_slope)


def _partition_candidates(
    ctx: _FieldContext, osm_bldgs: list[dict[str, Any]]
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    guards = ctx.cfg["guards"]
    max_v_road = float(guards["village_max_road_dist_u"])
    max_f_road = float(guards["max_road_distance_u"])
    min_verge = float(guards["min_road_verge_u"])
    named: list[dict[str, Any]] = []
    farms: list[dict[str, Any]] = []
    for rec in osm_bldgs:
        if ctx.inherited_strip_locked and _in_captured_strip(ctx, rec["y"]):
            continue
        rf = _road_frame(ctx, rec["x"], rec["y"])
        if rf is None or rf["verge"] < min_verge:
            continue
        is_farm = rec["village"] == OUTLYING_FARM
        if rf["dist"] > (max_f_road if is_farm else max_v_road):
            continue
        entry = {"rec": rec, "rf": rf, "score": _score_candidate(ctx, rec, rf), "used": False}
        (farms if is_farm else named).append(entry)
    return named, farms


def _place_interleaved_runs(
    ctx: _FieldContext,
    named: list[dict[str, Any]],
    village_counts: Counter[str],
    caps: tuple[int, int, float],
) -> None:
    guards = ctx.cfg["guards"]
    chains, by_side = _build_street_chains(named, float(guards["run_max_gap_u"]))
    min_run = int(guards["run_min_buildings"])
    per_v_chains: dict[str, list[dict[str, Any]]] = {}
    for ch in chains:
        if len(ch["items"]) >= min_run:
            per_v_chains.setdefault(ch["key"][0], []).append(ch)
    for lst in per_v_chains.values():
        lst.sort(key=lambda ch: ch["best"])
    max_bldgs = caps[0]
    round_idx = 0
    while len(ctx.placed_bldgs) < max_bldgs:
        wave = [lst[round_idx] for lst in per_v_chains.values() if round_idx < len(lst)]
        wave.sort(key=lambda ch: ch["best"])
        if not wave:
            break
        for ch in wave:
            if len(ctx.placed_bldgs) >= max_bldgs:
                break
            _place_one_run(ctx, ch, by_side, village_counts, caps)
        round_idx += 1


def _place_buildings(ctx: _FieldContext, osm_bldgs: list[dict[str, Any]]) -> None:
    if ctx.roadside is None:
        return
    guards = ctx.cfg["guards"]
    max_bldgs = int(ctx.recipe["max_buildings"])
    max_slope = float(guards["max_foundation_dev_u"])
    per_village_cap = max(int(guards["per_village_min_cap"]), int(max_bldgs * float(guards["per_village_share"])))
    village_counts: Counter[str] = Counter(p.village for p in ctx.placed if p.category in BUILDING_CATEGORIES)
    named, farms = _partition_candidates(ctx, osm_bldgs)
    caps = (max_bldgs, per_village_cap, max_slope)
    _place_interleaved_runs(ctx, named, village_counts, caps)
    _place_named_clusters(ctx, named, village_counts, caps)
    for it in sorted(farms, key=lambda item: item["score"]):
        if len(ctx.placed_bldgs) >= max_bldgs:
            break
        if _try_place_building(ctx, it["rec"], it["rf"], max_slope):
            it["used"] = True
            village_counts[OUTLYING_FARM] += 1


def _place_ruin_frags(ctx: _FieldContext, bp: PlacedProp) -> None:
    """Cluster surviving short wall returns and rubble along the ruined building's former walls."""
    if bp.category not in ("building_ruin", "church_ruin"):
        return
    guards, pools = ctx.cfg["guards"], ctx.cfg["pools"]
    sob_ext = tuple(map(float, ctx.cfg["destructible_extents"][pools["ruin_frag_sob"]]))
    ted_ext = tuple(map(float, ctx.cfg["decoration_extents"]["ruin_frag"]))
    th = math.radians(bp.yaw_deg)
    ux, uy = math.cos(th), math.sin(th)
    vx, vy = -uy, ux
    rf = _road_frame(ctx, bp.x, bp.y)
    # Orient perpendicular axis v away from the street so rubble stays along the plot, not across crossroads.
    if rf is not None and (vx * rf["nx"] + vy * rf["ny"]) < 0.0:
        vx, vy = -vx, -vy
    min_d, max_d = float(guards["ruin_frag_min_dist_u"]), float(guards["ruin_frag_max_dist_u"])
    lat_max = float(guards["ruin_frag_lateral_max_u"])
    for k in range(int(ctx.recipe["frags_per_ruin"])):
        along = float(ctx.rng.uniform(-lat_max, lat_max))
        perp = float(ctx.rng.uniform(min_d * HALF, max_d)) if k % 2 == 0 else float(ctx.rng.uniform(-min_d, max_d))
        fx, fy = round(bp.x + ux * along + vx * perp, 1), round(bp.y + uy * along + vy * perp, 1)
        if ctx.inherited_strip_locked and _in_captured_strip(ctx, fy):
            continue
        use_sob = k == 0 and ctx.sob_count + 1 <= int(ctx.recipe["max_sob_props"]) - int(
            guards["sob_reserve_ruin_frag"]
        )
        wall_yaw = round((bp.yaw_deg + (QUARTER_CIRCLE_DEG if k % 2 else 0.0)) % HALF_CIRCLE_DEG, 1)
        if (
            use_sob
            and not _footprint_blocked(ctx, ctx.dress_blocked | ctx.sob_occ, (fx, fy, wall_yaw), sob_ext)
            and _try_admit_sob(ctx, (fx, fy, wall_yaw), sob_ext)
        ):
            _add_prop(
                ctx, ("SOB", "ruin_frag", pools["ruin_frag_sob"]), (fx, fy, wall_yaw), sob_ext, (False, bp.village)
            )
        elif ctx.ted_count + 1 <= int(ctx.recipe["max_ted_props"]) and not _footprint_blocked(
            ctx, ctx.dress_blocked, (fx, fy, wall_yaw), ted_ext
        ):
            _add_prop(
                ctx, ("TED", "ruin_frag", pools["ruin_frag_ted"]), (fx, fy, wall_yaw), ted_ext, (False, bp.village)
            )


def _place_church_yard_walls(ctx: _FieldContext, bp: PlacedProp, rf: dict[str, Any], walls_added: int) -> int:
    guards, pools = ctx.cfg["guards"], ctx.cfg["pools"]
    sob_limit = int(ctx.recipe["max_sob_props"]) - int(guards["sob_reserve_wall"])
    wtype = pools["walls"][0]
    wext = tuple(map(float, ctx.cfg["destructible_extents"][wtype]))
    nx, ny = rf["nx"], rf["ny"]
    tx, ty = -ny, nx
    back_off = float(guards["church_yard_wall_offset_u"])
    side_off = float(guards["church_yard_wall_side_u"])
    par_yaw = round(rf["street_yaw"], 1)
    perp_yaw = round((par_yaw + QUARTER_CIRCLE_DEG) % HALF_CIRCLE_DEG, 1)
    wall_mask = ctx.dress_blocked | ctx.front_setback
    slots = [
        (bp.x + nx * back_off - tx * (side_off * HALF), bp.y + ny * back_off - ty * (side_off * HALF), par_yaw),
        (bp.x + nx * back_off + tx * (side_off * HALF), bp.y + ny * back_off + ty * (side_off * HALF), par_yaw),
        (bp.x + nx * (side_off * HALF) - tx * back_off, bp.y + ny * (side_off * HALF) - ty * back_off, perp_yaw),
        (bp.x + nx * (side_off * HALF) + tx * back_off, bp.y + ny * (side_off * HALF) + ty * back_off, perp_yaw),
    ]
    for wx, wy, wyaw in slots:
        if walls_added >= int(ctx.recipe["max_walls"]) or ctx.sob_count + 1 > sob_limit:
            break
        wx_r, wy_r = round(wx, 1), round(wy, 1)
        if ctx.inherited_strip_locked and _in_captured_strip(ctx, wy_r):
            continue
        if _footprint_blocked(ctx, wall_mask | ctx.sob_occ, (wx_r, wy_r, wyaw), wext):
            continue
        if not _try_admit_sob(ctx, (wx_r, wy_r, wyaw), wext):
            continue
        _add_prop(ctx, ("SOB", "wall", wtype), (wx_r, wy_r, wyaw), wext, (False, bp.village))
        walls_added += 1
    return walls_added


def _place_yard_walls(ctx: _FieldContext, bp: PlacedProp, walls_added: int) -> int:
    guards, pools = ctx.cfg["guards"], ctx.cfg["pools"]
    sob_limit = int(ctx.recipe["max_sob_props"]) - int(guards["sob_reserve_wall"])
    rf = _road_frame(ctx, bp.x, bp.y)
    if walls_added >= int(ctx.recipe["max_walls"]) or ctx.sob_count + 1 > sob_limit or rf is None:
        return walls_added
    if bp.category in CHURCH_CATEGORIES:
        return _place_church_yard_walls(ctx, bp, rf, walls_added)
    ax, ay = rf["nx"], rf["ny"]
    px, py = -ay, ax
    wall_mask = ctx.dress_blocked | ctx.front_setback
    par_yaw = round(rf["street_yaw"], 1)
    for w_i in range(int(ctx.recipe["walls_per_bldg"])):
        if walls_added >= int(ctx.recipe["max_walls"]) or ctx.sob_count + 1 > sob_limit:
            break
        off_back = float(guards["wall_back_base_u"]) + (w_i // 2) * float(guards["wall_back_step_u"])
        off_side = (w_i - 1) * float(guards["wall_side_step_u"])
        wx, wy = round(bp.x + ax * off_back + px * off_side, 1), round(bp.y + ay * off_back + py * off_side, 1)
        if ctx.inherited_strip_locked and _in_captured_strip(ctx, wy):
            continue
        wtype = pools["walls"][w_i % len(pools["walls"])]
        wext = tuple(map(float, ctx.cfg["destructible_extents"][wtype]))
        if _footprint_blocked(ctx, wall_mask | ctx.sob_occ, (wx, wy, par_yaw), wext) or not _try_admit_sob(
            ctx, (wx, wy, par_yaw), wext
        ):
            continue
        _add_prop(ctx, ("SOB", "wall", wtype), (wx, wy, par_yaw), wext, (False, bp.village))
        walls_added += 1
    return walls_added


def _in_nearest_bldg_rear(
    ctx: _FieldContext, pt_xy: tuple[float, float], owner: PlacedProp, normal_xy: tuple[float, float]
) -> bool:
    gx, gy = pt_xy
    nx, ny = normal_xy
    min_rear = float(ctx.cfg["guards"]["rear_halfplane_min_u"])
    if (gx - owner.x) * nx + (gy - owner.y) * ny <= min_rear:
        return False
    best_d2 = (gx - owner.x) ** 2 + (gy - owner.y) ** 2
    for px, py, _ in ctx.placed_bldgs:
        if (gx - px) ** 2 + (gy - py) ** 2 < best_d2 - 1.0:
            rf_other = _road_frame(ctx, px, py)
            if rf_other is None or (gx - px) * rf_other["nx"] + (gy - py) * rf_other["ny"] <= min_rear:
                return False
    return True


def _place_garden_and_orchard(ctx: _FieldContext, bp: PlacedProp) -> None:
    """Group hedge sections behind the house along the street normal, then fruit trees beyond."""
    rf = _road_frame(ctx, bp.x, bp.y)
    if rf is None:
        return
    guards, pools = ctx.cfg["guards"], ctx.cfg["pools"]
    g_ext = tuple(map(float, ctx.cfg["decoration_extents"]["garden"]))
    t_ext = tuple(map(float, ctx.cfg["decoration_extents"]["tree_live"]))
    nx, ny = rf["nx"], rf["ny"]
    tx, ty = -ny, nx
    th = math.radians(bp.yaw_deg)
    ct, st = math.cos(th), math.sin(th)
    depth_half = HALF * (bp.extent_xy[0] * abs(ct * nx + st * ny) + bp.extent_xy[1] * abs(-st * nx + ct * ny))
    base_rear = max(float(guards["garden_min_dist_u"]), depth_half + float(guards["garden_extra_depth_u"]))
    max_rear = max(base_rear, float(guards["garden_max_dist_u"]))
    wall_step = float(guards["garden_wall_step_u"])
    step_u = float(guards["garden_row_step_u"])
    jit_u = float(guards["garden_row_jitter_u"])
    side_bias = 1.0 if float(ctx.rng.random()) >= HALF else -1.0
    n_bushes = int(ctx.recipe["bushes_per_bldg"])
    garden_mask = ctx.dress_blocked | ctx.bldg_occ | ctx.sob_occ | ctx.wall_bush_blocked
    for i in range(n_bushes):
        if ctx.ted_count + 1 > int(ctx.recipe["max_ted_props"]):
            break
        # Leave an open entrance on the opposite side while grouping hedges along rear/shared side.
        lat = side_bias * (i - HALF * max(0, n_bushes - 2)) * step_u + float(ctx.rng.uniform(-jit_u, jit_u))
        rear0 = min(max_rear, base_rear + float(ctx.rng.uniform(0.0, jit_u * 2.0)))
        yaw = round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1)
        for extra in (0.0, wall_step, 2.0 * wall_step):
            rear = min(max_rear + 2.0 * wall_step, rear0 + extra)
            gx, gy = round(bp.x + nx * rear + tx * lat, 1), round(bp.y + ny * rear + ty * lat, 1)
            if (ctx.inherited_strip_locked and _in_captured_strip(ctx, gy)) or not _in_nearest_bldg_rear(
                ctx, (gx, gy), bp, (nx, ny)
            ):
                continue
            if not _footprint_blocked(ctx, garden_mask, (gx, gy, yaw), g_ext):
                _add_prop(ctx, ("TED", "garden", pools["garden"]), (gx, gy, yaw), g_ext, (False, bp.village))
                break

    orch_min = max(float(guards["orchard_min_dist_u"]), base_rear + step_u * HALF)
    orch_max = max(float(guards["orchard_max_dist_u"]), orch_min + step_u)
    lat_max = float(guards["orchard_lateral_max_u"])
    for _ in range(int(ctx.recipe["trees_per_bldg"])):
        if ctx.ted_count + 1 > int(ctx.recipe["max_ted_props"]):
            break
        rear = float(ctx.rng.uniform(orch_min, orch_max))
        lat = float(ctx.rng.uniform(-lat_max, lat_max))
        ox, oy = round(bp.x + nx * rear + tx * lat, 1), round(bp.y + ny * rear + ty * lat, 1)
        if (ctx.inherited_strip_locked and _in_captured_strip(ctx, oy)) or not _in_nearest_bldg_rear(
            ctx, (ox, oy), bp, (nx, ny)
        ):
            continue
        yaw = round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1)
        if _footprint_blocked(ctx, garden_mask, (ox, oy, yaw), t_ext):
            continue
        _add_prop(ctx, ("TED", "tree_live", pools["tree_live"]), (ox, oy, yaw), t_ext, (False, bp.village))


def _place_farm_prop(ctx: _FieldContext, bp: PlacedProp, farm_added: int) -> int:
    guards, pools = ctx.cfg["guards"], ctx.cfg["pools"]
    sob_limit = int(ctx.recipe["max_sob_props"]) - int(guards["sob_reserve_farm"])
    if farm_added >= int(ctx.recipe["farm_props_target"]) or ctx.sob_count + 1 > sob_limit:
        return farm_added
    ftype = pools["farm_props"][farm_added % len(pools["farm_props"])]
    fext = tuple(map(float, ctx.cfg["destructible_extents"][ftype]))
    for try_k in range(int(guards["farm_tries"])):
        ang = float(ctx.rng.uniform(0.0, TWO_PI))
        rad_f = float(guards["farm_base_dist_u"]) + float(guards["farm_step_dist_u"]) * try_k
        fx, fy = round(bp.x + rad_f * math.cos(ang), 1), round(bp.y + rad_f * math.sin(ang), 1)
        if ctx.inherited_strip_locked and _in_captured_strip(ctx, fy):
            continue
        yaw = round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1)
        if not _footprint_blocked(ctx, ctx.dress_blocked | ctx.sob_occ, (fx, fy, yaw), fext) and _try_admit_sob(
            ctx, (fx, fy, yaw), fext
        ):
            _add_prop(ctx, ("SOB", "farm_prop", ftype), (fx, fy, yaw), fext, (False, bp.village))
            return farm_added + 1
    return farm_added


def _place_building_dressing(ctx: _FieldContext) -> None:
    buildings = [p for p in ctx.placed if p.category in BUILDING_CATEGORIES and not p.inherited]
    walls_added = farm_added = 0
    # Pass 1: place all ruin fragments and yard walls so every wall stamps into wall_bush_blocked first.
    for bp in buildings:
        _place_ruin_frags(ctx, bp)
        walls_added = _place_yard_walls(ctx, bp, walls_added)
    # Pass 2: place rear gardens, orchards, and farm props with guaranteed clearance from all buildings and walls.
    for bp in buildings:
        _place_garden_and_orchard(ctx, bp)
        farm_added = _place_farm_prop(ctx, bp, farm_added)


def _place_roadside_poles_and_trees(ctx: _FieldContext) -> None:
    guards, pools = ctx.cfg["guards"], ctx.cfg["pools"]
    pole_ext = tuple(map(float, ctx.cfg["decoration_extents"]["pole"]))
    pole_pts: list[tuple[float, float]] = []
    for road in ctx.roads:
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
            px, py = round(float(p1[0] - ty * off), 1), round(float(p1[1] + tx * off), 1)
            dist_f = abs(py - float(np.interp(px, ctx.fl_xs, ctx.fl_mid)))
            if (ctx.inherited_strip_locked and _in_captured_strip(ctx, py)) or dist_f < float(
                ctx.recipe["pole_front_skip_u"]
            ):
                continue
            yaw = round(math.degrees(math.atan2(ty, tx)), 1)
            if _footprint_blocked(ctx, ctx.dress_blocked, (px, py, yaw), pole_ext):
                continue
            if any(math.hypot(px - qx, py - qy) < float(guards["pole_min_gap_u"]) for qx, qy in pole_pts):
                continue
            if ctx.ted_count + 1 > int(ctx.recipe["max_ted_props"]):
                break
            _add_prop(ctx, ("TED", "pole", pools["pole"]), (px, py, yaw), pole_ext)
            pole_pts.append((px, py))
    _place_roadside_trees(ctx)


def _can_place_dead_tree(ctx: _FieldContext, px: float, py: float) -> bool:
    r, c = _clamped_rc(ctx.z.shape, px, py)
    if not bool(ctx.dead_tree_allowed[r, c]):
        return False
    bldg_clear = float(ctx.cfg["guards"]["dead_tree_bldg_clear_u"])
    return all(math.hypot(px - bx, py - by) >= bldg_clear for bx, by, _ in ctx.placed_bldgs)


def _place_roadside_trees(ctx: _FieldContext) -> None:
    if not ctx.roads:
        return
    guards, pools = ctx.cfg["guards"], ctx.cfg["pools"]
    pts = np.vstack([r["pts"] for r in ctx.roads])
    tangs = np.vstack([r["tangs"] for r in ctx.roads])
    widths = np.concatenate([r["widths"] for r in ctx.roads])
    t_ext = tuple(map(float, ctx.cfg["decoration_extents"]["tree_live"]))
    tree_mask = ctx.dress_blocked | ctx.bldg_occ | ctx.sob_occ
    target = int(ctx.recipe["roadside_trees_target"])
    rt_added = 0
    for _ in range(target * int(guards["farm_tries"])):
        if rt_added >= target or ctx.ted_count + 1 > int(ctx.recipe["max_ted_props"]):
            break
        r_idx = int(ctx.rng.integers(0, len(pts)))
        rx, ry = float(pts[r_idx, 0]), float(pts[r_idx, 1])
        tx, ty = float(tangs[r_idx, 0]), float(tangs[r_idx, 1])
        side_s = 1.0 if rt_added % 2 == 0 else -1.0
        off = float(widths[r_idx]) * HALF + float(
            ctx.rng.uniform(float(guards["roadside_tree_min_off_u"]), float(guards["roadside_tree_max_off_u"]))
        )
        px, py = round(rx + side_s * (-ty) * off, 1), round(ry + side_s * tx * off, 1)
        yaw = round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1)
        if (ctx.inherited_strip_locked and _in_captured_strip(ctx, py)) or _footprint_blocked(
            ctx, tree_mask, (px, py, yaw), t_ext
        ):
            continue
        dead = _can_place_dead_tree(ctx, px, py) and float(ctx.rng.random()) < float(
            ctx.recipe["dead_tree_share"][_zone_of(ctx, px, py)]
        )
        ttype = pools["tree_dead"] if dead else pools["tree_live"]
        _add_prop(ctx, ("TED", "tree_dead" if dead else "tree_live", ttype), (px, py, yaw), t_ext)
        rt_added += 1


def _place_wrecks_and_camps(ctx: _FieldContext) -> None:
    guards, pools = ctx.cfg["guards"], ctx.cfg["pools"]
    (pw, plo), (pe, phi) = ctx.layout["grid"]["playable_bounds_xy"]
    w_ext = tuple(map(float, ctx.cfg["decoration_extents"]["wreck"]))
    w_margin = float(guards["wreck_edge_margin_u"])
    w_target = int(ctx.recipe["wrecks_target"])
    wrecks_added = 0
    if pe - pw > 2.0 * w_margin and phi - plo > 2.0 * w_margin:
        for _ in range(w_target * 2 * int(guards["farm_tries"])):
            if wrecks_added >= w_target or ctx.ted_count + 1 > int(ctx.recipe["max_ted_props"]):
                break
            wx = round(float(ctx.rng.uniform(pw + w_margin, pe - w_margin)), 1)
            wy = round(
                float(np.interp(wx, ctx.fl_xs, ctx.fl_mid))
                + float(ctx.rng.normal(0.0, float(guards["wreck_front_sigma_u"]))),
                1,
            )
            if not (plo + w_margin <= wy <= phi - w_margin) or (
                ctx.inherited_strip_locked and _in_captured_strip(ctx, wy)
            ):
                continue
            yaw = round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1)
            if _footprint_blocked(ctx, ctx.dress_blocked, (wx, wy, yaw), w_ext):
                continue
            wtype = pools["wrecks"][wrecks_added % len(pools["wrecks"])]
            _add_prop(ctx, ("TED", "wreck", wtype), (wx, wy, yaw), w_ext)
            wrecks_added += 1
    _place_camps(ctx)


def _place_camps(ctx: _FieldContext) -> None:
    guards, pools = ctx.cfg["guards"], ctx.cfg["pools"]
    target = int(ctx.recipe["camp_props_target"])
    camp_added = 0
    per_hq = max(1, target // max(1, len(ctx.hqs)))
    for hx, hy, _ in ctx.hqs:
        hq_added = 0
        for _ in range(per_hq * int(guards["farm_tries"])):
            if camp_added >= target or hq_added >= per_hq or ctx.sob_count + 1 > int(ctx.recipe["max_sob_props"]):
                break
            ang = float(ctx.rng.uniform(0.0, TWO_PI))
            rad = float(ctx.rng.uniform(float(guards["hq_camp_min_radius_u"]), float(guards["hq_camp_max_radius_u"])))
            cx, cy_p = round(hx + rad * math.cos(ang), 1), round(hy + rad * math.sin(ang), 1)
            if ctx.inherited_strip_locked and _in_captured_strip(ctx, cy_p):
                continue
            ctype = pools["camp_rear"][camp_added % len(pools["camp_rear"])]
            cext = tuple(map(float, ctx.cfg["destructible_extents"][ctype]))
            yaw = round(float(ctx.rng.uniform(0.0, FULL_CIRCLE_DEG)), 1)
            if _footprint_blocked(ctx, ctx.dress_blocked | ctx.sob_occ, (cx, cy_p, yaw), cext) or not _try_admit_sob(
                ctx, (cx, cy_p, yaw), cext
            ):
                continue
            _add_prop(ctx, ("SOB", "camp", ctype), (cx, cy_p, yaw), cext)
            camp_added += 1
            hq_added += 1


def _rot_rect_poly(cx: float, cy: float, half_w: float, half_h: float, yaw_deg: float) -> list[tuple[float, float]]:
    th = math.radians(-yaw_deg)
    ct, st = math.cos(th), math.sin(th)
    return [
        (cx + dx * ct - dy * st, cy + dx * st + dy * ct)
        for dx, dy in ((-half_w, -half_h), (half_w, -half_h), (half_w, half_h), (-half_w, half_h))
    ]


def render_natural_png(
    terrain: ted.Terrain,
    mov: np.ndarray,
    roads: list[dict[str, Any]],
    placed: list[PlacedProp],
    meta: tuple[dict[str, Any], str, dict[str, Any], Path],
) -> Path:
    """Write a natural-colour top-down aerial picture with no technical labels."""
    layout, tier, cfg, out_png = meta
    rcfg = cfg["render"]
    scale = int(rcfg["scale"])
    h, w = terrain.shape
    z = terrain.heights[ted.BASE].astype(float) * ted.STEP

    gy, gx = np.gradient(z, cpd.CELL_SIZE)
    shade = np.clip(0.84 + 0.34 * (-gx * 0.7 + gy * 0.7) / (np.hypot(gx, gy) + 0.25), 0.50, 1.12)
    tint = np.array(rcfg["ground_tint"][tier], dtype=float)
    ted_rgb = terrain.bgra[..., :3][:, :, ::-1].astype(float) / float(RGB_MAX)
    img_arr = np.clip(tint[None, None, :] * (0.45 + 0.55 * ted_rgb) * shade[:, :, None], 0, RGB_MAX)

    play = (mov & cpd.OUTSIDE) == 0
    woods = ((mov & (cpd.MOVEMENT | cpd.BRUSH)) != 0) & play
    water = ((mov & cpd.PIT) != 0) & play
    img_arr[woods] = img_arr[woods] * 0.42 + np.array(rcfg["woods_rgb"], dtype=float) * 0.58
    img_arr[water] = img_arr[water] * 0.25 + np.array(rcfg["water_rgb"], dtype=float) * 0.75

    (pw, plo), (pe, phi) = layout["grid"]["playable_bounds_xy"]
    r0, c0 = _clamped_rc((h, w), pw, plo)
    r1, c1 = _clamped_rc((h, w), pe, phi)
    crop = img_arr[r0 : r1 + 1, c0 : c1 + 1][::-1].astype(np.uint8)
    image = Image.fromarray(crop, mode="RGB").resize(
        (crop.shape[1] * scale, crop.shape[0] * scale), Image.Resampling.BILINEAR
    )
    draw = ImageDraw.Draw(image)
    out_w, out_h = image.size

    def to_px(x: float, y: float) -> tuple[float, float]:
        return (x - pw) / max(1.0, pe - pw) * (out_w - 1), (phi - y) / max(1.0, phi - plo) * (out_h - 1)

    u_per_px = (pe - pw) / max(1.0, out_w - 1)
    for road in roads:
        col = tuple(rcfg["road_gravel_rgb"] if road["kind"] == "gravel" else rcfg["road_track_rgb"])
        pts = [to_px(float(x), float(y)) for x, y in road["pts"]]
        if len(pts) >= COORD_AXES:
            draw.line(pts, fill=col, width=max(2, round(float(np.median(road["widths"])) / u_per_px)), joint="curve")
    _draw_existing_and_placed(draw, terrain, placed, to_px, (u_per_px, rcfg))
    image.save(out_png)
    os.chmod(out_png, FILE_MODE)
    return out_png


def _draw_existing_and_placed(
    draw: ImageDraw.ImageDraw,
    terrain: ted.Terrain,
    placed: list[PlacedProp],
    to_px: Any,
    style: tuple[float, dict[str, Any]],
) -> None:
    u_per_px, rcfg = style
    rad_tree = max(2.0, 55.0 / u_per_px)
    for _, (tx, ty, _), item, _ in scene._props(terrain):
        kind = _name(fields(scene._child(item, scenery.HEADER))[3])
        if not _is_tree_prop(kind):
            continue
        u, v = to_px(tx, ty)
        col = tuple(rcfg["tree_dead_rgb" if "DEAD" in kind.upper() else "tree_live_rgb"])
        draw.ellipse((u - rad_tree, v - rad_tree, u + rad_tree, v + rad_tree), fill=col)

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
            hw, hh = max(1.5, prop.extent_xy[0] * HALF / u_per_px), max(1.5, prop.extent_xy[1] * HALF / u_per_px)
            if cat in BUILDING_CATEGORIES:
                outline = tuple(rcfg["building_intact_outline_rgb" if "intact" in cat else "building_ruin_outline_rgb"])
                draw.polygon(_rot_rect_poly(u + 1.5, v + 1.5, hw, hh, prop.yaw_deg), fill=shadow)
                draw.polygon(
                    _rot_rect_poly(u, v, hw, hh, prop.yaw_deg), fill=tuple(rcfg[f"{cat}_rgb"]), outline=outline
                )
            elif cat in ("tree_live", "tree_dead", "garden"):
                rad = max(2.0, hw * 1.15)
                draw.ellipse((u - rad, v - rad, u + rad, v + rad), fill=tuple(rcfg[f"{cat}_rgb"]))
            else:
                draw.polygon(
                    _rot_rect_poly(u, v, max(1.2, hw), max(1.2, hh), prop.yaw_deg), fill=tuple(rcfg[f"{cat}_rgb"])
                )


def _build_guard_masks(
    layout: dict[str, Any],
    shape: tuple[int, int],
    layers: tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray],
    cfg: dict[str, Any],
) -> dict[str, np.ndarray]:
    h, w = shape
    outside, reserve, woods_water, road_surface = layers
    guards = cfg["guards"]
    xs_grid = (np.arange(w)[None, :] - (w - 1) * HALF) * cpd.CELL_SIZE
    ys_grid = (np.arange(h)[:, None] - (h - 1) * HALF) * cpd.CELL_SIZE

    bldg_blocked = outside | reserve | road_surface | street.dilate(woods_water, int(guards["woods_buffer_cells"]))
    fl = np.asarray(layout["front_lines"], dtype=float)
    setback = float(guards["front_trench_setback_u"])
    south_row = np.interp(xs_grid[0], fl[:, 0], fl[:, 1])[None, :]
    north_row = np.interp(xs_grid[0], fl[:, 0], fl[:, 2])[None, :]
    front_setback = (np.abs(ys_grid - south_row) <= setback) | (np.abs(ys_grid - north_row) <= setback)
    bldg_blocked |= front_setback

    fb_mask = np.zeros((h, w), dtype=bool)
    fb_hx, fb_hy = float(guards["firing_bank_half_x_u"]), float(guards["firing_bank_half_y_u"])
    for fb_xy in layout.get("firing_banks", {}).values():
        fb_mask |= (np.abs(xs_grid - float(fb_xy[0])) <= fb_hx) & (np.abs(ys_grid - float(fb_xy[1])) <= fb_hy)
    bldg_blocked |= fb_mask

    hq_pad2 = float(guards["hq_building_pad_u"]) ** 2
    hq_sock_hw = float(guards["hq_socket_half_width_u"])
    flag_pad2 = float(guards["flag_inner_pad_u"]) ** 2
    ent_pad2 = float(guards["entrance_pad_u"]) ** 2
    dress_flag2 = float(guards["flag_dress_pad_u"]) ** 2
    dress_blocked = outside | reserve | road_surface | woods_water | fb_mask

    for hq in layout["hqs"].values():
        hx, hy = float(hq["xy"][0]), float(hq["xy"][1])
        d2 = (xs_grid - hx) ** 2 + (ys_grid - hy) ** 2
        socket_band = (d2 <= (float(guards["hq_camp_max_radius_u"]) + cpd.CELL_SIZE) ** 2) & (
            np.abs(ys_grid - hy) < hq_sock_hw + cpd.CELL_SIZE
        )
        bldg_blocked |= (d2 <= hq_pad2) | socket_band
        dress_blocked |= (d2 <= (float(guards["hq_camp_min_radius_u"]) + cpd.CELL_SIZE) ** 2) | socket_band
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


def _extract_sites(layout: dict[str, Any], shape: tuple[int, int]) -> dict[str, Any]:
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
        "hqs_rc": [_clamped_rc(shape, hx, hy) for hx, hy, _ in hqs],
        "flags_rc": [_clamped_rc(shape, fx, fy) for fx, fy, _, _ in flags],
        "gates_rc": [_clamped_rc(shape, ex, ey) for ex, ey, _ in entrances],
    }


def _extract_existing_sob(
    sob_obj: sob.Objects, cfg: dict[str, Any]
) -> tuple[
    list[tuple[float, float, float, tuple[float, float]]], list[tuple[float, float, float, tuple[float, float]]]
]:
    """Collect pre-existing non-marker SOB props (with real facing yaw) and wire obstacles."""
    ext_ci = {k.upper(): (float(v[0]), float(v[1])) for k, v in cfg["destructible_extents"].items()}
    def_ext = tuple(map(float, cfg["guards"]["existing_prop_default_extent_u"]))
    non_markers: list[tuple[float, float, float, tuple[float, float]]] = []
    wires: list[tuple[float, float, float, tuple[float, float]]] = []
    skip_types = frozenset({"SPAWNER", "REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT"})
    for rec in sob_obj.destructibles():
        otype = str(rec["type"])
        if otype in skip_types or otype.startswith(("MARKER_", "CAPTURE_POINT_")):
            continue
        ext = ext_ci.get(otype.upper(), def_ext)
        item = (float(rec["x"]), float(rec["y"]), float(rec["yaw_deg"]), ext)
        non_markers.append(item)
        if "WIRE" in otype.upper():
            wires.append(item)
    return non_markers, wires


def _wire_check(ctx: _FieldContext, final_sob_occ: np.ndarray) -> bool:
    """Verify zero overlaps with pre-existing wire and an open opening front-line wire apron."""
    guards = ctx.cfg["guards"]
    wire_pad = float(guards["wire_clear_pad_u"])
    if ctx.existing_wire:
        wire_mask = np.zeros(ctx.z.shape, dtype=bool)
        for wx, wy, wyaw, wext in ctx.existing_wire:
            _stamp_obb(wire_mask, (wx, wy, wyaw), wext, wire_pad)
        if any(_obb_hits_mask(wire_mask, (p.x, p.y, p.yaw_deg), p.extent_xy, 0.0) for p in ctx.placed):
            return False
    h, w = ctx.z.shape
    xs_grid = (np.arange(w)[None, :] - (w - 1) * HALF) * cpd.CELL_SIZE
    ys_grid = (np.arange(h)[:, None] - (h - 1) * HALF) * cpd.CELL_SIZE
    south_row = np.interp(xs_grid[0], ctx.fl_xs, ctx.fl_south)[None, :]
    north_row = np.interp(xs_grid[0], ctx.fl_xs, ctx.fl_north)[None, :]
    s_min = float(guards["front_trench_setback_u"])
    s_max = float(guards["wire_apron_max_u"])
    apron = (
        (
            ((ys_grid > south_row + s_min) & (ys_grid <= south_row + s_max))
            | ((ys_grid < north_row - s_min) & (ys_grid >= north_row - s_max))
        )
        & ctx.play_free
        & ~ctx.reserve
    )
    total = int(apron.sum())
    if total == 0:
        return True
    open_share = float((apron & ~final_sob_occ).sum()) / float(total)
    return open_share >= float(guards["wire_apron_min_open_share"])


def _road_station_arrays(roads: list[dict[str, Any]]) -> tuple[list[np.ndarray], list[int]]:
    stations: list[np.ndarray] = []
    offsets: list[int] = []
    offset = 0
    for road in roads:
        pts = road["pts"]
        offsets.append(offset)
        offset += len(pts)
        if len(pts) > 1:
            stations.append(np.concatenate(([0.0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1)))))
        else:
            stations.append(np.zeros(len(pts), dtype=float))
    return stations, offsets


def _stamp_existing_and_rivers(
    layers: tuple[ted.Terrain, cpd.Passability, sob.Objects],
    masks: dict[str, np.ndarray],
    sites_xy: list[tuple[float, float]],
    cfg: dict[str, Any],
) -> tuple[np.ndarray, int, list[tuple[float, float, float, tuple[float, float]]], dict[str, Any]]:
    terrain, pass_obj, sob_obj = layers
    existing_sob, existing_wire = _extract_existing_sob(sob_obj, cfg)
    sob_occ = np.zeros(terrain.shape, dtype=bool)
    wire_pad = float(cfg["guards"]["wire_clear_pad_u"])
    for ex, ey, eyaw, eext in existing_sob:
        _stamp_obb(sob_occ, (ex, ey, eyaw), eext, 0.0)
        _stamp_obb(masks["bldg_blocked"], (ex, ey, eyaw), eext, wire_pad)
        _stamp_obb(masks["dress_blocked"], (ex, ey, eyaw), eext, wire_pad)
    baseline_river = defence.river_crossings(terrain, pass_obj, sites_xy, sob_occ if existing_sob else None)
    if baseline_river["has_full_width_river"] and baseline_river["crossing_mask"].any():
        cross_guard = street.dilate(baseline_river["crossing_mask"], int(cfg["guards"]["river_crossing_pad_cells"]))
        masks["bldg_blocked"] |= cross_guard
        masks["dress_blocked"] |= cross_guard
    return sob_occ, len(existing_sob), existing_wire, baseline_river


def _build_dead_tree_mask(
    terrain: ted.Terrain,
    mov: np.ndarray,
    front_lines: np.ndarray,
    cfg: dict[str, Any],
) -> np.ndarray:
    """Allow dead birch trunks only along woods edges or cratered front-zone ground."""
    h, w = terrain.shape
    guards = cfg["guards"]
    play_mask = (mov & cpd.OUTSIDE) == 0
    water = ((mov & cpd.PIT) != 0) & play_mask
    woods_only = ((mov & (cpd.MOVEMENT | cpd.BRUSH)) != 0) & play_mask
    wood_kws = tuple(k.lower() for k in guards["woods_material_keywords"])
    crater_kws = tuple(k.lower() for k in guards["shelled_material_keywords"])
    pal = terrain.palette
    wood_ids = [i for i, mat in enumerate(pal) if any(kw in mat.diffuse.lower() for kw in wood_kws)]
    crater_ids = [i for i, mat in enumerate(pal) if any(kw in mat.diffuse.lower() for kw in crater_kws)]
    woods_mat = np.isin(terrain.material, wood_ids) & play_mask if wood_ids else np.zeros((h, w), dtype=bool)
    crater_mat = np.isin(terrain.material, crater_ids) & play_mask if crater_ids else np.zeros((h, w), dtype=bool)
    woods_edge = street.dilate(woods_only | woods_mat, int(guards["dead_tree_woods_pad_cells"])) & play_mask & ~water
    xs_grid = (np.arange(w)[None, :] - (w - 1) * HALF) * cpd.CELL_SIZE
    ys_grid = (np.arange(h)[:, None] - (h - 1) * HALF) * cpd.CELL_SIZE
    fl_mid = HALF * (front_lines[:, 1] + front_lines[:, 2])
    front_zone = np.abs(ys_grid - np.interp(xs_grid[0], front_lines[:, 0], fl_mid)[None, :]) <= float(
        guards["zone_front_max_u"]
    )
    shelled = street.dilate(crater_mat, int(guards["dead_tree_crater_pad_cells"])) & front_zone & play_mask & ~water
    return woods_edge | shelled


def _build_context(
    inputs: DetailInputs, cfg: dict[str, Any]
) -> tuple[_FieldContext, dict[str, Any], bytes, bytes, bytes, str]:
    require(inputs.tier in cfg["tiers"], f"unknown scenery tier: {inputs.tier}")
    layout = json.loads(inputs.layout_path.read_text(encoding="utf-8"))
    leaf = str(layout["leaf"])
    ted_path = inputs.source_dir / f"{leaf}.ted"
    cpd_path = inputs.source_dir / f"{leaf}_SHARED.cpd"
    sob_path = inputs.source_dir / f"{leaf}_SHARED.sob"
    for fpath in (ted_path, sob_path, cpd_path):
        require(fpath.is_file(), f"missing source file: {fpath}")
    ted_bytes = ted_path.read_bytes()
    cpd_bytes = cpd_path.read_bytes()
    sob_bytes = sob_path.read_bytes()
    source_actual = {
        f"{leaf}.ted": sha256(ted_bytes).hexdigest(),
        f"{leaf}_SHARED.sob": sha256(sob_bytes).hexdigest(),
        f"{leaf}_SHARED.cpd": sha256(cpd_bytes).hexdigest(),
    }
    source_pin_path, expected_source_sha256 = verify_source_hashes(leaf, source_actual, inputs.pins_root)
    terrain = ted.Terrain(ted_bytes)
    pass_obj = cpd.Passability(cpd_bytes)
    sob_obj = sob.Objects(sob_path, sob_bytes)
    require(pass_obj.movement.T.shape == terrain.shape, "CPD/TED shape mismatch")

    h, w = terrain.shape
    z = terrain.heights[ted.BASE].astype(float) * ted.STEP
    mov = pass_obj.movement.T
    reserve = pass_obj.primary[:, :, cpd.RESERVE_LANE].T != 0
    outside = (mov & cpd.OUTSIDE) != 0
    play_mask = ~outside
    woods_water = ((mov & (cpd.MOVEMENT | cpd.BRUSH | cpd.PIT)) != 0) & play_mask
    play_free = (mov == 0) & play_mask
    roads, roadside, _ = street.ted_roads(
        terrain, float(cfg["road_sample_step_u"]), float(cfg["guards"]["road_extra_clear_u"])
    )
    road_segs = street.road_segments(roads)
    gravel_segs = street.road_segments([r for r in roads if r["kind"] == "gravel"])
    track_segs = street.road_segments([r for r in roads if r["kind"] != "gravel"])
    road_stations, road_sample_offsets = _road_station_arrays(roads)

    masks = _build_guard_masks(layout, (h, w), (outside, reserve, woods_water, np.zeros((h, w), dtype=bool)), cfg)
    sites = _extract_sites(layout, (h, w))
    sites_xy = [(hx, hy) for hx, hy, _ in sites["hqs"]] + [(fx, fy) for fx, fy, _, _ in sites["flags"]]
    sob_occ, existing_sob_n, existing_wire, baseline_river = _stamp_existing_and_rivers(
        (terrain, pass_obj, sob_obj), masks, sites_xy, cfg
    )

    fl = np.asarray(layout["front_lines"], dtype=float)
    depth = int(layout["depth"])
    attack_dir = str(layout.get("attack_direction", "north"))
    require(attack_dir in ("north", "south"), f"invalid attack_direction: {attack_dir}")
    shift = layout.get("shift") or {}
    if depth > 0:
        require(shift.get("captured_seam_y") is not None, "Depth >= 1 requires explicit shift.captured_seam_y")
    seam_val = float(shift["captured_seam_y"]) if shift.get("captured_seam_y") is not None else None

    existing_nodes = [item for _, _, item, _ in scene._props(terrain)]
    existing_trees = sum(
        1 for item in existing_nodes if _is_tree_prop(_name(fields(scene._child(item, scenery.HEADER))[3]))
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
        pass_obj=pass_obj,
        z=z,
        mov=mov,
        play_free=play_free,
        reserve=reserve,
        roads=roads,
        roadside=roadside,
        road_segs=road_segs,
        gravel_segs=gravel_segs,
        track_segs=track_segs,
        road_stations=road_stations,
        road_sample_offsets=road_sample_offsets,
        bldg_blocked=masks["bldg_blocked"],
        dress_blocked=masks["dress_blocked"],
        front_setback=masks["front_setback"],
        dead_tree_allowed=_build_dead_tree_mask(terrain, mov, fl, cfg),
        wall_bush_blocked=np.zeros((h, w), dtype=bool),
        hqs=sites["hqs"],
        flags=sites["flags"],
        entrances=sites["entrances"],
        hqs_rc=sites["hqs_rc"],
        flags_rc=sites["flags_rc"],
        gates_rc=sites["gates_rc"],
        fl_xs=fl[:, 0],
        fl_south=fl[:, 1],
        fl_north=fl[:, 2],
        fl_mid=HALF * (fl[:, 1] + fl[:, 2]),
        seam_y=seam_val,
        south_advance=attack_dir == "south",
        inherited_strip_locked=inputs.prior_dir is not None and seam_val is not None,
        existing_ted_props=len(existing_nodes),
        existing_trees=existing_trees,
        existing_sob_props=existing_sob_n,
        existing_wire=existing_wire,
        existing_sob_occ=sob_occ.copy(),
        source_pins_path=_relative_pin_path(source_pin_path, inputs.pins_root),
        expected_source_sha256=expected_source_sha256,
        baseline_river=baseline_river,
        baseline_foot_pairs=frozenset(),
        baseline_tank_pairs=frozenset(),
        baseline_paired_failures=frozenset(),
        sob_occ=sob_occ,
        bldg_occ=np.zeros((h, w), dtype=bool),
        rng=np.random.default_rng(seed),
        placed=[],
        placed_bldgs=[],
        flag_ring_counts=Counter(),
        sob_count=existing_sob_n,
        ted_count=len(existing_nodes),
    )
    return ctx, layout, cpd_bytes, sob_bytes, ted_bytes, leaf


def _check_digging(ctx: _FieldContext, dig_props: list[PlacedProp], cpd_unchanged: bool) -> dict[str, bool]:
    guards = ctx.cfg["guards"]
    fb_hx, fb_hy = float(guards["firing_bank_half_x_u"]), float(guards["firing_bank_half_y_u"])
    front_ok = all(not _obb_hits_mask(ctx.front_setback, (p.x, p.y, p.yaw_deg), p.extent_xy, 0.0) for p in dig_props)
    fresh = [p for p in ctx.placed if not p.inherited]
    banks_ok = all(
        not (abs(p.x - float(fb_xy[0])) <= fb_hx and abs(p.y - float(fb_xy[1])) <= fb_hy)
        for fb_xy in ctx.layout.get("firing_banks", {}).values()
        for p in fresh
    )
    sock_hw = float(guards["hq_socket_half_width_u"])
    camp_min = float(guards["hq_camp_min_radius_u"])
    camp_max = float(guards["hq_camp_max_radius_u"])
    hq_socket_ok = all(
        math.hypot(p.x - hx, p.y - hy) >= camp_min
        and (abs(p.y - hy) >= sock_hw or math.hypot(p.x - hx, p.y - hy) > camp_max)
        for p in fresh
        for hx, hy, _ in ctx.hqs
    )
    known_dest = set(ctx.cfg["destructible_extents"])
    return {
        "front_trench_setback_ok": front_ok,
        "firing_banks_clear_ok": banks_ok,
        "hq_socket_axis_clear_ok": hq_socket_ok,
        "cpd_untouched_ok": cpd_unchanged,
        "destructible_types_ok": all(p.prop_type in known_dest for p in ctx.placed if p.layer == "SOB"),
    }


def _evaluate_checks(
    ctx: _FieldContext, baseline_routes: dict[str, Any], cpd_unchanged: bool
) -> tuple[dict[str, Any], dict[str, Any]]:
    guards = ctx.cfg["guards"]
    final_sob_occ = ctx.existing_sob_occ.copy()
    for p in ctx.placed:
        if p.layer == "SOB":
            _stamp_obb(final_sob_occ, (p.x, p.y, p.yaw_deg), p.extent_xy, 0.0)
    final_routes = street.check_routes(
        ctx.play_free, ctx.reserve, final_sob_occ, ctx.hqs_rc + ctx.flags_rc, ctx.gates_rc
    )

    sites_xy = [(hx, hy) for hx, hy, _ in ctx.hqs] + [(fx, fy) for fx, fy, _, _ in ctx.flags]
    final_river = defence.river_crossings(ctx.terrain, ctx.pass_obj, sites_xy, final_sob_occ)
    river_ok = not ctx.baseline_river["has_full_width_river"] or (
        final_river["crossings"] >= ctx.baseline_river["crossings"]
        and final_river["tank_crossings"] >= ctx.baseline_river["tank_crossings"]
    )
    wire_ok = _wire_check(ctx, final_sob_occ)

    bldgs = [p for p in ctx.placed if p.category in BUILDING_CATEGORIES]
    fresh_non_ch = [p for p in bldgs if not p.inherited and p.category not in CHURCH_CATEGORIES]
    fresh_ch = [p for p in bldgs if not p.inherited and p.category in CHURCH_CATEGORIES]
    dig_props = [p for p in ctx.placed if p.category in DIG_GUARD_CATEGORIES and not p.inherited]
    tol = float(guards["pad_tolerance_u"])
    min_flag_d = min((min(math.hypot(p.x - fx, p.y - fy) for fx, fy, _, _ in ctx.flags) for p in bldgs), default=None)
    min_hq_d = min((min(math.hypot(p.x - hx, p.y - hy) for hx, hy, _ in ctx.hqs) for p in bldgs), default=None)
    min_ent_d = min(
        (min(math.hypot(p.x - ex, p.y - ey) for ex, ey, _ in ctx.entrances) for p in ctx.placed if not p.inherited),
        default=None,
    )
    max_bldg_dev = max((_foundation_dev(ctx.z, (p.x, p.y, p.yaw_deg), p.extent_xy) for p in fresh_non_ch), default=0.0)
    max_ch_dev = max((_foundation_dev(ctx.z, (p.x, p.y, p.yaw_deg), p.extent_xy) for p in fresh_ch), default=0.0)
    gravel_hits = sum(
        1 for p in ctx.placed if street.obb_hits_roads(ctx.gravel_segs, (p.x, p.y, p.yaw_deg), p.extent_xy, 0.0)
    )
    track_hits = sum(
        1 for p in ctx.placed if street.obb_hits_roads(ctx.track_segs, (p.x, p.y, p.yaw_deg), p.extent_xy, 0.0)
    )
    road_hits = gravel_hits + track_hits

    layer_counts = Counter(p.layer for p in ctx.placed)
    total_ted = ctx.existing_ted_props + layer_counts["TED"]
    total_sob = ctx.existing_sob_props + layer_counts["SOB"]
    max_slope = float(guards["max_foundation_dev_u"])
    dig_checks = _check_digging(ctx, dig_props, cpd_unchanged)
    flag_pad_ok = min_flag_d is None or min_flag_d >= float(guards["flag_inner_pad_u"]) - tol
    hq_pad_ok = min_hq_d is None or min_hq_d >= float(guards["hq_building_pad_u"]) - tol
    routes_preserved_ok = _routes_preserved(ctx, final_routes)
    fresh_dead = [p for p in ctx.placed if p.category == "tree_dead" and not p.inherited]
    bldg_clear = float(guards["dead_tree_bldg_clear_u"]) - tol
    dead_trees_ok = all(
        p.village == ""
        and bool(ctx.dead_tree_allowed[_clamped_rc(ctx.z.shape, p.x, p.y)])
        and all(math.hypot(p.x - bx, p.y - by) >= bldg_clear for bx, by, _ in ctx.placed_bldgs)
        for p in fresh_dead
    )
    camp_max = float(guards["hq_camp_max_radius_u"]) + tol
    no_open_meadow_camp_ok = all(
        any(math.hypot(p.x - hx, p.y - hy) <= camp_max for hx, hy, _ in ctx.hqs)
        for p in ctx.placed
        if p.category == "camp" and not p.inherited
    )
    bush_wall_gap_ok = all(
        not _obb_hits_mask(ctx.wall_bush_blocked, (p.x, p.y, p.yaw_deg), p.extent_xy, 0.0)
        for p in ctx.placed
        if p.category == "garden" and not p.inherited
    )
    checks = {
        "baseline_routes_pass": baseline_routes["all_pass"],
        "final_routes_pass": final_routes["all_pass"],
        "routes_preserved_ok": routes_preserved_ok,
        "foot_5cell_connected": final_routes["foot_5cell_connected"],
        "tank_11cell_connected": final_routes["tank_11cell_connected"],
        "paired_approaches_ok": final_routes["paired_approaches_ok"],
        "zero_road_overlaps": road_hits == 0,
        "roads_clear_ok": gravel_hits == 0,
        "tracks_clear_ok": track_hits == 0,
        "flag_inner_pad_ok": flag_pad_ok,
        "hq_pad_ok": hq_pad_ok,
        "entrances_clear_ok": min_ent_d is None or min_ent_d >= float(guards["entrance_pad_u"]) - tol,
        "foundation_slope_ok": max_bldg_dev <= max_slope
        and max_ch_dev <= max_slope + float(guards["church_slope_bonus_u"]),
        "ted_under_cap": total_ted <= int(ctx.recipe["max_ted_props"]),
        "sob_under_cap": total_sob <= int(ctx.recipe["max_sob_props"]),
        "river_crossings_ok": river_ok,
        "wire_ok": wire_ok,
        "dead_trees_in_woods_or_shelled_ok": dead_trees_ok,
        "no_open_meadow_camp_ok": no_open_meadow_camp_ok,
        "bush_wall_gap_ok": bush_wall_gap_ok,
        **dig_checks,
        "trenches_ok": dig_checks["front_trench_setback_ok"]
        and dig_checks["firing_banks_clear_ok"]
        and dig_checks["hq_socket_axis_clear_ok"],
        "flags_ok": flag_pad_ok and routes_preserved_ok,
        "hq_ok": hq_pad_ok and dig_checks["hq_socket_axis_clear_ok"],
        "tanks_can_pass_ok": final_routes["tank_11cell_connected"] and routes_preserved_ok,
    }
    # all_passed requires every detailing invariant to hold without baseline route regression;
    # pre-existing terrain pinches remain reported via baseline_routes_pass and connectivity keys.
    baseline_keys = (
        "baseline_routes_pass",
        "final_routes_pass",
        "foot_5cell_connected",
        "tank_11cell_connected",
        "paired_approaches_ok",
        "tanks_can_pass_ok",
    )
    non_baseline = {k: v for k, v in checks.items() if k not in baseline_keys}
    checks["all_passed"] = all(non_baseline.values()) and (not baseline_routes["all_pass"] or final_routes["all_pass"])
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
        "max_foundation_dev_u": round(max(max_bldg_dev, max_ch_dev), 2),
        "max_non_church_dev_u": round(max_bldg_dev, 2),
        "max_church_dev_u": round(max_ch_dev, 2),
        "road_overlaps": road_hits,
        "gravel_overlaps": gravel_hits,
        "track_overlaps": track_hits,
        "river_crossings_before": ctx.baseline_river["crossings"]
        if ctx.baseline_river["has_full_width_river"]
        else None,
        "river_crossings_after": final_river["crossings"] if ctx.baseline_river["has_full_width_river"] else None,
    }
    return checks, metrics


def _write_private_bytes(path: Path, data: bytes) -> None:
    path.write_bytes(data)
    os.chmod(path, FILE_MODE)


def _write_private_text(path: Path, content: str) -> None:
    path.write_text(content, encoding="utf-8")
    os.chmod(path, FILE_MODE)


def _copy_untouched_files(source_dir: Path, out_dir: Path, leaf: str) -> dict[str, str]:
    digests: dict[str, str] = {}
    for suffix in ("_SHARED.cpd", "_CTRL.sob", ".tga"):
        src = source_dir / f"{leaf}{suffix}"
        if src.is_file():
            data = src.read_bytes()
            _write_private_bytes(out_dir / src.name, data)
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
    _write_private_text(out_dir / f"{leaf}_editor_todo.md", "\n".join(md))
    return steps


def _check_separate_output(out_dir: Path, input_dir: Path, label_name: str) -> None:
    src = input_dir.resolve()
    dst = out_dir.resolve()
    require(dst != src and src not in dst.parents, f"out_dir must be separate from {label_name}")


def detail_map(inputs: DetailInputs, out_dir: Path) -> dict[str, Any]:
    """Detail one finished map read-only and write a verified private copy to out_dir."""
    t0 = time.perf_counter()
    _check_separate_output(out_dir, inputs.source_dir, "source_dir")
    if inputs.prior_dir is not None:
        _check_separate_output(out_dir, inputs.prior_dir, "prior_dir")

    cfg = load_config(inputs.config_path)
    ctx, layout, cpd_bytes, sob_bytes, ted_bytes, leaf = _build_context(inputs, cfg)
    prior_pin_info = (
        _verify_prior_dir_pins(inputs.prior_dir, inputs.pins_root, layout.get("previous_map"))
        if inputs.prior_dir is not None
        else None
    )
    baseline_routes = street.check_routes(
        ctx.play_free, ctx.reserve, ctx.sob_occ, ctx.hqs_rc + ctx.flags_rc, ctx.gates_rc
    )
    ctx.baseline_foot_pairs = baseline_routes["foot_connected_pairs"]
    ctx.baseline_tank_pairs = baseline_routes["tank_connected_pairs"]
    ctx.baseline_paired_failures = frozenset(baseline_routes["paired_failures"])

    inherit_stats = (
        _inherit_prior_strip(ctx, inputs.prior_dir)
        if inputs.prior_dir is not None
        else {"inherited_sob": 0, "inherited_sob_skipped": 0, "inherited_ted": 0, "inherited_ted_skipped": 0}
    )
    survey = json.loads(inputs.survey_path.read_text(encoding="utf-8")) if inputs.survey_path is not None else None
    places = json.loads(inputs.places_path.read_text(encoding="utf-8")) if inputs.places_path is not None else None
    proj_layout = _effective_layout(layout, survey, cfg)
    osm_bldgs, osm_churches, osm_stats, v_centers = _extract_osm_features(inputs.osm_path, layout, survey, cfg, places)
    known_villages = sorted({name for name, _, _ in v_centers})
    osm_bldgs, sheet_stats = _filter_by_period_sheet(osm_bldgs, inputs.period_sheet, proj_layout, cfg)

    _place_churches(ctx, osm_churches, osm_bldgs)
    _place_buildings(ctx, osm_bldgs)
    _place_building_dressing(ctx)
    _place_roadside_poles_and_trees(ctx)
    _place_wrecks_and_camps(ctx)

    out_dir.mkdir(parents=True, exist_ok=True, mode=DIR_MODE)
    os.chmod(out_dir, DIR_MODE)
    untouched_digests = _copy_untouched_files(inputs.source_dir, out_dir, leaf) if inputs.copy_untouched else {}
    new_ted_props = [p for p in ctx.placed if p.layer == "TED"]
    new_sob_props = [p for p in ctx.placed if p.layer == "SOB"]
    ted_out = scenery.append(
        ctx.terrain,
        [
            {
                "prop_type": p.prop_type,
                "x": p.x,
                "y": p.y,
                "z": p.z,
                "yaw_deg": p.yaw_deg,
                "defaults": cfg["ted_defaults"],
            }
            for p in new_ted_props
        ],
    )
    sob_obj = sob.Objects(inputs.source_dir / f"{leaf}_SHARED.sob", sob_bytes)
    sob_out = sob_obj.append_destructibles(
        [{"prop_type": p.prop_type, "x": p.x, "y": p.y, "z": p.z, "yaw_deg": p.yaw_deg} for p in new_sob_props],
        defaults=cfg["sob_defaults"],
    )

    _write_private_bytes(out_dir / f"{leaf}.ted", ted_out)
    _write_private_bytes(out_dir / f"{leaf}_SHARED.sob", sob_out)
    cpd_check_path = (
        out_dir / f"{leaf}_SHARED.cpd" if inputs.copy_untouched else inputs.source_dir / f"{leaf}_SHARED.cpd"
    )
    cpd_unchanged = cpd_check_path.read_bytes() == cpd_bytes
    png_path = render_natural_png(
        ctx.terrain, ctx.mov, ctx.roads, ctx.placed, (layout, inputs.tier, cfg, out_dir / f"{leaf}_natural.png")
    )
    editor_steps = _write_editor_checklist(out_dir, leaf, inputs.tier, len(new_sob_props), cfg)
    checks, metrics = _evaluate_checks(ctx, baseline_routes, cpd_unchanged)
    elapsed_s = round(time.perf_counter() - t0, 3)

    bldg_by_vil = dict(Counter(p.village for p in ctx.placed if p.category in BUILDING_CATEGORIES))
    v_rad = float(cfg["guards"]["village_match_radius_u"])
    inh_named = sum(
        1
        for p in ctx.placed
        if p.category in BUILDING_CATEGORIES
        and p.inherited
        and _nearest_village(p.x, p.y, v_centers, v_rad) != OUTLYING_FARM
    )
    fresh_named = sum(cnt for vname, cnt in bldg_by_vil.items() if vname not in (OUTLYING_FARM, INHERITED_LABEL, ""))
    named_placed = fresh_named + inh_named
    report = {
        "leaf": leaf,
        "map_id": layout["map_id"],
        "region": layout["region"]["name"],
        "depth": int(layout["depth"]),
        "attack_direction": "south" if ctx.south_advance else "north",
        "tier": inputs.tier,
        "seam_y": ctx.seam_y,
        "inherited_from_prior": ctx.inherited_strip_locked,
        "inheritance_counts": inherit_stats,
        "filtering_counts": {**osm_stats, **sheet_stats},
        "named_villages_known": known_villages,
        "buildings_by_village": bldg_by_vil,
        "fresh_named_buildings_placed": fresh_named,
        "inherited_named_buildings": inh_named,
        "named_buildings_placed": named_placed,
        "has_named_village_placed": named_placed > 0,
        "existing_ted_props": ctx.existing_ted_props,
        "existing_baked_trees": ctx.existing_trees,
        "existing_sob_props": ctx.existing_sob_props,
        "added_ted_props": len(new_ted_props),
        "total_ted_props": metrics["total_ted"],
        "added_sob_props": len(new_sob_props),
        "total_sob_props": metrics["total_sob"],
        "caps": {"max_ted": int(ctx.recipe["max_ted_props"]), "max_sob": int(ctx.recipe["max_sob_props"])},
        "counts_by_category": dict(Counter(p.category for p in ctx.placed)),
        "fresh_counts_by_category": dict(Counter(p.category for p in ctx.placed if not p.inherited)),
        "inherited_counts_by_category": dict(Counter(p.category for p in ctx.placed if p.inherited)),
        "buildings_in_flag_1000u_ring": metrics["bldgs_in_flag_1000u_ring"],
        "min_building_to_flag_u": metrics["min_building_to_flag_u"],
        "min_building_to_hq_u": metrics["min_building_to_hq_u"],
        "max_foundation_dev_u": metrics["max_foundation_dev_u"],
        "max_non_church_dev_u": metrics["max_non_church_dev_u"],
        "max_church_dev_u": metrics["max_church_dev_u"],
        "road_overlaps": metrics["road_overlaps"],
        "gravel_overlaps": metrics["gravel_overlaps"],
        "track_overlaps": metrics["track_overlaps"],
        "river_crossings_before": metrics["river_crossings_before"],
        "river_crossings_after": metrics["river_crossings_after"],
        "checks": checks,
        "timing_seconds": elapsed_s,
        "natural_picture": png_path.name,
        "editor_todo": editor_steps,
        "source_pins_path": ctx.source_pins_path,
        "expected_source_sha256": ctx.expected_source_sha256,
        "prior_source_pins": prior_pin_info,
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
    _write_private_text(out_dir / f"{leaf}_detail_report.json", json.dumps(report, indent=2))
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
    parser.add_argument("--pins-root", type=Path, default=DEFAULT_PINS_ROOT)
    args = parser.parse_args(argv)

    require(
        bool(args.period_sheet) == bool(args.period_bbox),
        "--period-sheet and --period-bbox must be supplied together",
    )
    sheet = (
        load_period_sheet(args.period_sheet, tuple(args.period_bbox), args.period_kind)
        if args.period_sheet is not None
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
            pins_root=args.pins_root,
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
