"""Render a campaign field from the accepted surveys, before editor baking."""

import argparse
import inspect
import json
from copy import copy
from hashlib import sha256
from importlib import import_module
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

from tools.maps import mapio
from tools.twwf.validation import require, unique

from . import (
    banks,
    cpd,
    crossings,
    field_recipe,
    finish,
    ford,
    frontage,
    grading,
    junctions,
    river,
    scene,
    scenery,
    ted,
    ted_container,
    water_region,
    yard,
)
from .ted_content import _name, fields

# Stock and generated fields use the same water plane if the style has no explicit water.
DEFAULT_WATER = -10
SURFACE, OUTSIDE, WATER = 2, 255, 4
# Ruts are 120 units across, the centre of a gravel road is wider. Keep paint
# blending off both, measured in 40-unit raster cells by the Round 4 backend.
GRAVEL_CLEARANCE, TRACK_CLEARANCE = 2.2, 1.8
# In cells: soil out to each rut shoulder, then the 11-cell blended ground margin.
GRAVEL_APRON, TRACK_APRON, VERGE = 4.2, 2.8, 11
CPD_DIMS = 3
CPD_STRIDES = (5, cpd.PRIMARY)
OUTSIDE_ROW_LIMIT = 0.5


class Overlap:
    """Align every layer to the same end of the same predecessor, including the skirt."""

    def __init__(self, spec, prior):
        """Locate the copied strip at the correct end of the new field."""
        self.prior = prior
        self.south = spec.attack_direction == "north"
        self.shift = spec.shift_rows
        self.rim = getattr(spec, "rim_cells", 0)
        self.count = finish.copied(spec.raw_json, spec.raster_rows, self.shift, self.rim) if prior else 0
        self.limit = None
        self.options = dict(seam_row=self.count, copied_is_south=self.south)
        self.stock = prior and prior.suffix == ".TED"
        self.wall = None
        self.paint = self.count
        self.primary = self.wood = self.brush = self.z = None
        if prior:
            self._load(spec)

    def copy(self, grid, layer, count=None):
        """Translate rows in world order without flipping a southward attack."""
        n = self.count if count is None else count
        require(
            grid.shape == layer.shape and 0 < n <= self.count and self.shift + n <= grid.shape[0],
            "invalid copied layer",
        )
        limit = getattr(self, "limit", None)
        require(limit is None or self.shift + n <= limit, "copied strip enters parent rim")
        target = grid if self.south else grid[::-1]
        old = layer if self.south else layer[::-1]
        copied = old[self.shift : self.shift + n]
        if layer.ndim == CPD_DIMS and layer.dtype == np.uint8 and layer.shape[2] in CPD_STRIDES:
            full_out = (layer[:, :, 1] & cpd.OUTSIDE) != 0
            play_cols = ~full_out.all(axis=0)
            require(play_cols.any(), "no playable parent columns")
            row_out = (copied[getattr(self, "rim", 0) :, play_cols, 1] & cpd.OUTSIDE) != 0
            require(not (row_out.mean(axis=1) > OUTSIDE_ROW_LIMIT).any(), "copied strip enters parent rim")
        target[:n] = copied
        return grid

    def _load(self, spec):
        self.field = ted.Terrain(self.prior.read_bytes())
        require(self.field.shape == (spec.raster_rows, spec.raster_cols), "wrong parent grid")
        self.path = self.prior.with_name(self.prior.stem + "_SHARED.cpd")
        if self.stock:
            self.path = self.prior.with_suffix(".CPD")
            family = self.prior.stem.removesuffix("_1916")
            leaf = finish.shared(family, spec.raw_json)
            if not self.path.exists() or leaf != family + "_SHARED":
                self.path = self.prior.with_name(leaf + ".CPD")
        # Only movement and context come from an old 5-byte grid. Never
        # convert those records or use them as the new field's template.
        data = self.path.read_bytes()
        lane = cpd.stock_grid(data, self.field.shape[::-1]).swapaxes(0, 1)
        require(lane.shape[:2] == self.field.shape, "wrong parent CPD")
        out = finish.seen((lane[:, :, 1] & cpd.OUTSIDE) != 0, self.south)
        play_rows = np.flatnonzero(~out.all(axis=1))
        require(play_rows.size > 0, "no playable parent rows")
        self.limit = int(play_rows[-1]) + 1
        aligned = self.copy(np.zeros_like(lane), lane)
        self.primary = aligned.swapaxes(0, 1).copy()
        mask = aligned[:, :, 1]
        self.wood = ((mask & (cpd.MOVEMENT | cpd.BRUSH)) != 0) & ((mask & cpd.OUTSIDE) == 0)
        self.brush = aligned[:, :, 3].copy()
        self.z = self.copy(np.zeros(self.field.shape), self.field.heights[ted.BASE]) * ted.STEP

    def palette(self, engine, profile):
        """Match the style parent to the tint of the occupied strip."""
        if not self.prior:
            return profile
        if self.stock and self.south and self.primary.shape[-1] == cpd.PRIMARY:
            self.wall = engine._find_safe_stock_wall_foot_row(self.path, self.shift)
            require(self.wall is None or 0 < self.wall <= self.count, "invalid wall foot")
        mat = self.copy(np.full_like(self.field.material, profile.base_slot), self.field.material)
        tint = self.copy(np.full_like(self.field.bgra, profile.base_bgra), self.field.bgra)
        return engine.adapt_profile_to_copied_strip(profile, mat, tint, self.count, self.south)

    def quantize(self, z):
        """Round land to terrain units before restoring the original layers."""
        samples = np.trunc(z / ted.STEP)
        require(
            np.isfinite(samples).all() and samples.min() >= np.iinfo("i2").min and samples.max() <= np.iinfo("i2").max,
            "height overflow",
        )
        planes = {plane: samples.astype("<i2") for plane in ted.PLANES}
        if self.prior:
            for key, layer in planes.items():
                self.copy(layer, self.field.heights[key], self.wall)
        return planes

    def blend(self, render, material, colour, surfaces, centre):
        """Join paint only after the height and movement limits are known."""
        if not self.prior:
            return
        self.copy(material, self.field.material)
        self.copy(colour, self.field.bgra)
        for plane, layer in surfaces.items():
            self.copy(layer, self.field.layers[plane, ted.SURFACE])
        if self.stock:
            _, self.paint, _ = render.engine.repair_stock_painted_border_frame(
                mat=material, bgra=colour, copied_cpd_primary=self.primary, prof=render.profile, **self.options
            )
        render.engine.blend_paint_seam_on_new_ground(
            material, colour, **self.options, road_center=centre, woods_blocking=render.woods
        )


