"""Reproducible Skirmish CTRL and SHARED carriage probes, not proofs of consumption."""

from math import copysign
from pathlib import Path

import numpy as np

from tools.twwf.validation import require

from . import ch, identity, reopen
from .cpd import CELL_SIZE, Passability
from .gpd import Navigation
from .occupancy import triangles_at
from .sob import Objects
from .ted import Terrain
from .zones import cell

TED = ".ted"
CPD = "_ALLIED_CTRL.cpd"
GPD = "_ALLIED_CTRL.gpd"
SOB = "_ALLIED_CTRL.sob"
CPD_SHARED = "_SHARED.cpd"
GPD_SHARED = "_SHARED.gpd"
SHARED_MODES = ("shared-stock", "shared")
MODES = ("stock", "sob", "ted", "cpd", "gpd", "combined", *SHARED_MODES)
X, Y = 126, 129
TILE = (3, 3, 0)
VERTEX = 3
PATH = Path(reopen.STEM + SOB)
TARGET = -8591.274414
EDITS = {
    SOB: reopen.MOVE,
    TED: "7d7de63754aa527292e9a9c94014db7aee4d95dc394a86225fe4be369a2def45",
    CPD: "df6aa7b673e25e6de9f92e4c11c3a6e426b2ad9a569dac74cf5799c06951daa8",
    GPD: "02d1f7437e99d6d68957185879d27e4b03fba69a61c8af592f4da677cab6ff06",
}
SHARED_PINS = {
    CPD_SHARED: "28ed26316f51055226a7a0898854563647d56f99a78bda5e5df3040b52e31118",
    GPD_SHARED: "59817aad6923c37c2a4415638d9b5d45dea8a75a58f9450871bda3278cd04b16",
}
SHARED_EDITS = {
    CPD_SHARED: "05780d6106b2e37f0e0835d79eb405a1f9f975e4fee1f12c59f8a12f2ff02db0",
    GPD_SHARED: "507f56d6b5b002df8c3cec76299888edc10bdd93e7895c346680c4fa74eaea96",
}


def stock(sample, *, shared=False):
    """Read four stock parts plus optional SHARED navigation; never stage, package or rename them."""
    folder = sample / "SampleMods/SkirmishTestMap/Data/Art/Maps"
    parts = {}
    for suffix in pins("shared-stock" if shared else "stock"):
        sub = {TED: "", SOB: "ServerObjects"}.get(suffix, "Passability")
        path = folder / sub / (reopen.STEM + suffix)
        parts[suffix] = path.read_bytes()
    return parts


def pins(mode):
    """Return a fresh suffix-to-SHA256 mapping for one variant."""
    require(mode in MODES, "bad quartet mode")
    if mode == "shared-stock":
        return {**reopen.PINS, **SHARED_PINS}
    if mode == "shared":
        return {**EDITS, **SHARED_EDITS}
    return {key: EDITS[key] if mode in ("combined", key.split(".")[-1]) else pin for key, pin in reopen.PINS.items()}


def _tile(data):
    mesh = Navigation(data).meshes.get(0)
    require(mesh is not None, "missing GPD mesh 0")
    tile = next((t for t in mesh.slots if t and t.key == TILE), None)
    require(tile is not None and len(tile.vertices) > VERTEX, "no GPD marker vertex")
    return tile


def verify(mode, parts):
    """Authenticate a quartet, including the vertex sign after any external compression."""
    expected = pins(mode)
    require(parts.keys() == expected.keys() and all(type(v) is bytes for v in parts.values()), "expected quartet bytes")
    require({k: identity(v)["sha256"] for k, v in parts.items()} == expected, "quartet pin mismatch")
    sign = -1 if mode in ("gpd", "combined", "shared") else 1
    for key in (GPD, GPD_SHARED) if mode in SHARED_MODES else (GPD,):
        z = _tile(parts[key]).vertices[VERTEX][1]
        require(z == 0 and copysign(1, z) == sign, "wrong GPD signed zero")


