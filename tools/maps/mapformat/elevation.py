"""Shared field elevations, dry navigation and control comparisons."""

import json

import numpy as np

from tools.maps import mapio
from tools.maps.thionville import plan, reserve
from tools.twwf.validation import require, unique

from . import edge, identity
from .cpd import Passability
from .gpd import AUX, Navigation
from .mesh_diff import compare_mesh
from .ted import BASE, STEP, Terrain

STEM = edge.STEM
TRIAL = "V2_ELEVATION_VALE"
SOURCE = "_SRC_SHARED"
ORIGINAL = {
    ".sob": "c7978ee3ccaf8d06d640a32c286b3c67dd02d765e67d88ca173dab5aad2aa2e7",
    ".gpd": "a480ecaa45f1080d5a3a75caff2cc07e4c878bcec0fb2fe1caedca5eaf1daac4",
}
PINS = {
    **{TRIAL + SOURCE + ext: pin for ext, pin in ORIGINAL.items()},
    TRIAL + SOURCE + ".cpd": "e9020f423d7a4bc062626334511221ebfa5505bf80547773c51656619f717dad",
    TRIAL + ".ted": "7f1bc88f5142d9fb3bd0375129d21b43725e5ad30914c185c30d7002679fe831",
}


def pinned(path, pin):
    """Read a private file only for its specified identity."""
    mapio.private(path, False)
    data = path.read_bytes()
    require(identity(data)["sha256"] == pin, f"wrong elevation input: {path.name}")
    return data


def _inputs(slices, checkpoint):
    w20 = mapio.checkpoint(checkpoint.resolve(strict=True))
    bourlon = {p.name: pinned(p, pin) for p, pin in w20.items() if p.suffix in {".ted", ".cpd", ".gpd"}}
    root = slices.resolve(strict=True)
    thionville = {
        name: pinned(root / name, pin) for name, pin in edge.PINS.items() if name.endswith((".ted", ".cpd", ".gpd"))
    }
    return {**bourlon, **thionville}