class Roads:
    """Align road centres for terrain shaping, then resolve surveyed junctions for the final TED."""

    def __init__(self, engine, spec, old, fades, links):
        """Resolve surveyed junctions before deriving curves and masks."""
        self.engine = engine
        self.spec = spec
        self.inputs = engine._prepare_smoothed_roads(spec)
        seam = None
        if old.prior:
            sign = 1 if old.south else -1
            seam = (sign * grading.CELL * (old.count - spec.raster_rows / 2), sign)
        junctions.connect(self.inputs, links, seam, self._curve)
        self.plan = None
        trails = spec.raw_json.get("shift", {}).get("trail_joins", ())
        if old.prior:
            self.survey = self.inputs
            self.fades = fades
            self.plan = crossings.plan(
                old.field,
                self.inputs,
                shift_rows=old.shift,
                **old.options,
                fades=fades,
                trails=trails,
            )
            self.inputs = self.plan.roads + self.plan.captured
            for road in self.inputs:
                road["curve_xy"] = self._curve(road["knots_xy"])
        else:
            require(not fades and not trails, "first field has no captured road")
        self._beds()

    def _beds(self):
        self.gravel = self._mask("gravel")
        self.track = self._mask("track")
        self.mask = self.gravel | self.track

    def tie(self, old, instructions):
        """Return the final pavement without reseeding the surveyed earthworks."""
        require(
            old.prior
            and isinstance(instructions, dict)
            and any(instructions.values())
            and instructions.keys() <= {"match", "extend"},
            "invalid final tie",
        )
        trails = self.spec.raw_json.get("shift", {}).get("trail_joins", ())
        extend = instructions.get("extend", [])
        matches = instructions.get("match", [])
        replaced = {(name, side) for name, side, _, _ in matches}
        for r in extend:
            require(r.get("side") in crossings.ENDS, "missing extension side")
            key = (r["id"], r["side"])
            require(key not in replaced, "duplicate final tie")
            replaced.add(key)
        fades = {k: v for k, v in self.fades.items() if k not in replaced}
        final = copy(self)
        final.plan = crossings.plan(
            old.field,
            self.survey,
            shift_rows=old.shift,
            **old.options,
            fades=fades,
            trails=[*trails, *extend],
            matches=matches,
        )
        require(len(final.plan.sources) == len(self.plan.sources), "road count changed")
        final.inputs = final.plan.roads + final.plan.captured
        for road in final.inputs:
            road["curve_xy"] = self._curve(road["knots_xy"])
        final._beds()
        return final

    def tie_area(self, survey):
        """Limit replacement to the moved paths and their irregular grassy margins."""
        changed = (self.gravel ^ survey.gravel) | (self.track ^ survey.track)
        require(changed.any(), "unchanged survey")
        return self.engine.nd.distance_transform_edt(~changed) <= VERGE

    def _curve(self, knots):
        curve = self.engine.rc.eval_catmull_rom(knots, alpha=0.5, step_u=grading.CELL / 2)
        return curve.points if curve is not None else knots

    def _mask(self, kind):
        curves = [r["curve_xy"] for r in self.inputs if r["kind"] == kind]
        return self.engine._rasterize_polylines((self.spec.raster_rows, self.spec.raster_cols), curves)

    def centre(self, gravel=GRAVEL_CLEARANCE, track=TRACK_CLEARANCE):
        """Mark the road centre lines that must survive paint blending."""
        result = self.mask.copy()
        for layer, width in ((self.gravel, gravel), (self.track, track)):
            if layer.any():
                result |= self.engine.nd.distance_transform_edt(~layer) <= width
        return result

    def surface(self):
        """Clear the full width of a winding road and one cell of shoulder."""
        result = self.mask.copy()
        widths = {}
        for road in self.plan.roads if self.plan else self.inputs:
            widths.setdefault(road["width_u"], []).append(road["curve_xy"])
        for width, curves in widths.items():
            line = self.engine._rasterize_polylines(result.shape, curves)
            if line.any():
                result |= self.engine.nd.distance_transform_edt(~line) <= width / (2 * grading.CELL) + 1
        return result

    def nodes(self, z, donor):
        """Place the paired splines on the quantized terrain."""
        fresh = self.plan.roads if self.plan else self.inputs
        nodes = self.engine._build_all_splines(self.spec, fresh, z, donor)
        return self.plan.splines(nodes, lambda x, y: self.engine._bilinear_z(z, x, y)) if self.plan else nodes

    def record(self):
        """Describe the resolved junctions for review."""
        return {
            "rear": [self.spec.rear_south_y, self.spec.rear_north_y],
            "looks": self.plan.looks if self.plan else [],
            "sources": self.plan.sources if self.plan else [],
        }


