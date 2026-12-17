"""Reproduce the isolated Bourlon movement experiment from authenticated inputs."""

import tempfile
import zlib
from pathlib import Path

import numpy as np

from tools.maps import mapio
from tools.twwf.validation import require

from . import identity
from .ch import PAIR, first_part
from .cpd import META, Passability

PATCH_SIZE, PATCH = mapio.MODEL["recipes"]["bourlon/traffic"]["layer"]["cpd"]
SHARED = mapio.STEM + "_SHARED.cpd"


def baseline():
    """Read only the independently staged W20 SHARED plane."""
    with tempfile.TemporaryDirectory(dir=mapio.DROPS, prefix="cpd-") as root:
        folder = Path(root) / "checkpoint"
        mapio.checkpoint(mapio.DROP, archive=folder)
        paths = mapio.checkpoint(folder)
        (source,) = (p for p in paths if p.name == SHARED)
        data = source.read_bytes()
        require(identity(data)["sha256"] == paths[source], "checkpoint changed")
        return data, {p.name: dict(bytes=p.stat().st_size, sha256=h) for p, h in paths.items()}


def _profile(data, plane):
    fields, part, raw = first_part(data)
    offset = META.size
    chunks = []
    for tag, cells in [(4, plane.primary), (3, plane.secondary)]:
        offset += PAIR.size
        chunks.append(dict(offset=offset, tag=tag, shape=cells.shape, masks=cells.max(axis=(0, 1)).tolist()))
        offset += cells.nbytes
    return dict(**identity(data), check=fields[2], zlib=zlib.compress(raw) == part, chunks=chunks), raw


def compare(path):
    """Locate changed record lanes and test additive and CRC32 differences."""
    source, pins = baseline()
    plane = Passability(source)
    predicted = plane.paint(272, 460, 312, 513)
    require(len(predicted) == PATCH_SIZE and identity(predicted)["sha256"] == PATCH, "patchb prediction failed")
    patch = path.read_bytes()
    require(patch == predicted, "not W26 patchb")
    before, original = _profile(source, plane)
    after, edited = _profile(patch, Passability(patch))
    delta = np.frombuffer(original, "u1") ^ np.frombuffer(edited, "u1")
    planes = []
    for chunk in before["chunks"]:
        start = chunk["offset"]
        size = np.prod(chunk["shape"])
        changes = delta[start : start + size].reshape(chunk["shape"])
        indices = np.argwhere(changes)
        if len(indices):
            positions = np.flatnonzero(changes) + start
            planes.append(
                dict(
                    tag=chunk["tag"],
                    low=indices.min(axis=0).tolist(),
                    high=indices.max(axis=0).tolist(),
                    old=np.unique(np.frombuffer(original, "u1")[positions]).tolist(),
                    new=np.unique(np.frombuffer(edited, "u1")[positions]).tolist(),
                )
            )
    return dict(
        pins=pins,
        predicted=identity(predicted),
        one_cell=identity(plane.paint(272, 460, 273, 461)),
        before=before,
        after=after,
        count=int(np.count_nonzero(delta)),
        planes=planes,
        check_xor=hex(before["check"] ^ after["check"]),
        crc_xor=hex(zlib.crc32(original) ^ zlib.crc32(edited)),
        check_delta=hex((after["check"] - before["check"]) % (1 << 32)),
    )
