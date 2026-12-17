"""Reproducible Skirmish CTRL carriage probes, not proofs of consumption."""

from math import copysign
from pathlib import Path

import numpy as np

from tools.twwf.validation import require

from . import ch, identity, reopen
from .cpd import Passability
from .gpd import Navigation
from .sob import Objects
from .ted import Terrain
from .zones import cell

TED = ".ted"
CPD = "_ALLIED_CTRL.cpd"
GPD = "_ALLIED_CTRL.gpd"
SOB = "_ALLIED_CTRL.sob"
MODES = ("stock", "sob", "ted", "cpd", "gpd", "combined")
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


def stock(sample):
    """Read the four stock parts; never stage, package or rename them."""
    folder = sample / "SampleMods/SkirmishTestMap/Data/Art/Maps"
    parts = {}
    for suffix in reopen.PINS:
        sub = {TED: "", SOB: "ServerObjects"}.get(suffix, "Passability")
        path = folder / sub / (reopen.STEM + suffix)
        parts[suffix] = path.read_bytes()
    return parts


def pins(mode):
    """Return a fresh suffix-to-SHA256 mapping for one variant."""
    require(mode in MODES, "bad quartet mode")
    return {key: EDITS[key] if mode in ("combined", key.split(".")[-1]) else pin for key, pin in reopen.PINS.items()}


def _tile(parts):
    mesh = Navigation(parts[GPD]).meshes[0]
    return next(t for t in mesh.slots if t and t.key == TILE)


def verify(mode, parts):
    """Authenticate a quartet, including the vertex sign after any external compression."""
    expected = pins(mode)
    require(parts.keys() == expected.keys() and all(type(v) is bytes for v in parts.values()), "expected quartet bytes")
    require({k: identity(v)["sha256"] for k, v in parts.items()} == expected, "quartet pin mismatch")
    z = _tile(parts).vertices[VERTEX][1]
    sign = -1 if mode in ("gpd", "combined") else 1
    require(z == 0 and copysign(1, z) == sign, "wrong GPD signed zero")


def build(mode, parts):
    """Transform only authenticated stock bytes. Return a new dict with the same four suffixes."""
    expected = pins(mode)
    verify("stock", parts)
    result = dict(parts)
    if expected[SOB] != reopen.PINS[SOB]:
        result[SOB] = Objects(PATH, parts[SOB]).move(3, "x", TARGET)
    if expected[TED] != reopen.PINS[TED]:
        result[TED] = Terrain(parts[TED]).tint(X, Y, 0, 255, 255)
    if expected[CPD] != reopen.PINS[CPD]:
        result[CPD] = Passability(parts[CPD]).lower_ulp(X, Y)
    if expected[GPD] != reopen.PINS[GPD]:
        result[GPD] = Navigation(parts[GPD]).signed_zero(0, TILE, VERTEX)
    verify(mode, result)
    return result


def _anchor(parts):
    objects = Objects(PATH, parts[SOB])
    cpd = Passability(parts[CPD])
    ted = Terrain(parts[TED])
    start = next(o for o in objects.doc["objects"] if o["id"].endswith("#3"))
    point = (TARGET, start["xyz"][1])
    tile = _tile(parts)
    low, high = objects.doc["bounds"]
    require(all(a < x < b for a, x, b in zip(low, point, high, strict=True)), "outside playable bounds")
    require(
        cell(cpd.movement.shape, point) == (X, Y)
        and tile.header[18] <= TARGET < tile.header[21]
        and tile.header[20] <= point[1] < tile.header[23],
        "misaligned quartet",
    )
    return dict(
        start=start["xyz"],
        cell=(X, Y),
        primary=cpd.primary[X, Y].tolist(),
        elevation=cpd.secondary[X, Y, 1:].view("<f4").item(),
        bgra=ted.bgra[Y, X].tolist(),
        tile=tile.key,
        vertex=tile.vertices[VERTEX],
    )


def _decoded(key, data):
    if key == CPD:
        return ch.decode(data, ch.PACKED)
    if key == TED:
        return Terrain(data).groups[1][0]
    return data


def _offsets(key, old, new):
    a, b = (np.frombuffer(_decoded(key, data), "u1") for data in (old, new))
    return np.flatnonzero(a != b).tolist()


def audit(sample, mode):
    """Report identities, registration and byte deltas, expanding only packed CPD and TED."""
    parts = stock(sample)
    out = build(mode, parts)
    return dict(
        mode=mode,
        before=_anchor(parts),
        after=_anchor(out),
        layers={
            key: dict(
                before=identity(data),
                after=identity(out[key]),
                offsets=_offsets(key, data, out[key]) if data != out[key] else [],
            )
            for key, data in parts.items()
        },
    )
