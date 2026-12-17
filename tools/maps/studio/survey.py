"""Read-only W2 screen on saved XML + provisional corridor graph, not a navmesh."""

if __name__ == "__main__" and not __package__:
    from _cli import as_module

    as_module(__file__)

import json

from tools.maps.editor import editor, read_sob
from tools.maps.studio.bellicourt import CTRL, ROLES, TITLE
from tools.maps.studio.verify import MAPS, WORK, field, require

EXPECTED_OBJECTS = 15
WEST_MAGNETS = 5


# ID suffix -> assumed change of lateral reserve, conditional on territory transfer.
CASES = {
    "opening": (None, None),
    "deck-out": ("Bridge", None),
    "shoulders": (None, None),
    "station-out": ("Station", None),
    "village-out": ("Village", None),
    "station-flips": (None, (1, "central")),
    "village-flips": (None, (7, "allied")),
    "bridge-flips": (None, (8, "allied")),
    "station-contested": ("Station", (1, None)),
}


def layers(docs, case):
    blocked, switch = CASES[case]
    by_name = {o["name"]: o for d in docs for o in d["objects"] if o["type"] != "SPAWNER"}
    require(
        len(by_name) == EXPECTED_OBJECTS
        and all(by_name[k]["xyz"][:2] == list(xy) for roles in ROLES.values() for k, xy in roles.items()),
        "object drift",
    )
    raster = field.encode(field.relief())
    graph = field.graph(raster)
    graph.update(
        name=f"{TITLE} {case}",
        scope="partial",
        units="game",
        files={d["file"]: d["sha256"] for d in docs},
        provenance=dict(geometry="Saved SOB XY plus designed corridor bends", height="Design PNG; no live sampling"),
        notes="Provisional straight routes and assumed sides. No live exits. "
        "All southern lips share one surface. W2 alternatives to Bridge are not independent.",
        inactive={},
    )
    # The two dry crossings remain independent of control. Removing the four
    # links to a location is harsher than merely losing ownership there.
    if blocked:
        graph["edges"] = [e for e in graph["edges"] if blocked not in (e["a"], e["b"])]
    for n in graph["nodes"]:
        n.pop("spawn", None)
        if "objective" in n:
            (ref,) = [by_name[k] for k, p in ROLES[CTRL].items() if p == (n["x"], n["y"])]
            del n["x"], n["y"]
            n["anchor"] = ref["id"]
    for i, key in enumerate(ROLES["SHARED"]):
        ref = by_name[key]
        flank, side = ("W", "allied") if i < WEST_MAGNETS else ("E", "central")
        if switch and i == switch[0]:
            side = switch[1]
            if not side:
                graph["inactive"][ref["id"]] = "contested reserve assumed unavailable"
                continue
        # Start *on* the marker. Never supply a guessed verified_exit offset.
        name = "M" + str(i)
        graph["nodes"].append(dict(id=name, spawn=side, anchor=ref["id"], height=ref["xyz"][2]))
        target = ["Station_N", "Station", "Village", "Bridge", "Bridge_S"][i % 5]
        graph["edges"].append(dict(a=name, b=flank + "_" + target))
    if case == "shoulders":
        # Two model risks in the central pocket: the straight southern
        # approach brushes the HQ, but reserves need not funnel via a single
        # staging anchor. Compare a wide southern turn and a northern diagonal.
        for i, flank, sign in [(1, "W", -1), (6, "E", 1)]:
            bend = flank + "_Wide"
            x, y = sign * 10200, -2100
            col, row = field.pixel(x, y)
            z = field.LOW + int(raster[row, col]) * (field.HIGH - field.LOW) / 255
            graph["nodes"].append(dict(id=bend, x=x, y=y, height=round(z, 2)))
            graph["edges"].remove(dict(a=flank + "_Village", b=flank + "_Village_S"))
            for start, end in [
                (flank + "_Village", bend),
                (bend, flank + "_Village_S"),
                ("M" + str(i), flank + "_Village_N"),
            ]:
                graph["edges"].append(dict(a=start, b=end))
    return graph


def main():
    require(MAPS.resolve() == MAPS and not WORK.stat().st_mode & 0o077, "use private clone")
    out = WORK / "survey"
    out.mkdir(exist_ok=True)
    require(out.resolve() == out, "unsafe path")
    paths = [MAPS / f"{TITLE}_{layer}.sob" for layer in ROLES]
    docs = [read_sob(f) for f in paths]
    for case, (blocked, _) in CASES.items():
        data = layers(docs, case)
        report = editor(paths, data)
        for kind, value in [("layers", data), ("w2", report)]:
            (out / f"{case}.{kind}.json").write_text(json.dumps(value, indent=2) + "\n")
        print(case, report["nodes"], report["edges"], report["gate"]["status"])
        require(report["gate"]["status"] == "incomplete", "unexpected status")
        for target, sides in report["objectives"].items():
            for s, v in sides.items():
                cost = v["cost"]
                require((cost is None) == (target == "V2_QC_" + str(blocked).upper()), "wrong disruption")
                print(target, s, round(cost) if cost else None, v.get("choice"), v.get("path"))


if __name__ == "__main__":
    main()