def build(mode, parts):
    """Transform only authenticated stock bytes. Return a new dict with the same suffixes."""
    expected = pins(mode)
    source = "shared-stock" if mode in SHARED_MODES else "stock"
    verify(source, parts)
    result = dict(parts)
    if expected[SOB] != reopen.PINS[SOB]:
        result[SOB] = Objects(PATH, parts[SOB]).move(3, "x", TARGET)
    if expected[TED] != reopen.PINS[TED]:
        result[TED] = Terrain(parts[TED]).tint(X, Y, 0, 255, 255)
    original = pins(source)
    for key in (CPD, CPD_SHARED):
        if key in expected and expected[key] != original[key]:
            result[key] = Passability(parts[key]).lower_ulp(X, Y)
    for key in (GPD, GPD_SHARED):
        if key in expected and expected[key] != original[key]:
            result[key] = Navigation(parts[key]).signed_zero(0, TILE, VERTEX)
    verify(mode, result)
    return result


def _navigation(plane, tile, point, shape):
    require(
        plane.movement.shape == shape
        and cell(shape, point) == (X, Y)
        and tile.header[18] <= point[0] < tile.header[21]
        and tile.header[20] <= point[1] < tile.header[23],
        "misaligned quartet",
    )
    return dict(
        primary=plane.primary[X, Y].tolist(),
        elevation=plane.secondary[X, Y, 1:].view("<f4").item(),
        tile=tile.key,
        vertex=tile.vertices[VERTEX],
    )


def _anchor(parts):
    objects = Objects(PATH, parts[SOB])
    ted = Terrain(parts[TED])
    shape = ted.shape[::-1]
    start = next(o for o in objects.doc["objects"] if o["id"].endswith("#3"))
    point = (TARGET, start["xyz"][1])
    low, high = objects.doc["bounds"]
    require(all(a < x < b for a, x, b in zip(low, point, high, strict=True)), "outside playable bounds")
    nav = _navigation(Passability(parts[CPD]), _tile(parts[GPD]), point, shape)
    result = dict(
        start=start["xyz"],
        cell=(X, Y),
        primary=nav["primary"],
        elevation=nav["elevation"],
        bgra=ted.bgra[Y, X].tolist(),
        tile=nav["tile"],
        vertex=nav["vertex"],
    )
    if GPD_SHARED in parts:
        tile = _tile(parts[GPD_SHARED])
        shared = _navigation(Passability(parts[CPD_SHARED]), tile, point, shape)
        centre = tuple((i + 0.5 - n / 2) * CELL_SIZE for i, n in zip((X, Y), shape, strict=True))
        at_target = triangles_at(tile, point)
        at_centre = triangles_at(tile, centre)
        require(
            any(i in at_centre and VERTEX in vertices for i, vertices in at_target.items()), "unlinked SHARED vertex"
        )
        shared.update(centre=centre, at_target=at_target, at_centre=at_centre)
        result["shared"] = shared
    return result


def _decoded(key, data):
    if key.endswith(".cpd"):
        return ch.decode(data, ch.PACKED)
    if key == TED:
        return Terrain(data).groups[1][0]
    return data


def _offsets(key, old, new):
    a, b = (np.frombuffer(_decoded(key, data), "u1") for data in (old, new))
    return np.flatnonzero(a != b).tolist()


def audit(sample, mode):
    """Report identities, registration and byte deltas, expanding only packed CPD and TED."""
    parts = stock(sample, shared=mode in SHARED_MODES)
    out = build(mode, parts)
    before, after = _anchor(parts), _anchor(out)
    if mode == "shared":
        require(after["start"][0] == TARGET and after["bgra"][:3] == [255, 255, 0], "missing SHARED target")
    return dict(
        mode=mode,
        before=before,
        after=after,
        layers={
            key: dict(
                before=identity(data),
                after=identity(out[key]),
                offsets=_offsets(key, data, out[key]) if data != out[key] else [],
            )
            for key, data in parts.items()
        },
    )
