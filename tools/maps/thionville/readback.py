"""Reconcile four native saves and restore only the two vectors lost to Save As."""

from hashlib import sha256

from tools.maps import mapio
from tools.maps.mapformat import identity
from tools.maps.mapformat.mesh_diff import compare_gpd
from tools.maps.mapformat.sob import Objects
from tools.maps.skirmish import MAGNET, PLAYABLE_X, PLAYABLE_Y
from tools.twwf.validation import one, require

from .author import DRY, MAPS, NAME, NAMES, TITLE, WORK, dry, lattice
from .plan import windows
from .reserve import band
from .territory import at, paint

DEFAULT = ((-PLAYABLE_X, -PLAYABLE_Y), (PLAYABLE_X, PLAYABLE_Y))


def restore(doc, bounds):
    """Replace two Vector3 spans, leaving every byte outside their values alone."""
    require(doc.doc["bounds"] == [list(pair) for pair in DEFAULT], "unexpected editor bounds")
    raw = doc.serialize()
    changes = []
    for key, (x, y) in zip(("MIN", "MAX"), bounds, strict=True):
        node = one(doc.root, f'./Chunk/MicroChunk[@Name="GameModeClass::MAP_{key}_BOUNDS_CHUNK"]/Vector3')
        require(node.text.split()[-1] == "0.000000", "unexpected bounds height")
        left, right = doc.spans[node]
        changes.append((left, right, f"{x:.6f} {y:.6f} 0.000000".encode()))
    for left, right, new in sorted(changes, reverse=True):
        raw = raw[:left] + new + raw[right:]
    updated = Objects(doc.path, raw)
    require(
        updated.doc == {**doc.doc, "sha256": sha256(raw).hexdigest(), "bounds": [list(pair) for pair in bounds]},
        "changed objects",
    )
    return updated.serialize()


def _read(path):
    mapio.private(path, False)
    return path.read_bytes()


def _layer(label, window, *, shared):
    name = label.lower()
    job = name + ("ground" if shared else "control")
    tag = name + ("save" if shared else "control")
    run = mapio.readback(WORK, "thionville", "df-" + tag, job, verify_images=True)
    print(job, "peak mC", max(mapio.temperatures((run / "console").read_text(errors="replace").splitlines())))
    suffix = "SHARED" if shared else "CTRL"
    path = MAPS / f"{TITLE}_{label}_{suffix}.sob"
    roles = {key: point for key, point in window["anchors"].items() if key.startswith(MAGNET) == shared}
    doc = Objects(path, _read(path))
    print(path.name, doc.doc["bounds"], doc.doc["regions"])
    mapio.inventory(path, roles, NAMES if shared else [], lattice=lattice)
    for key, expected in (("SOB_NAME", path.name), ("TED_NAME", TITLE + ".ted")):
        require(mapio.prop(doc.root, "SOB_INSTANCE_DATA_" + key + "_MICROCHUNK").text == expected, key)
    if shared:
        print("witness", at(doc.root, *window["witness"]))
        original = doc.raw.text
        paint(doc.root, window["zones"])
        require(doc.raw.text == original, "editor changed claims")
    sob = restore(doc, window["bounds"])
    dry_grid = _read(DRY.with_suffix(".cpd"))
    grid = _read(path.with_suffix(".cpd"))
    require(grid == (band(dry_grid, window["bounds"]) if shared else dry_grid), "changed CPD")
    mesh = _read(path.with_suffix(".gpd"))
    source = DRY.with_suffix(".gpd")
    mapio.private(source, False)
    diff = compare_gpd(source, path.with_suffix(".gpd"))
    require(diff["after"] == identity(mesh), "changed during readback")
    changes = diff["meshes"]
    require(changes and not any(record["metadata"] for record in changes.values()), "unexpected mesh metadata")
    geometry = {k for k, v in changes.items() if v["removed"] or v["added"] or v["nonlink"]}
    require({0, 13, 14, 16, 18, 19} <= geometry if shared else not geometry, "wrong navigation rebake")
    return {path.name: sob, path.with_suffix(".cpd").name: grid, path.with_suffix(".gpd").name: mesh}


def assets():
    """Return payloads for private review, not a package or proof of runtime clipping."""
    dry()
    terrain = MAPS / (TITLE + ".ted")
    data = _read(terrain)
    require(data == _read(DRY.with_name(NAME + ".ted")), "changed terrain")
    result = {terrain.name: data}
    for label, window in zip(("RIDGE", "VALE"), windows(), strict=True):
        for shared in (False, True):
            result.update(_layer(label, window, shared=shared))
    return result


if __name__ == "__main__":
    for name, payload in assets().items():
        print(name, len(payload), sha256(payload).hexdigest())
