"""Load a paper layout, its survey and its actual predecessor for one production advance."""

import json
import re
import shutil
from hashlib import sha256
from pathlib import Path

import numpy as np

from tools.maps import mapio
from tools.twwf.validation import integer, number, require, unique

from . import command_grade, finish, grading, junctions, route, streams

# Survey Two stores all corridors under one index, with different extents
# for the IGN height grid and the period sheet. Modern OSM is exclusion only.
SHEETS = dict(dem="ign_rge_alti_raw.tif", hist_map="ign_etatmajor_1820_1866.png", osm="osm_raw.json")
CLEARANCE = 2 * grading.CELL
SURVEY_METRES = 4


def _baked(layout, options, folder):
    """Bind the surveyed leaf to an authenticated editor export, never an old terrain sketch."""
    assets, recipe = options
    binding = json.loads(recipe.read_bytes(), object_pairs_hook=unique)
    region = layout["region"]
    leaf = binding["leaf"]
    require(
        re.fullmatch(r"V2_[A-Z0-9_]+", leaf)
        and leaf == layout["previous_map"] == region["previous_real_map"]
        and binding["region_id"] == region["region_id"]
        and integer(binding["depth"]) + 1 == layout["depth"],
        "wrong baked predecessor",
    )
    # The paper survey and the shipped, repainted variant can differ. Prove
    # both identities before deriving the entire overlap from the latter.
    for name in ("survey", "land"):
        require(re.fullmatch(r"[a-z_]+\.json", binding[name]), "invalid pin file")
    survey = json.loads(recipe.with_name(binding["survey"]).read_bytes(), object_pairs_hook=unique)
    pins = json.loads(recipe.with_name(binding["land"]).read_bytes(), object_pairs_hook=unique)
    parts = (".ted", "_SHARED.cpd", "_CTRL.sob", "_SHARED.sob")
    require({leaf + s: survey[leaf + s] for s in parts} == region["previous_real_map_hashes"], "stale survey")
    require(pins.keys() == {leaf + s for s in (*parts, ".tga", "_SHARED.gpd")}, "wrong baked layers")
    data = route.art(assets, pins)
    folder.mkdir(mode=0o700)
    for suffix in (".ted", "_SHARED.cpd", "_SHARED.sob"):
        (folder / (leaf + suffix)).write_bytes(data[mapio.asset(leaf + suffix)])
    (folder / finish.META).write_text(json.dumps(dict(binding, map_id=leaf)))


def _previous(layout, parent, stock):
    name = layout.get("previous_map") or ""
    depth = integer(layout["depth"])
    if not depth:
        require(not name and not parent, "unexpected predecessor")
        return None
    if parent:
        prior = json.loads((parent / finish.META).read_bytes())
        require(
            prior["depth"] == depth - 1
            and prior["region_id"] == (layout if "region_id" in layout else layout["region"])["region_id"]
            and (not name or name == prior["map_id"]),
            "wrong predecessor",
        )
        layout["previous_map"] = prior["map_id"]
        leaf = prior["leaf"]
        require(re.fullmatch(r"V2_[A-Za-z0-9_]+", leaf), "invalid parent name")
        return parent / (leaf + ".ted")
    require(depth == 1 and name.startswith("FAR_"), "need the previous finished field")
    family = layout["region"]["stock_map_family"]
    require(re.fullmatch(r"FAR_[A-Za-z0-9_]+", family), "invalid family")
    require(name == family or name.startswith(family + "_"), "wrong stock family")
    layout["previous_map"] = family
    return stock / (family + "_1916.TED")


def align(spec, grid):
    """Join rows run along Y. The horizontal border can end on a half-cell."""
    if grid:
        playable = integer(grid["playable_rows"], 1, spec.raster_rows - 2)
        rim, frac = divmod(spec.raster_rows - playable, 2)
        edge = playable * grading.CELL / 2
        require(not frac and [p[1] for p in spec.playable_bounds] == [-edge, edge], "inconsistent vertical bounds")
        spec.rim_cells = rim
    return spec


def reserve(spec):
    """Use the play rectangle. Its side and end margins need not agree."""
    h, w = spec.raster_rows, spec.raster_cols
    y, x = np.array([h, w])[:, None] / 2 + np.asarray(spec.playable_bounds).T[::-1] / grading.CELL
    bottom, top = map(int, y)
    left, right = map(int, x)
    edge, back = spec.side_edge_cells, round(spec.back_margin_u / grading.CELL)
    require(0 <= bottom < bottom + back < top - back < top <= h, "rear margin")
    require(0 <= left < left + edge < right - edge < right <= w, "side margin")
    mask = np.zeros((h, w), dtype=bool)
    mask[bottom:top, left:right] = True
    mask[bottom + back : top - back, left + edge : right - edge] = False
    return mask


