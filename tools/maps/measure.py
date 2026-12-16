"""Wall-clock CLI checks. Original controls by default; --game PRIVATE_COPY adds shipped samples."""

import argparse
import json
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path

EXPECTED_FILES = 2


HERE = Path(__file__).resolve().parent


def check(label, expected, *args):
    times = []
    for _ in range(5):
        start = time.perf_counter_ns()
        p = subprocess.run(
            [sys.executable, HERE / "mapgate.py", *args], check=False, stdout=subprocess.PIPE, timeout=10
        )
        times.append((time.perf_counter_ns() - start) / 1e6)
        report = json.loads(p.stdout)
        if p.returncode != expected:
            raise SystemExit(f"{label}: unexpected result: {report['gate']}")
    print(
        f"{label}: {report['gate']['status']}, median {statistics.median(times):.3f} ms, "
        f"min {min(times):.3f}, max {max(times):.3f}"
    )
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game", type=Path)
    args = parser.parse_args()
    fork = HERE / "fixtures/fork.json"
    check("fork", 0, "graph", fork)
    with tempfile.TemporaryDirectory() as folder:
        file = Path(folder) / "graph.json"
        d = json.loads(fork.read_text())
        d["edges"][2]["cost"] = 9
        file.write_text(json.dumps(d))
        check("detour", 1, "graph", file)
        # Worst shape for repeated deletions: a single long chain.
        d["nodes"] = [dict(d["nodes"][2], id=str(i), x=i) for i in range(512)]
        d["nodes"][0]["spawn"] = "allied"
        d["nodes"][-1]["spawn"] = "central"
        d["nodes"][256]["objective"] = "centre"
        d["edges"] = [dict(a=str(i), b=str(i + 1)) for i in range(511)]
        file.write_text(json.dumps(d))
        check("chain", 1, "graph", file)
    if not args.game:
        return
    root = args.game
    sample = root / "SampleMods/SkirmishTestMap/Data"
    phases = root / "TerrainEditorData/ModSampleFiles/MyNewMap_01_00"
    for base in [sample, phases / "Phase01Mod_Data", phases / "Phase02Mod_Data"]:
        files = sorted((base / "Art/Maps/ServerObjects").glob("*.sob"))
        if len(files) != EXPECTED_FILES:
            raise SystemExit(f"expected two sample files in {base}")
        r = check(base.name, 3, "sob", *files)
        print("  objects:", [len(d["objects"]) for d in r["editor"]], "missing:", r["gate"]["missing"])
    r = check("woods", 3, "woods", root)
    print(
        "  templates:",
        len(r["templates"]),
        "positions:",
        sum(t["count"] for t in r["templates"]),
        "map names:",
        len(r["maps_names"]),
        "missing:",
        r["gate"]["missing"],
    )


if __name__ == "__main__":
    main()
