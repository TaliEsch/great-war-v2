"""Retain the occupied water region, including shallow beds absent from terrain heights."""

import json
from pathlib import Path

import numpy as np

from tools.twwf.validation import integer, require, unique

from . import banks, finish, ford, sob, streams, woods
from .command_grade import _one, _records
from .ted_content import _name, fields

GRID_TYPES = {8032013: "<u4", 8032016: "<u8"}


def _binary(data, shape):
    grid = _one(_records(data), 6000, 8032011)
    size = fields(_one(grid, 8032012))
    require(tuple(int.from_bytes(size[key], "little") for key in (1, 0)) == shape, "stock region shape")
    slots = unique(
        (_name(_one(row, 8032112)), int.from_bytes(fields(_one(row, 8032111))[0], "little"))
        for _, row in _one(grid, 8032014)
    )
    if woods.WATER not in slots:
        return np.zeros(shape, bool)
    ((tag, raw),) = [(tag, value) for tag, value in grid if tag in GRID_TYPES]
    cells = np.frombuffer(raw, dtype=GRID_TYPES[tag]).reshape(shape)
    bit = integer(slots[woods.WATER], 0, cells.itemsize * 8 - 1)
    return (cells & (1 << bit)) != 0


def _xml(path, shape):
    layer = sob.Objects(path, path.read_bytes())
    require(layer.cells.shape == shape, "wrong water region shape")
    return (layer.cells & (1 << layer.slots[woods.WATER])) != 0


def _parent(layout, path, shape):
    if path.suffix == ".TED":
        shared = finish.shared(layout["previous_map"], layout)
        return _binary(path.with_name(shared + ".SOB").read_bytes(), shape), {}
    info = json.loads((path.parent / finish.META).read_bytes())
    water = _xml(path.with_name(path.stem + "_SHARED.sob"), shape)
    if "land" in info:
        # An existing baked map has an authoritative region but no paper survey.
        return water, None
    paper = path.parents[1] / "input" / (info["map_id"] + ".json")
    survey = json.loads(paper.read_bytes())
    require(survey["map_id"] == layout["previous_map"], "wrong water survey")
    return water, survey


def _shallows(layout, paper, mouth):
    if "fresh_shallows" in layout:
        require(layout["fresh_shallows"] is True and paper and not mouth.any(), "expected dry generated mouth")
        return True
    return paper is None or mouth.any()


def _initial(layout, shape):
    require("fresh_shallows" not in layout, "no generated parent")
    require(layout["initial_shallows"] is True and not layout["depth"], "expected first field")
    shallow = ford.shallow(layout["streams"], shape)
    require(shallow.any(), "missing initial shallows")
    return shallow


def surface(layout, old, wet):
    """Never infer the captured area from the new map's water plane."""
    if "initial_shallows" in layout:
        require(not old.prior, "expected first field")
        return wet | _initial(layout, wet.shape)
    if not old.prior:
        require("fresh_shallows" not in layout, "no generated parent")
        return wet
    inherited, paper = _parent(layout, old.prior, wet.shape)
    result = wet.copy()
    rim, _, _ = finish.span(
        layout, dict(seam_row=old.count, attack_direction=layout.get("attack_direction", "north")), wet.shape[0]
    )
    mouth = finish.seen(inherited, old.south)[old.shift + old.count - 1, rim:-rim]
    if _shallows(layout, paper, mouth):
        result |= ford.shallow(layout.get("streams", ()), wet.shape)
    return old.copy(result, inherited)


def review(folder, layout, meta):
    """Read the actual finished cells back; check paper bends and both sides of the join."""
    stop = meta["seam_row"]
    if "initial_shallows" in layout:
        require(not stop, "expected first field")
        shape = tuple(meta["shape"])
        final = _xml(folder / (meta["leaf"] + "_SHARED.sob"), shape)
        missing = _initial(layout, shape) & ~final
        report = streams.trace(layout, meta, None)
        report["missing_shallows"] = int(missing.sum())
        report["failed"] |= bool(missing.any())
        return report
    if not stop:
        require("fresh_shallows" not in layout, "no generated parent")
        return streams.trace(layout, meta, None)
    shape = tuple(meta["shape"])
    rim, _, shift = finish.span(layout, meta, shape[0])
    forward = meta["attack_direction"] == "north"
    prior, paper = _parent(layout, Path(meta["parent_ted_path"]), shape)
    final = _xml(folder / (meta["leaf"] + "_SHARED.sob"), shape)
    inherited = finish.seen(prior, forward)[shift : shift + stop]
    columns = slice(rim, -rim)
    mouth = inherited[-1, columns]
    # Stock has no paper geometry. Only admit captured lines if the
    # actual shared region reaches the join. Generated bends still bind.
    if paper == {} and mouth.any():
        paper = None
    report = streams.trace(layout, meta, paper)
    view = finish.seen(final, forward)
    changed = np.count_nonzero(inherited != view[:stop])
    report["changed_cells"] = int(changed)
    report["failed"] |= bool(changed)
    if _shallows(layout, paper, mouth):
        # Compare the actual mouth widths, not just the nearest line centre.
        measured = ford.shallow(layout.get("streams", ()), shape)
        marked = finish.seen(measured, forward)
        missing = marked[stop:, columns] & ~view[stop:, columns]
        # The occupied region carries the broad channel too. Compare its full
        # surveyed mouth here; river.check verifies the new bed, minus causeways.
        if "river" in layout:
            for reach in banks.reaches(layout):
                if reach.get("movement") == "Pit":
                    measured |= ford._water(ford._axes(shape), reach, 4)
        missed = mouth != finish.seen(measured, forward)[stop - 1, columns]
        report.update(mouth_errors=int(missed.sum()), missing_shallows=int(missing.sum()))
        report["failed"] |= bool(missed.any() or missing.any())
    return report