def check_flags(spec):
    """Do not let carried deployments start on top of either HQ, even at depth zero."""
    flags = {}
    for bank, group in (("S", spec.flags_south), ("N", spec.flags_north)):
        require(len(group) in (2, 3) and len(group) == len(spec.flags_south), "invalid flag counts")
        for i, site in enumerate(group, 1):
            flags[f"{bank}{i}"] = site.xy
    gap = command_grade.spacing({key: site.xy for key, site in spec.hqs.items()}, flags)
    require(
        gap["status"] == "PASS",
        f"flag {gap['flag']} too near HQ {gap['hq']}: {gap['minimum']} < {gap['required']}",
    )


def lines(spec):
    """Separate Home from the objectives, never move a captured line."""
    for side, sign in (("N", 1), ("S", -1)):
        if spec.depth and (spec.attack_direction == "north") != (side == "N"):
            continue
        key = "rear_north_y" if sign == 1 else "rear_south_y"
        hq = spec.hqs[side].xy[1] * sign
        flags = spec.flags_north if sign == 1 else spec.flags_south
        flag = max(f.xy[1] * sign for f in flags)
        if not flag + CLEARANCE <= getattr(spec, key) * sign <= hq - CLEARANCE:
            require(hq - flag >= 2 * CLEARANCE, "no room for a home line")
            setattr(spec, key, (hq + flag) * sign / 2)
    return spec


def valley(cfg, spec, dest, geodata):
    """Stage exactly one verified French corridor from a shared survey index."""
    root = Path(geodata)
    key = spec.region_slug
    require(re.fullmatch(r"[a-z0-9-]+", key) and root.is_absolute() and root.resolve() == root, "bad survey path")
    manifest = json.loads((root / "manifest.json").read_bytes(), object_pairs_hook=unique)
    source = manifest["regions"][key]
    require(source["country"] == "france" and source["crs"] == "EPSG:2154", "need Lambert 93 sheet")
    require(source["region_id"] == spec.region_id, "wrong survey")
    folder = dest / "survey" / (key + "_stock_chain")
    folder.mkdir(mode=0o700, parents=True)
    sheet = dict(corridor=dict(region_id=spec.region_id))
    for kind, name in SHEETS.items():
        record = source[kind]
        path = root / key / name
        require(path.resolve() == path and record["file"] == "geodata/" + key + "/" + name, "wrong grid source")
        data = path.read_bytes()
        require(sha256(data).hexdigest() == record["sha256"] and len(data) == record["bytes"], "survey hash")
        (folder / name).write_bytes(data)
        sheet[kind] = dict(sha256=record["sha256"])
        if kind != "osm":
            west, south, east, north = record["en_bbox"]
            require(west < east and south < north, "inverted grid")
            sheet[kind]["en_bbox"] = [west, south, east, north]
    (folder / "manifest.json").write_text(json.dumps(sheet, indent=2))
    cfg["survey_root"] = str(folder.parent)
    cfg["corridor"] = True
    # Never borrow an older height patch with the same slug.
    cfg["survey_gaps_root"] = str(folder.parent)


def _survey(cfg, spec, dest):
    # Some older sheets use a village rather than the corridor name. Use
    # the region number in the manifest; never borrow the closest DEM.
    root = Path(cfg["survey_root"])
    name = spec.region_slug + "_stock_chain"
    require(name == Path(name).name, "invalid corridor")
    source = root / name
    if not source.is_dir():
        (source,) = (
            p.parent
            for p in root.glob("*_stock_chain/manifest.json")
            if json.loads(p.read_bytes())["corridor"]["region_id"] == spec.region_id
        )
    manifest = json.loads((source / "manifest.json").read_bytes(), object_pairs_hook=unique)
    require(manifest["corridor"]["region_id"] == spec.region_id, "wrong survey")
    if name == source.name and "dem" in manifest:
        return
    if "dem" not in manifest:
        # The first survey labelled the same Lambert 93 grid by its IGN provider.
        manifest["dem"] = manifest["ign_dem"]
    folder = dest / "survey" / name
    folder.mkdir(mode=0o700, parents=True)
    (folder / "manifest.json").write_text(json.dumps(manifest, indent=2))
    for item in ("ign_rge_alti_raw.tif", "ign_etatmajor_1820_1866.png"):
        shutil.copyfile(source / item, folder / item)
    cfg["survey_root"] = str(folder.parent)


def _masks(cfg, spec, engine, extra, *, exact=False):
    roots = (extra,) if exact else (engine.WORK / "data/masks", extra)
    for root in roots:
        path = root / (spec.map_id + ".npz")
        if path.is_file():
            # A mis-sized woodland layer silently selects a different tree
            # detector in the survey library. Reject it before rendering.
            with np.load(path, allow_pickle=False) as layers:
                for key in ("blocking_wood", "brush_ctx", "open_trees"):
                    require(layers[key].shape == (spec.raster_rows, spec.raster_cols), "wrong period grid: " + key)
            cfg["masks_dir"] = str(root)
            return
    raise ValueError("missing period masks for " + spec.map_id)