def _vertical(meshes):
    tiles = [t for m in meshes.values() for t in m.slots if t]
    require(tiles, "empty navigation")
    heights = [p[1] for t in tiles for p in t.vertices]
    bounds = [z for t in tiles for z in t.header[19:23:3]]
    origin = [z for m in meshes.values() for z in m.meta[4:9:4]]
    sizes = {k: sum(len(t.auxiliary[i]) // n for t in tiles) for i, (k, n) in enumerate(AUX.items())}
    return dict(
        meshes=len(meshes),
        tiles=len(tiles),
        vertices=len(heights),
        vertex_range=[min(heights), max(heights)],
        tile_range=[min(bounds), max(bounds)],
        meta_range=[min(origin), max(origin)],
        extra_vertices=sizes["extra_vertices"],
        connections=sizes["connections"],
    )


def _navigation(left, right):
    require(left.keys() == right.keys(), "different mesh sets")
    changed = {}
    for k, mesh in left.items():
        delta = compare_mesh(mesh, right[k])
        if delta["metadata"] or delta["nonlink"] or delta["added"] or delta["removed"]:
            changed[k] = {name: len(delta[name]) for name in ("added", "removed", "nonlink")} | {
                "metadata": delta["metadata"]
            }
    return changed


def _layer(data, z, stem):
    grid, nav = (data[stem + ext] for ext in (".cpd", ".gpd"))
    plane = Passability(grid)
    predicted = plane.with_elevations(z)
    meshes = Navigation(nav).meshes
    return dict(
        cpd=identity(grid),
        gpd=identity(nav),
        exact=predicted == grid,
        unequal=int(np.count_nonzero(plane.elevations.view("<u4") != z.view("<u4"))),
        vertical=_vertical(meshes),
    ), meshes


def _z(terrain):
    return terrain.heights[BASE].astype("<f4") * np.float32(STEP)


def shared_ground(recipe, parts):
    """Return the adjacent TED and aligned CPD elevations, not a navigation or object bake."""
    plan = json.loads(recipe, object_pairs_hook=unique)
    require(isinstance(plan, dict) and plan.keys() == {"pins", "rim", "shift", "resume"}, "ground recipe")
    pins = plan.pop("pins")
    grids = ("CTRL.cpd", "SHARED.cpd")
    require(
        isinstance(parts, dict)
        and parts.keys() == {"opening.ted", "next.ted", *grids}
        and all(type(v) is bytes for v in parts.values()),
        "ground inputs",
    )
    require({k: identity(v)["sha256"] for k, v in parts.items()} == pins, "ground pins")
    old, new = Terrain(parts["opening.ted"]), Terrain(parts["next.ted"])
    joined = new.with_shared_end(old, **plan)
    terrain = Terrain(joined)
    first, last = plan["rim"], old.shape[0] - plan["rim"]
    for key, layer in terrain.layers.items():
        require(
            np.array_equal(layer[first : last - plan["shift"]], old.layers[key][first + plan["shift"] : last]),
            "ground readback",
        )
    z = _z(terrain)
    # Preserve CTRL and SHARED independently: the reserved lanes differ even on the same relief.
    return {"next.ted": joined, **{k: Passability(parts[k]).with_elevations(z) for k in grids}}


def study(data):
    """Test full CPD reconstruction in both directions and compare all dry GPD tiles by key."""
    a, b = (Terrain(data[stem + ".ted"]) for stem in (mapio.STEM, STEM))
    left, right = _z(a), _z(b)
    require(a.shape == b.shape, "different TED shapes")
    w20 = mapio.STEM + "_ALLIED_CTRL"
    base, control = _layer(data, left, w20)
    other, w20_shared = _layer(data, left, mapio.STEM + "_SHARED")
    results = {w20: base, mapio.STEM + "_SHARED": other}
    visits = {}
    shared_meshes = []
    masks = []
    original = data[w20 + ".cpd"]
    source = Passability(original)
    for name, window in zip(("RIDGE", "VALE"), plan.windows(), strict=True):
        stem = STEM + "_" + name
        ctrl, shared = stem + "_CTRL", stem + "_SHARED"
        results[ctrl], dry = _layer(data, right, ctrl)
        results[shared], native = _layer(data, right, shared)
        shared_meshes.append(native)
        cpd = data[ctrl + ".cpd"]
        plane = Passability(cpd)
        painted = data[shared + ".cpd"]
        shared_plane = Passability(painted)
        masks.append(shared_plane.primary)
        replacement = shared_plane.with_elevations(left)
        visits[name] = dict(
            dry_nonlink=_navigation(control, dry),
            reserve_nonlink=_navigation(dry, native),
            primary_changes=np.count_nonzero(source.primary != plane.primary, axis=(0, 1)).tolist(),
            secondary_prefix_changes=int(np.count_nonzero(source.secondary[:, :, 0] != plane.secondary[:, :, 0])),
            to_w20=plane.with_elevations(left) == original,
            from_w20=source.with_elevations(right) == cpd,
            band=reserve.band(cpd, window["bounds"]) == painted,
            w20_band=reserve.band(original, window["bounds"]) == replacement,
            candidate=identity(replacement),
        )
    return dict(
        ted={k: identity(v) for k, v in data.items() if k.endswith(".ted")},
        ridge_to_vale_primary=np.count_nonzero(masks[0] != masks[1], axis=(0, 1)).tolist(),
        ridge_to_vale_nonlink=_navigation(*shared_meshes),
        w20_reserve_nonlink=_navigation(control, w20_shared),
        shape=a.shape,
        height_changes=int(np.count_nonzero(left != right)),
        ranges=[[float(z.min()), float(z.max())] for z in (left, right)],
        layers=results,
        visits=visits,
    )


def elevation(slices, checkpoint):
    """Read only pinned native navigation and terrain, without staging or producing a map."""
    return study(_inputs(slices, checkpoint))


def verify(parts):
    """Verify all four names and exact byte identities before staging a private control."""
    require(parts.keys() == PINS.keys() and all(type(raw) is bytes for raw in parts.values()), "expected VALE bytes")
    require({k: identity(v)["sha256"] for k, v in parts.items()} == PINS, "wrong VALE control pins")


def candidate(slices, checkpoint):
    """Return four new names for the VALE relief control. Preserve SOB bindings and dry GPD bytes."""
    data = _inputs(slices, checkpoint)
    root = slices.resolve(strict=True)
    outputs = {
        TRIAL + SOURCE + ext: pinned(root / (STEM + "_VALE" + SOURCE + ext), pin) for ext, pin in ORIGINAL.items()
    }
    thionville = Terrain(data[STEM + ".ted"])
    donor = Terrain(data[mapio.STEM + ".ted"])
    require(np.min(_z(donor)) > 0, "wet elevation donor")
    outputs[TRIAL + ".ted"] = thionville.with_heights(donor)
    grid = Passability(data[STEM + "_VALE_SHARED.cpd"]).with_elevations(_z(donor))
    _, vale = plan.windows()
    require(grid == reserve.band(data[mapio.STEM + "_ALLIED_CTRL.cpd"], vale["bounds"]), "different VALE dry mask")
    outputs[TRIAL + SOURCE + ".cpd"] = grid
    verify(outputs)
    return outputs