def _inherited(old, height, sample):
    if not old.prior:
        return [], 1000
    sign = 1 if old.south else -1
    edge = -old.field.shape[0] * grading.CELL / 2
    boundary = edge + old.count * grading.CELL
    retained = []
    last = 0
    # Stock tents, lamps and effects can be deliberately above or below the
    # ground. Sample *before* translation: the copied grid excludes the rim.
    require(not old.stock or callable(sample), "missing stock elevation sampler")
    original = old.field.heights[ted.BASE] * ted.STEP if old.stock else None
    for uid, (x, y, z), item, component in scene._props(old.field):
        last = max(uid, last)
        station = sign * y - old.shift * grading.CELL
        # Stay two cells inside the outer boundary, like the seasonal scatter.
        if edge + field_recipe.CLEARANCE <= station < boundary:
            target = station * sign
            ground = height(x, target)
            if original is not None:
                ground += z - sample(original, x, y)
            retained.append((uid, scene._move(item, component, (x, target, ground))))
    return retained, last


def props(old, fresh, height, *, sample=None):
    """Keep unique strip IDs and allocate fresh IDs beyond all predecessor objects."""
    inherited, last = _inherited(old, height, sample)
    retained, seen = [], set()
    for previous, item in inherited:
        uid = previous
        # Stock rain effects can repeat IDs; some earlier tree emitters updated
        # only the header. Reconcile both copies on passive decorations only.
        if uid in seen:
            last += 1
            uid = last
        retained.append(scenery.with_uid(item, uid))
        seen.add(uid)
    retained.extend(scenery.with_uid(tree, idx) for idx, tree in enumerate(fresh, last + 1))
    return retained


