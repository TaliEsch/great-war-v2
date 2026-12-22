"""Author the receiving side of an adjacent campaign field, before navigation is baked."""

import json
import re
from pathlib import Path
from xml.etree import ElementTree as ET

import numpy as np

from tools.maps import mapio, skirmish
from tools.maps.fields import deploy
from tools.maps.fort_grid import PERIOD, span
from tools.maps.grid import lattice
from tools.twwf import package
from tools.twwf.validation import integer, label, one, require, unique

from . import front, identity, route, scene, woods, zones
from .cpd import CELL_SIZE, RESERVE, RESERVE_LANE, Passability
from .sob import Objects
from .ted import BASE, STEP, Terrain

SOURCES = {"opening.ted", "next.ted", "CTRL.cpd", "CTRL.sob", "SHARED.sob"}
ROLES = {**skirmish.STARTS, **{key + "_000": role for key, role in skirmish.CLAIMS.items()}}
SECTORS = {k: "Capturable_Region_" + v for k, v in mapio.SECTORS.items()}


def recipe(raw, parts):
    """Check the complete donor inventory before opening any binary or XML."""
    doc = json.loads(raw, object_pairs_hook=unique)
    fields = {"pins", "leaf", "scene", "bounds", "home", "forward", "exits", "reserve", "north", "lanes"}
    require(isinstance(doc, dict), "advance document")
    sources = SOURCES
    if "sites" in doc:
        fields = fields - {"forward", "reserve", "lanes"} | {
            "sites",
            "edge",
            "woods",
            "lines",
            "split",
            "rear",
            "survey",
        }
        sources = sources | {"opening.cpd", "survey.tif", "paths.json"}
        if "magnets" in doc:
            fields.add("magnets")
        require(isinstance(doc.get("woods"), dict), "woods recipe")
        if "wet" in doc["woods"]:
            sources = sources | {"SHARED.cpd", "opening.sob"}
    require(doc.keys() == fields, "advance recipe")
    require(re.fullmatch("V2_[A-Z0-9_]+", label(doc["leaf"])), "invalid field name")
    require(parts.keys() == sources and all(type(v) is bytes for v in parts.values()), "field inputs")
    require({k: identity(v)["sha256"] for k, v in parts.items()} == doc["pins"], "field pins")
    if "sites" in doc:
        front.validate(doc)
        return doc
    require(doc["forward"].keys() == {"A", "B"} and doc["north"].keys() == {"X", "Y"}, "flag pairs")
    seam, _ = translated(doc)
    for x, y in doc["forward"].values():
        integer(x, *[bound[0] for bound in doc["bounds"]])
        integer(y, seam, -1)
    for x, y, bend in doc["north"].values():
        require(lattice(integer(x, -20000, 20000), integer(y, 1, 20000)) and integer(bend, -1, 1) != 0, "northern bend")
    return doc


def translated(spec):
    """Only accept old command and exit sites wholly inside the shared Y interval."""
    (west, low), (east, high) = spec["bounds"]
    shift = CELL_SIZE * integer(spec["scene"]["shift"], 1)
    require(shift % PERIOD[1] == 0 and low == -high and west == -east, "unaligned strip")
    sites = {"S": spec["home"], **spec["exits"]}
    require(spec["exits"] and all(re.fullmatch(r"[0-9]{3}", k) for k in spec["exits"]), "exit names")
    targets = {
        k: (integer(x, west, east - 1), integer(y, low + shift, high - 1) - shift) for k, (x, y) in sites.items()
    }
    require(len(set(targets.values())) == len(targets), "coincident sites")
    return high - shift, targets


def _claims(layer, seam):
    # Preserve the irregular neutral line. Reassign only the receiving half's existing claims.
    cells = layer.cells.copy()
    claims = {name: 1 << slot for name, slot in layer.slots.items() if name.startswith("Capturable_Region_")}
    require(claims.keys() == set(SECTORS.values()), "unexpected territorial labels")
    owners = cells & np.uint64(sum(claims.values()))
    require(not np.any(owners & (owners - 1)), "ambiguous claim")
    (west, south), (east, _) = layer.doc["bounds"]
    left, bottom = zones.cell(cells.T.shape, (west, south))
    right, top = zones.cell(cells.T.shape, (east, seam))
    area = np.s_[bottom:top, left:right]
    require(np.all(owners[area]), "unowned cell on strip")
    require(not np.any(owners[area] & ~(np.uint64(sum(claims[SECTORS[k]] for k in "SAB")))), "enemy claim on strip")
    cells[area] ^= owners[area]
    cells[area] |= claims[SECTORS["S"]]
    require(not np.any(owners[top:] & claims[SECTORS["S"]]), "home extends beyond strip")
    return cells


