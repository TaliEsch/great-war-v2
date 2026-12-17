"""Separate navigation link churn from shape, polygon and other record changes."""

from collections import Counter

from tools.twwf.validation import require

from . import identity
from .gpd import AUX, HEADER, META, VERTEX, Navigation


def _changes(a, b):
    if HEADER.pack(*a.header) != HEADER.pack(*b.header):
        yield "header"
    # Float equality alone would erase a signed-zero carriage marker.
    if len(a.vertices) != len(b.vertices) or any(
        VERTEX.pack(*p) != VERTEX.pack(*q) for p, q in zip(a.vertices, b.vertices, strict=True)
    ):
        yield "vertices"
    if len(a.polygons) != len(b.polygons) or any(p[1:] != q[1:] for p, q in zip(a.polygons, b.polygons, strict=True)):
        yield "polygons"
    if any(p[0] != q[0] for p, q in zip(a.polygons, b.polygons, strict=False)):
        yield "first_link"
    for name, left, right in zip(AUX, a.auxiliary, b.auxiliary, strict=True):
        if left != right:
            yield name


def compare_mesh(a, b):
    """Compare two decoded slot tables by tile key, retaining link change counts."""
    old = {tile.key: tile for tile in a.slots if tile}
    new = {tile.key: tile for tile in b.slots if tile}
    counts = Counter()
    changed = []
    for key in sorted(old.keys() & new.keys()):
        differences = set(_changes(old[key], new[key]))
        counts.update(differences)
        if differences - {"links", "first_link"}:
            changed.append(key)
    return dict(
        metadata=META.pack(*a.meta) != META.pack(*b.meta),
        removed=sorted(old.keys() - new.keys()),
        added=sorted(new.keys() - old.keys()),
        counts=counts,
        nonlink=changed,
    )


def compare_gpd(before, after):
    """Compare same mesh set by logical tile, not allocation order."""
    a, b = before.read_bytes(), after.read_bytes()
    left, right = Navigation(a).meshes, Navigation(b).meshes
    require(left.keys() == right.keys(), "different GPD mesh sets")
    return dict(
        before=identity(a), after=identity(b), meshes={k: compare_mesh(mesh, right[k]) for k, mesh in left.items()}
    )