def tree_source(style):
    """Give the scatterer real seasonal trees, never road signs matching sTREEt."""
    groups = list(style.groups)
    trees = [
        node
        for _, _, node, _ in scene._props(style)
        if _name(fields(scene._child(node, scenery.HEADER))[3]).startswith("P_TREE_")
    ]
    require(trees, "no seasonal tree donors")
    groups[2] = ted_container.streams((ted_container.tree(*groups[2])[0], trees))
    return ted.Terrain(ted_container.encode(groups))


def _with_roads(style, nodes, bounds):
    groups = list(style.groups)
    grid = ted_container.tree(*groups[1])
    grid = scene.play_rectangle(grid, bounds)
    # Terrain 257 holds the ordered spline array in child 9.
    terrain = 257, scene._child(grid, 257)
    groups[1] = ted_container.streams(scene._replace(grid, 257, scene._replace(terrain, 9, nodes)[1]))
    return ted.Terrain(ted_container.encode(groups))


def _midline(spec):
    # Paint takes a fractional raster row per column, not a world ordinate.
    x, low, high = np.asarray(spec.front_lines).T
    xs = (np.arange(spec.raster_cols) - (spec.raster_cols - 1) / 2) * grading.CELL
    return np.interp(xs, x, (low + high) / 2) / grading.CELL + (spec.raster_rows - 1) / 2


def movement_template(style, layout, shape):
    """When the dated grid is absent require a stock donor with exactly the same outside bits."""
    dated = style.with_suffix(".CPD")
    family = style.stem.removesuffix("_1916")
    leaf = finish.shared(family, layout)
    if dated.is_file() and leaf == family + "_SHARED":
        return dated
    source = style.with_name(leaf + ".CPD")
    shared = cpd.stock_grid(source.read_bytes(), shape[::-1])
    outside = (shared[:, :, 1] & cpd.OUTSIDE) != 0
    for candidate in sorted(style.parent.glob("*_1916.CPD")):
        template = cpd.Passability(candidate.read_bytes())
        if np.array_equal((template.movement & cpd.OUTSIDE) != 0, outside):
            return candidate
    raise ValueError("no stock movement template with the same perimeter")


# SHA-256 of the two accepted Round 4 headland functions (light scatter
# and wooded heights). Never interpolate a layout value into Python source.
_HEADLANDS = {
    "f711fc32f3d417b7e4e67ede0104ffda5915dc234c1c90f1b96fd17041a5e51e",
    "be3dfc2b533928bfecf4ee710f309bfed8b1cf793386ea6689956efd8ff25e07",
}