def _role(spec, name):
    code = name.removeprefix(skirmish.MAGNET + "_")
    if "magnets" in spec and name.startswith(skirmish.MAGNET + "_"):
        require(code in spec["magnets"], "unmapped magnet")
        return spec["magnets"][code]
    return code


def _water(layer, prior, scene_spec):
    # Copy just the water bit, not the old tactical claims or a slot number.
    require(prior.cells.shape == layer.cells.shape, "water grid")
    rim = scene_spec["rim"]
    shift = scene_spec["shift"]
    bit = np.uint64(1 << layer.slots[woods.WATER])
    other = np.uint64(1 << prior.slots[woods.WATER])
    source = prior.cells[rim + shift : -rim, rim:-rim] & other != 0
    wet = (layer.cells & bit) != 0
    wet[rim : -rim - shift, rim:-rim] = source
    return wet


def _paint(layer, spec, seam, water):
    cells = front.claims(layer, spec, seam, SECTORS) if "sites" in spec else _claims(layer, seam)
    if water is not None:
        bit = np.uint64(1 << layer.slots[woods.WATER])
        cells = (cells & ~bit) | (water * bit)
    layer.raw.text = cells.tobytes().hex().upper()


def _transform(layer, shared, spec, z, water=None):
    current = "sites" in spec
    if current:
        seam = spec["bounds"][1][1] - spec["scene"]["shift"] * CELL_SIZE
        values = front.sites(spec) | spec["exits"]
    else:
        seam, inherited = translated(spec)
        values = inherited | spec["forward"]
    rows = spec["scene"]
    join = scene.Join.for_grid(z.shape[0], rows)
    require(join.start == seam and join.stop == spec["bounds"][1][1], "bounds mismatch")
    root = layer.root
    group = mapio.group(root, "140")
    seen = set()

    def height(x, y):
        i, j = zones.cell(z.T.shape, (x, y))
        return float(z[j, i])

    for name, obj in list(mapio.objects(root)):
        role = _role(spec, name) if shared else ROLES[name]
        if shared and current and role in ("001", "004"):
            group.remove(obj)
            continue
        if role in values:
            require(role not in seen, "duplicate site")
            seen.add(role)
            point = values[role]
        else:
            x, y, _ = map(float, mapio.prop(obj, "POSITION_DATAPACK_CHUNK").text.split())
            if shared and name.startswith(skirmish.MAGNET + "_"):
                require(not current and (y < 0 or role in spec["lanes"]), "unexpected arrival")
            if shared and name.startswith(skirmish.MAGNET + "_") and y < 0:
                # Old rear band would cut through a surviving trench. Keep only the measured side arrivals.
                group.remove(obj)
                continue
            require(y >= seam, "prefab in receiving strip")
            if name.startswith("P_"):
                # The new end's destructible wire and sandbags follow the same terrain warp as TED scenery.
                if y < join.resume:
                    require(y >= seam + join.offset, "prop crosses seam")
                    target = join.move(y)
                    position = one(obj, './/MicroChunk[@Name="POSITION_DATAPACK_CHUNK"]/*')
                    offset = one(obj, './/MicroChunk[@Name="Z_OFFSET_DATAPACK_CHUNK"]/*')
                    position.text = f"{x:.6f} {target:.6f} {height(x, target) + 0.01:.6f}"
                    offset.text = "0.010000"
                continue
            point = (x, y)
        mapio.position(obj, name, point, height)
    controls = set(ROLES.values()) if current else {"S", "A", "B"}
    require(seen == (spec["exits"].keys() if shared else controls), "missing site")
    if shared:
        _paint(layer, spec, seam, water)
    for key, value in (
        ("NAME", layer.path.stem),
        ("DESC", layer.path.stem),
        ("SOB_NAME", layer.path.name),
        ("TED_NAME", spec["leaf"] + ".ted"),
    ):
        one(root, f'.//MicroChunk[@Name="SOB_INSTANCE_DATA_{key}_MICROCHUNK"]/String').text = value
    result = ET.tostring(root, encoding="UTF-8", xml_declaration=True, short_empty_elements=False)
    return Objects(layer.path, result)


