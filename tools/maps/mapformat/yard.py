"""Break up straight material cuts left by the yard stamps on new ground."""

import inspect
from hashlib import sha256

import numpy as np

from tools.twwf.validation import require

from . import grading

_PAINT = "8c1db0c29b617b64ade9a379e1733bb54a47c338cdbe9d9803681751178b4438"
MIN_RUN = 6


def _runs(patch, grass):
    # View each edge down its length, with grass always on its right.
    for transpose in (False, True):
        a, b = (patch.T, grass.T) if transpose else (patch, grass)
        for step in (1, -1):
            edge = a[:, ::step][:, :-1] & b[:, ::step][:, 1:]
            for x in np.flatnonzero(edge.sum(axis=0) >= MIN_RUN):
                ends = np.flatnonzero(np.diff(np.r_[False, edge[:, x], False]))
                for start, end in ends.reshape(-1, 2):
                    if end - start >= MIN_RUN:
                        yield transpose, step, x, start, end


def soften(material, grass, patch):
    """Restore only the original grass inside surviving yard soil, in one pass."""
    restore = np.zeros_like(patch)
    runs = list(_runs(patch, material == grass))
    for transpose, step, x, start, end in runs:
        seen = patch.T if transpose else patch
        changed = restore.T if transpose else restore
        along = np.arange(start, end)
        depth = np.minimum(grading.tufts(along), np.minimum(along - start + 1, end - along))
        for n in range(min(x + 1, depth.max())):
            col = x - n if step == 1 else -1 - x + n
            take = seen[start:end, col] & (depth > n)
            changed[start:end, col] |= take
            depth[~take] = 0
    material[restore] = grass
    remaining = list(_runs(patch & ~restore, material == grass))
    return {"runs": len(runs), "restored": int(restore.sum()), "remaining": len(remaining)}


def painter(original, layout):
    """Observe the yard stage locally, without changing the private study or its RNG."""
    enabled = layout.get("yard_fringe", False)
    require(type(enabled) is bool, "yard_fringe must be boolean")
    if not enabled:
        return original
    source = inspect.getsource(original)
    require(sha256(source.encode()).hexdigest() == _PAINT, "unknown yard projection")
    # Snapshot the yard stage only, not the rear patches that use the same stamps.
    for marker, insert in (
        ("# 3d. Organic", "turf = mat == prof.base_slot"),
        ("# 4. River / stream", "yard = mat.copy(), bgra.copy()"),
        (
            "stats = {",
            "audit = inspect_yard((mat, bgra), prof, turf, yard, hard_forbid | open_trees | road_paint "
            "| road_center | verge_g | verge_t | (d_stream <= 11) | ~playable_mask)",
        ),
        ("return mat, bgra, stats", 'stats["yard_fringe"] = audit'),
    ):
        require(source.count(marker) == 1, "missing yard projection stage")
        source = source.replace(marker, insert + "\n    " + marker)
    scope = dict(original.__globals__, inspect_yard=_finish)
    exec("from __future__ import annotations\n" + source, scope)
    return scope[original.__name__]


def _finish(layers, profile, turf, snapshot, protected):
    material, colour = layers
    yard, tint = snapshot
    protected = protected | np.any(colour != tint, axis=2)
    soil = np.isin(yard, profile.soil_slots)
    patch = turf & soil & (yard != profile.base_slot) & (material == yard) & ~protected
    return soften(material, profile.base_slot, patch)