def _landforms(engine, layout):
    # The read-only projection has no callback for the fine folds. Bind one
    # locally at its single use, leaving other consumers of w_feat alone.
    original = engine._place_landforms_and_craters
    if "next_north" not in layout:
        return original
    advance = layout["next_north"]
    require(type(advance) is bool, "next_north must be boolean")
    source = inspect.getsource(original)
    require(sha256(source.encode()).hexdigest() in _HEADLANDS, "unknown headland projection")
    old = "work_mask = shared * w_feat * w_not_basin"
    require(source.count(old) == 1, "missing headland mask")
    weight = "folds_at_join(w_site, w_rim_feat, (RIM, seam_row), copied_is_south=copied_is_south, next_north=advance)"
    scope = dict(vars(engine), folds_at_join=grading.worked_fade, advance=advance)
    adapted = source.replace(old, old.replace("w_feat", weight))
    exec("from __future__ import annotations\n" + adapted, scope)
    return scope[original.__name__]


class Render:
    """One survey and one qualified predecessor. No global geometry switches."""

    def __init__(self, engine, spec, cfg, prior, approaches):
        """Load the surveyed layout, style parent and incoming ground."""
        self.engine, self.spec, self.cfg = engine, spec, cfg
        self.family, self.kind, self.reason = engine.select_style_parent(spec, cfg)
        self.params = cfg["archetype_params"][self.kind]
        self.stock = Path(cfg["stock_dir"])
        path = self.stock / (self.family + ".TED")
        self.style = ted.Terrain(path.read_bytes())
        self.shape = (spec.raster_rows, spec.raster_cols)
        require(self.shape == self.style.shape, "wrong style dimensions")
        self.old = Overlap(spec, prior)
        self.profile = self.old.palette(engine, engine.extract_parent_profile(path))
        level, _ = engine.ted_utils.get_water_plane(self.style)
        self.water = river.grade_level(spec.raw_json, self.old, DEFAULT_WATER if level is None else float(level))
        self.roads = Roads(engine, spec, self.old, *approaches)
        self.formation = self.roads
        self.reserve = field_recipe.reserve(spec)
        lines = banks.reaches(spec.raw_json)
        self.stream = engine._rasterize_polylines(self.shape, [np.asarray(s["pts_xy"], dtype=float) for s in lines])
        self.stats = {}
        self.places = None

    def raise_ground(self):
        """Form the new terrain without grading the occupied strip."""
        # Static survey hollows are relief and corresponding paint. There is no
        # scripted damage, shell event or second battlefield at runtime.
        g = self.engine
        dem, historic, self.stats["dem_cleaning"] = field_recipe.survey(g, self.spec, self.cfg)
        old = self.old
        self.woods, self.brush, self.open, self.stats["wood_stats"] = g.extract_period_woods_and_open_trees(
            self.spec,
            historic,
            self.formation.mask,
            self.reserve,
            styles_cfg=self.cfg,
            copied_wood_mask=old.wood,
            copied_brush_ctx=old.brush,
            **old.options,
        )
        if self.cfg.get("corridor"):
            edge = grading.scallop(self.reserve, old.count, copied_is_south=old.south)
            self.stats["reserved_wood_cells"] = int((self.woods & edge).sum())
            self.woods[edge] = False
            self.brush[edge] = 0
        self.channel, self.gap = ford.apply(self)
        self.stats["channel_cells"] = int(self.channel.sum())
        raw, self.hollows, self.stats["landform_counts"] = _landforms(g, self.spec.raw_json)(
            self.spec,
            dem,
            arch_params=self.params,
            prof=self.profile,
            woods_blocking=self.woods,
            road_curves_list=self.formation.inputs,
            road_mask=self.formation.mask,
            stream_mask=self.stream | self.channel,
            reserve_ring=self.reserve,
            water_plane=self.water,
            copied_z=old.z,
            wall_foot_start=old.wall,
            **old.options,
        )
        graded = grading.grade(
            raw,
            (self.spec.rim_cells, old.count),
            self.water,
            copied_is_south=old.south,
            relief=grading.Relief(
                corridor=self.cfg.get("corridor", False), stock_river=bool(old.stock and "river" in self.spec.raw_json)
            ),
        )
        graded = grading.skirts(graded, self.spec.rim_cells, old.count, self.water, copied_is_south=old.south)
        sites = [*self.spec.hqs.values(), *self.spec.flags_south, *self.spec.flags_north]
        self.sites = [tuple(map(round, g._world_to_rc(self.shape, p.xy))) for p in sites]
        if old.prior:
            graded = grading.shelter(
                graded, self.sites, (self.spec.rim_cells, old.count), self.water, copied_is_south=old.south
            )
        self.planes = old.quantize(graded)
        self.z = self.planes[ted.BASE].astype(float) * ted.STEP
        self.wet = self.z < self.water
        river.apply(self)

    def _bed(self, roads):
        """Paint the land with its actual roads, shell holes and woods."""
        spec = self.spec
        play, south, north = self.engine.compute_territory_masks(spec)
        # Keep the accepted Round 4 variation across attack depths and regions.
        seed = 1009 * spec.region_id + 67 * spec.depth + 5
        mat, colour, self.stats["paint_stats"] = yard.painter(self.engine.paint_composed_terrain, spec.raw_json)(
            shape=self.shape,
            heights=self.z,
            prof=self.profile,
            arch_params=self.params,
            playable_mask=play,
            woods_blocking=self.woods,
            open_trees=self.open,
            wet_water=self.wet,
            nml_mask=play & ~(south | north),
            front_y_mid=_midline(spec),
            gravel_mask=roads.gravel,
            track_mask=roads.track,
            stream_mask=self.stream | self.channel,
            sites_rc=self.sites,
            placed_craters=self.hollows,
            seed=seed,
            **self.old.options,
        )
        # Keep natural ground water blue only below the water plane. A dry
        # surveying channel uses the style parent's wet mud across its bed.
        mat[self.channel & ~self.wet] = self.profile.stream_mud_slot
        terrain = np.where(play, SURFACE, OUTSIDE).astype(np.uint8)
        liquid = np.where(self.wet, WATER, terrain).astype(np.uint8)
        centre = roads.centre()
        self.old.blend(self, mat, colour, {ted.BASE: terrain, ted.BASE + 1: liquid}, centre)
        if self.old.prior:
            protected = centre | self.woods | self.wet | self.channel
            grading.fringe(mat, protected, self.old.count, copied_is_south=self.old.south)
        if self.cfg.get("corridor"):
            grading.meadow(self, mat, colour, play, roads.surface())
        return dict(material=mat, bgra=colour, surf36=terrain, surf37=liquid)

    def colours(self):
        """Keep fields, craters and distant verges fixed when rerouting an approach."""
        original = self._bed(self.formation)
        if self.formation is self.roads:
            return original
        patch = self.roads.tie_area(self.formation)
        added = self.roads.surface() & ~self.formation.surface()
        apron = self.roads.centre(GRAVEL_APRON, TRACK_APRON)
        added |= apron & ~self.formation.centre(GRAVEL_APRON, TRACK_APRON)
        require(not (added & (self.wet | self.woods | self.open | self.channel)).any(), "blocked approach")
        final = self._bed(self.roads)
        for key in ("material", "bgra"):
            original[key][patch] = final[key][patch]
        if self.old.stock and self.old.paint < self.old.count:
            # The stock editor wall has its own repair mask. A road continued
            # across it must keep its painted width up to the actual seam.
            start, end = self.old.paint, self.old.count
            stripe = finish.seen(patch & apron, self.old.south)[start:end]
            finish.seen(original["material"], self.old.south)[start:end][stripe] = self.profile.road_soil_slot
            finish.seen(original["bgra"], self.old.south)[start:end][stripe] = self.profile.road_soil_bgra
        self.stats["tie_cells"] = int(patch.sum())
        return original

    def surface(self):
        """Build the terrain and its scene against the final heights."""
        g = self.engine
        donor = ted.Terrain((self.stock / self.cfg["wheel_rut_donor_ted"]).read_bytes())
        nodes = self.roads.nodes(self.z, donor)
        new = g._place_seasonal_trees(
            tree_source(self.style), self.spec, self.z, self.woods, self.open, self.formation.mask, **self.old.options
        )
        objects = props(self.old, new, lambda x, y: g._bilinear_z(self.z, x, y), sample=g._bilinear_z)
        objects = frontage.settle(self, objects, len(new), self.places)
        self.stats.update(
            n_roads_input=len(self.spec.roads), n_splines_written=len(nodes), n_props_written=len(objects)
        )
        # All splines were projected onto the quantized field. Do not resample
        # the bounds or translate paths a second time when writing the TED.
        data = g.btf.rebuild_ted_bytes(
            _with_roads(self.style, nodes, self.spec.playable_bounds),
            heights_by_plane=self.planes,
            new_props_nodes=objects,
            z_grid_f32=self.z.astype("<f4"),
            min_editable_y=-np.inf,
            **river.pave(self, self.colours()),
        )

        placed = [item for _, _, item, _ in scene._props(ted.Terrain(data))]
        unique((scenery.uid(item), item) for item in placed)
        require(placed == objects, "scenery changed during write")
        return data

    def _perimeter(self, path, scratch):
        family = self.family.removesuffix("_1916")
        # Another family supplies the container only, never its gameplay data.
        foreign = path.stem != self.family or finish.shared(family, self.spec.raw_json) != family + "_SHARED"
        grid = ted_container.tree(*self.style.groups[1])
        bounds = self.spec.playable_bounds
        shorter = scene.play_rectangle(grid, bounds) is not grid
        if not (foreign or shorter):
            return path
        template = cpd.Passability(path.read_bytes())
        if shorter:
            template = cpd.Passability(template.shorter_rear(bounds[1][1]))
        target = scratch / "perimeter.cpd"
        target.write_bytes(template.blank() if foreign else template.serialize())
        return target

    def controls(self, base):
        """Write the control layers and return the exact shared movement grid."""
        g = self.engine
        pit = self.wet & ~self.reserve & ~g.nd.binary_dilation(self.roads.mask, iterations=2)
        pit = (pit | self.channel) & ~self.gap
        copied = self.old.primary
        retired = river.retired_bank(self)
        if retired.any():
            copied = copied.copy()
            copied[:, :, 1].T[retired] = cpd.PIT
        path = movement_template(self.stock / self.family, self.spec.raw_json, self.shape)
        self.stats["movement_template"] = path.name
        with TemporaryDirectory(dir=base("_SHARED.cpd").parent) as scratch:
            path = self._perimeter(path, Path(scratch))
            grid = g.build_shared_cpd(
                path,
                self.z.astype("<f4"),
                self.woods,
                self.brush,
                pit,
                self.reserve,
                copied_cpd_primary=copied,
                **self.old.options,
            )
        ford.verify(grid, self.channel | retired, self.gap)
        base("_SHARED.cpd").write_bytes(grid)
        templates = Path(self.cfg["sob_templates_dir"])
        for suffix, method, extra in (
            ("_CTRL.sob", g.build_ctrl_sob, ()),
            ("_SHARED.sob", g.build_shared_sob, (water_region.surface(self.spec.raw_json, self.old, self.wet),)),
        ):
            template = min(templates.glob("*" + suffix))
            base(suffix).write_bytes(method(template, self.spec, self.z, *extra, base(suffix)))
        return grid

    def export(self, folder):
        """Write a private candidate, its small map and source record."""
        spec = self.spec
        folder.mkdir(mode=0o700)

        def base(suffix):
            return folder / (spec.leaf + suffix)

        self.raise_ground()
        grid = self.controls(base)
        if self.places:
            self.movement = cpd.Passability(grid).movement.T
        data = self.surface()
        terrain = ted.Terrain(data)
        river.check(self, terrain, grid, base("_SHARED.sob"))
        base(".ted").write_bytes(data)
        self.stats["minimap"] = self.engine.render_minimap_tga(
            terrain,
            self.woods,
            self.open,
            self.wet,
            self.stream | self.channel,
            base(".tga"),
            base("_minimap.png"),
        )
        rules = Path(self.cfg["rules_master_path"])
        digest = sha256(rules.read_bytes()).hexdigest()
        (folder / finish.RULES).write_text(f"{digest}  {rules}\n")
        hashes = "".join(f"{sha256(p.read_bytes()).hexdigest()}  {p.name}\n" for p in sorted(folder.iterdir()))
        (folder / finish.HASHES).write_text(hashes)
        meta = dict(
            map_id=spec.map_id,
            leaf=spec.leaf,
            region=spec.region_name,
            region_id=spec.region_id,
            depth=spec.depth,
            shape=self.shape,
            attack_direction=spec.attack_direction,
            style_parent=self.family,
            landscape_archetype=self.kind,
            style_rationale=self.reason,
            water_plane_u=self.water,
            join_source=("stock " if self.old.stock else "generated ") + self.old.prior.name
            if self.old.prior
            else "none",
            parent_ted_path=str(self.old.prior.resolve()) if self.old.prior else None,
            seam_row=self.old.count,
            wall_foot_safe_start=self.old.wall,
            border_frame_paint_lock_row=self.old.paint,
            flags_per_side=[len(spec.flags_south), len(spec.flags_north)],
            rules_sha256=digest,
            **self.stats,
        )
        (folder / finish.META).write_text(json.dumps(meta, indent=2))