def draft(raw, parts):
    """Build only source layers, never a substitute navigation mesh."""
    spec = recipe(raw, parts)
    old = Terrain(parts["opening.ted"])
    survey = (doc, parts["survey.tif"], parts["paths.json"]) if (doc := spec.get("survey")) is not None else None
    data = scene.advance(old, Terrain(parts["next.ted"]), spec["scene"], survey)
    field = Terrain(data)
    z = field.heights[BASE].astype("<f4") * np.float32(STEP)
    dry = Passability(parts["CTRL.cpd"])
    require(not dry.primary[:, :, RESERVE_LANE].any(), "expected dry control")
    control = dry.with_elevations(z)
    water = None
    layers = {key: Objects(Path(spec["leaf"] + "_" + key), parts[key]) for key in ("CTRL.sob", "SHARED.sob")}
    if "sites" in spec:
        reserve = front.ring(field.shape, spec)
        if "wet" in spec["woods"]:
            prior = Objects(Path("opening.sob"), parts["opening.sob"])
            water = _water(layers["SHARED.sob"], prior, spec["scene"])
        movement, brush, tinted = woods.extend(field, parts, spec, reserve, water)
        if tinted is not None:
            data = tinted
        shared = Passability(control).ground(movement, brush, reserve)
    else:
        shared = control
        for box in spec["reserve"]:
            shared = Passability(shared).reserve(*box)
    result = {"next.ted": data, "CTRL.cpd": control, "SHARED.cpd": shared}
    for role in ("CTRL", "SHARED"):
        key = role + ".sob"
        layer = layers[key]
        require(layer.cells.shape == field.shape and layer.doc["bounds"] == spec["bounds"], "field frame")
        result[key] = _transform(layer, role == "SHARED", spec, z, water).serialize()
    return result


def _lane(shared, plane, start, lane):
    role, dx, dy = lane
    require(abs(integer(dx, -1, 1)) + abs(integer(dy, -1, 1)) == 1, "arrival direction")
    x, y = start
    (left, low), (right, high) = shared.doc["bounds"]
    key = SECTORS[role]
    # Inspect every cell from the magnet to the first free exit cell, never beyond the playable edge.
    while left <= x < right and low <= y < high:
        i, j = zones.cell(plane.movement.shape, (x, y))
        require(int(shared.cells[j, i]) & (1 << shared.slots[key]), "wrong exit territory")
        require(not plane.movement[i, j], "blocked arrival")
        value = plane.primary[i, j, RESERVE_LANE]
        if value == 0:
            require((x, y) != start, "magnet outside reserve")
            return x, y
        require(value == RESERVE, "unexpected reserve")
        x += dx * CELL_SIZE
        y += dy * CELL_SIZE
    raise ValueError("no inside exit")


def _sites(spec, control, shared, plane):
    controls = unique((ROLES[o["name"]], tuple(o["xyz"][:2])) for o in control.doc["objects"] if o["type"] != "SPAWNER")
    current = "sites" in spec
    if current:
        prior = {k: tuple(v) for k, v in spec["exits"].items()}
        seam = spec["bounds"][1][1] - spec["scene"]["shift"] * CELL_SIZE
        require(controls == {k: tuple(v) for k, v in front.sites(spec).items()}, "changed anchor")
        front.verify(shared.cells.shape, spec, controls)
        expected = front.claims(shared, spec, seam, SECTORS)
        require(np.array_equal(expected, shared.cells), "changed claims")
        require(
            np.array_equal(plane.primary[:, :, RESERVE_LANE].T, RESERVE * front.ring(shared.cells.shape, spec)),
            "changed ring",
        )
        front.measure(shared, plane, spec, controls, SECTORS)
    else:
        seam, prior = translated(spec)
        require(set(controls) == set(ROLES.values()) and controls["S"] == prior["S"], "command shifted")
    for key, centre in controls.items():
        require(key == "S" or centre[1] >= seam, "flag or enemy in shared strip")
        for point in [centre, *span(centre)] if key in "NS" else [centre]:
            route.clear(shared, plane, point, SECTORS[key])
    magnets = unique(
        (_role(spec, o["name"]), tuple(o["xyz"][:2])) for o in shared.doc["objects"] if o["type"] == skirmish.MAGNET
    )
    lanes = front.LANES if current else spec["lanes"]
    require(magnets.keys() == lanes.keys(), "missing reinforcement lane")
    for tag, centre in magnets.items():
        lane = lanes[tag]
        if current:
            require(centre == prior[tag], "moved entrance")
        elif tag in prior:
            require(centre == prior[tag] and lane[0] == "S", "changed arrival")
        else:
            require(centre[1] >= seam and lane[0] in ("X", "Y", "N"), "extra arrival")
        _lane(shared, plane, centre, lane)