def survey(engine, spec, cfg):
    """Use the exact conditioned survey window when supplied, without re-detecting roads."""
    if "survey_raster" not in spec.raw_json:
        return engine.load_survey_dem_and_etatmajor(spec, cfg)
    pin = spec.raw_json["survey_raster"]
    path = Path(cfg["masks_dir"]) / (spec.map_id + ".npz")
    grid = spec.raw_json["grid"]
    require(grid["cell_size_u"] == grading.CELL and grid["metres_per_cell"] == SURVEY_METRES, "wrong survey pitch")
    require(
        pin["window"]
        == dict(
            field=spec.map_id,
            region=spec.region_id,
            depth=spec.depth,
            attack=spec.attack_direction,
            bearing=spec.plus_y_bearing_deg,
            origin_en_epsg2154=list(spec.origin_en),
            center=spec.corridor_y_center,
        ),
        "wrong survey window",
    )
    shape = (spec.raster_rows, spec.raster_cols)
    with np.load(path, allow_pickle=False) as layers:
        require("source" in layers, "missing survey source")
        source = layers["source"]
        require(source.shape == () and source.dtype.kind == "U" and str(source).strip(), "invalid survey source")
        dem = layers["conditioned"]
    require(dem.dtype.str == "<f4" and dem.shape == shape and np.isfinite(dem).all(), "invalid height grid")
    require(sha256(dem.tobytes()).hexdigest() == pin["raster_sha256"], "wrong conditioned heights")
    # Input convention: south-first metres. Woodland masks, not imagery,
    # are authoritative on this path, even on treeless fields.
    return dem.astype(float), None, dict(conditioned=pin["raster_sha256"])


def fades(path):
    """Some old fade booleans mean direct connections. Only use explicit dimensions."""
    if not path:
        return {}
    return unique(((road, side), (length, width)) for road, side, length, width in json.loads(path.read_bytes()))


def _approaches(raw, cfg, path, work):
    edits = path.read_bytes()
    changes = json.loads(edits, object_pairs_hook=unique)
    links = junctions.apply(raw, changes)
    # The survey loader automatically substitutes an older smoothed sheet.
    # Keep its measured curves for unchanged roads, but never lose an addition
    # or replace a new anchor. Seal this selection for the gameplay check too.
    source = Path(cfg["smoothed_layouts_root"])
    sheets = list(source.rglob(raw["map_id"] + "_smoothed.json"))
    require(len(sheets) <= 1, "ambiguous smoothing source")
    if sheets:
        old = unique((r["id"], r) for r in json.loads(sheets[0].read_bytes())["roads"])
        for name, *_ in changes.get("trim", []):
            old.pop(name, None)
        raw["roads"] = [old.get(r["id"], r) for r in raw["roads"]]
    cfg["smoothed_layouts_root"] = str(work)
    (work / "approaches.json").write_bytes(edits)
    return links


def period_share(raw):
    """Use the wartime survey when the layout gives a seam-corrected area."""
    woods = raw.get("woods", {})
    if "real_1916_wood_pct_seam_corrected" in woods:
        value = woods["real_1916_wood_pct_seam_corrected"]
        woods["real_period_wood_pct"] = number(value, 0, 100)


def prepare(engine, args, work):
    """Return the normalized layout and survey settings in a new field directory."""
    src, facts, parent, masks = args.layout, args.facts, args.parent, args.masks
    raw = json.loads(src.read_bytes())
    period_share(raw)
    name = raw["map_id"]
    require(re.fullmatch(r"[A-Za-z0-9_-]+", name) and src.stem == name, "field identity")
    cfg = json.loads((engine.WORK / "region_styles.json").read_bytes())
    work.mkdir(mode=0o700)
    if args.baked:
        require(not parent, "two predecessors")
        parent = work / "baked"
        _baked(raw, args.baked, parent)
    prior = _previous(raw, parent, Path(cfg["stock_dir"]))
    links = _approaches(raw, cfg, args.roads, work) if args.roads else []
    if args.water:
        data = args.water.read_bytes()
        streams.replace(raw, json.loads(data, object_pairs_hook=unique))
        (work / "water.json").write_bytes(data)
    layout = work / src.name
    layout.write_text(json.dumps(raw, indent=2))
    spec = engine.load_layout_spec(layout, facts, cfg)
    spec = align(spec, raw.get("grid"))
    check_flags(spec)
    lines(spec)
    require(spec.map_id == name and spec.attack_direction in ("north", "south"), "layout mismatch")
    require(re.fullmatch(r"V2_[A-Za-z0-9_]+", spec.leaf), "invalid output leaf")
    require(spec.leaf == raw["leaf"] and spec.depth == raw["depth"], "wrong output field")
    conditioned = "survey_raster" in raw
    if conditioned:
        require(not args.geodata, "two terrain surveys")
        # Stage height and period masks from the same pinned container, not
        # a similarly named mask left in the projection workspace.
        filename = name + ".npz"
        data = (masks / filename).read_bytes()
        require(sha256(data).hexdigest() == raw["survey_raster"]["mask_sha256"], "wrong survey archive")
        (work / filename).write_bytes(data)
        masks = work
    elif args.geodata:
        valley(cfg, spec, work, args.geodata)
    else:
        _survey(cfg, spec, work)
    _masks(cfg, spec, engine, masks, exact=conditioned)
    settings = work / "styles.json"
    settings.write_text(json.dumps(cfg, indent=2))
    return layout, settings, spec, prior, links