def build(args):
    """Write only a new private directory. Keep the original parent in place for review."""
    out = args.destination
    mapio.private(out.parent, exact=True)
    require(out.name not in ("", ".", ".."), "invalid destination")
    engine = import_module("generate")
    out.mkdir(mode=0o700)
    layout, settings, spec, prior, links = field_recipe.prepare(engine, args, out / "input")
    if args.parent:
        # Reject a modified or stale parent before inheriting its paths, trees
        # and passability. Comparing two changed fields would miss that drift.
        finish.members(args.parent, prior.stem)
    approaches = field_recipe.fades(args.fades), links
    render = Render(engine, spec, json.loads(settings.read_bytes()), prior, approaches)
    if args.join:
        data = args.join.read_bytes()
        render.roads = render.formation.tie(render.old, json.loads(data, object_pairs_hook=unique))
        (out / "input" / "join.json").write_bytes(data)
    if args.places:
        anchors, *sources = args.places
        render.places = json.loads(anchors.read_bytes()), sources
    with TemporaryDirectory(dir=out) as tmp:
        raw = Path(tmp) / spec.map_id
        render.export(raw)
        finish.finish(raw, layout, render.stock, out / "clean", prior)
    (out / "roads.json").write_text(json.dumps(render.roads.record(), indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for option in ("layout", "facts", "masks", "destination", "--parent", "--fades", "--roads", "--join"):
        parser.add_argument(option, type=Path)
    parser.add_argument("--water", type=Path)
    parser.add_argument("--geodata", type=Path)
    parser.add_argument("--baked", nargs=2, type=Path, metavar=("LAYERS", "RECIPE"))
    parser.add_argument("--places", nargs=4, type=Path, metavar=("ANCHORS", "STOCK", "PROPS", "BOUNDS"))
    build(parser.parse_args())