def layouts(spec, layers, size, *, south=None):
    """Refuse a blocked or misplaced roster. No new entrenchment inside the inherited ground."""

    def objects(role):
        name = role + ".sob"
        return Objects(Path(spec["leaf"] + "_" + name), layers[name])

    if "sites" in spec:
        front.validate(spec)
    control, shared = objects("CTRL"), objects("SHARED")
    plane = Passability(layers["SHARED.cpd"])
    lanes = front.LANES if "sites" in spec else spec["lanes"]
    forward = spec["sites"] if "sites" in spec else spec["forward"]
    flags, _, _, obstacles = route.anchors(control, shared, plane, len(ROLES) + len(lanes))
    require(shared.doc["bounds"] == spec["bounds"] and all(flags[k] == forward[k] for k in "AB"), "wrong field")
    _sites(spec, control, shared, plane)
    starts = spec["north"]
    if south is not None:
        require(
            isinstance(south, dict) and south.keys() == {"A", "B"} and starts.keys() == {"X", "Y"}, "wrong paid offers"
        )
        route.runs(south)
        starts = starts | south
        seam = spec["bounds"][1][1] - spec["scene"]["shift"] * CELL_SIZE
        for run in south.values():
            require(
                all(y >= seam for *_, points in route.pieces(size, "S", run) for _, y in points),
                "offer on previous ground",
            )
    return route.templates(starts, spec["leaf"], size, (shared, plane, obstacles))


def baked(folder, raw, layout, src, *, south=None):
    """Verify one six-file campaign export and recheck all sites on the actual editor layers."""
    spec = json.loads(layout, object_pairs_hook=unique)
    stem = label(spec["leaf"])
    require(re.fullmatch(r"V2_[A-Z0-9_]+", stem), "bad campaign field")
    pins = json.loads(raw, object_pairs_hook=unique)
    suffixes = (".ted", ".tga", "_CTRL.sob", "_SHARED.sob", "_SHARED.cpd", "_SHARED.gpd")
    require(isinstance(pins, dict) and pins.keys() == {stem + ext for ext in suffixes}, "campaign layers")
    require(all(re.fullmatch("[a-f0-9]{64}", label(pin)) for pin in pins.values()), "layer digest")
    assets = route.art(folder, pins)
    layers = {name: assets[mapio.asset(stem + "_" + name)] for name in ("CTRL.sob", "SHARED.sob", "SHARED.cpd")}
    return assets | layouts(spec, layers, deploy.reference(src), south=south)


def _strips(spec):
    groups = [[], []]
    east, north = spec["bounds"][1]
    for key, (role, dx, dy) in front.LANES.items():
        x, y = spec["exits"][key]
        inside = east - spec["edge"] * CELL_SIZE if dx else north - front.STOCK_MARGIN
        reach = -inside - x * dx - y * dy
        values = [integer(v, -20000, 20000) for v in (x, y, dx, dy, reach, (east if dx else north) - inside - reach)]
        require(reach > 0 and values[-1] >= 0, "outside arrival strip")
        groups[int(role in "NXY")].append(values)
    return "," + json.dumps(groups).replace("[", "{").replace("]", "}")


def battle(rev, folder, src):
    """Run a six-layer campaign field with regular skirmish prices and both commanders."""
    card, words = "Data/XML/V2_Flank.xml", "Data/Text/V2_Flank.tsv"
    base = "maps/ornes/"
    path = base + "advance.json"
    pins = base + "battle.json"
    starts = base + "south.json"
    data = package.snapshot(
        rev,
        [
            path,
            pins,
            starts,
            route.READER,
            route.VISITOR,
            route.TEMPLATE,
            "mod/" + card,
            "mod/" + words,
            "mod/" + package.META,
        ],
    )
    south = json.loads(data[starts], object_pairs_hook=unique)
    spec = json.loads(data[path], object_pairs_hook=unique)
    files = baked(folder, data[pins], data[path], src, south=south)
    args = [spec["leaf"], "0", "0", "0"]
    return files | route.script(data, args, card, words, _strips(spec)), args
