"""Offline migration oracle. Run in separate archived trees; see workers/W83-report.md."""

import json
import subprocess
import sys
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

from tools.maps.bourlon2 import build
from tools.maps.mapio import DROPS, private
from tools.maps.studio import bundle, scenery, survey
from tools.maps.topology import require
from tools.twwf.package import checksums, digest
from tools.twwf.sim import write

INCOMPLETE = 3
KIT = Path("kit")
SOURCE = "tools/maps/cambrai/bourlon.py"
REPLACEMENT = [
    "maps/cambrai/relief.json",
    "tools/maps/mapformat/design.py",
    "tools/maps/mapformat/cpd.py",
    "tools/maps/mapio.py",
]


def generate(out, legacy):
    inputs = out / "inputs"
    if legacy:
        for script in ("cambrai/bourlon", "quentin/field", "quentin/tint"):
            subprocess.run([sys.executable, "-EB", f"tools/maps/{script}.py"], check=True)
        with (inputs / "portal.json").open("xb") as target:
            target.write(Path("maps/quentin/portal.json").read_bytes())
    else:
        cmd = [sys.executable, "-EB", "-m", "tools.maps.mapformat.render"]
        for name, folder in [("cambrai", out / "bourlon"), ("quentin", inputs)]:
            folder.mkdir(mode=0o700)
            subprocess.run([*cmd, name, folder], check=True)
        subprocess.run([*cmd, "quentin", inputs, "guide", "tint"], check=True)
    with patch.object(scenery, "PRIVATE", out):
        scenery.paint_files(write=True)
    for graph in [out / "bourlon/corridors.json", inputs / "portal.json"]:
        result = subprocess.run(
            [sys.executable, "-EB", "tools/maps/mapgate.py", "graph", graph], capture_output=True, check=False
        )
        require(result.returncode == INCOMPLETE, "expected partial design")
        graph.with_suffix(".w2.json").write_bytes(result.stdout)
    with (out / "routes.txt").open("x") as report, redirect_stdout(report):
        print(bundle.NAMES)
        bundle.routes(json.loads((inputs / "portal.json").read_text()), bundle.pixels(inputs / "V2_QC_PORTAL.png"))
    docs = []
    for layer, names in survey.ROLES.items():
        objects = [dict(name=k, type=k[:-4], xyz=[x, y, 100], id=k) for k, (x, y) in names.items()]
        docs.append(dict(file=layer, sha256="fixture", objects=objects))
    for case in survey.CASES:
        write(out / (case + ".json"), survey.layers(docs, case))
    (out / KIT).mkdir()
    build.build(out / KIT)


def verified(root, legacy):
    out = root / "work"
    private(out, exact=True)
    files = {p.relative_to(out): p.read_bytes() for p in sorted(out.rglob("*")) if p.is_file()}
    sums = files.pop(KIT / "SHA256SUMS")
    require(sums == checksums({p.name: data for p, data in files.items() if p.parent == KIT}), "kit checksums")
    key = KIT / "manifest.json"
    changed = [SOURCE] if legacy else REPLACEMENT
    names = [
        "maps/bourlon/field.json",
        "maps/bourlon2/options.json",
        *changed,
        "tools/maps/topology.py",
        "maps/bourlon2/scenarios.json",
        "tools/twwf/sim.py",
        "tools/maps/bourlon2/build.py",
        "tools/maps/bourlon2/control.py",
        "tools/maps/bourlon2/terrain.py",
    ]
    sources = {name: digest((root / name).read_bytes()) for name in names}
    print(digest(files[key]), key, digest(sums), "SHA256SUMS")
    changed = [*changed, "tools/maps/bourlon2/build.py", "tools/maps/bourlon2/terrain.py"]
    files[key] = normalize(files[key], sources, changed)
    return files


def normalize(data, sources, changed):
    # Match only the exact ordered member, including its position at the outer indent.
    block = b'\n  "inputs": ' + json.dumps(sources, indent=2).replace("\n", "\n  ").encode() + b",\n"
    require(data.count(block) == 1, "source list or digest")
    common = {k: v for k, v in sources.items() if k not in changed}
    return data.replace(block, b'\n  "inputs": ' + json.dumps(common).encode() + b",\n", 1)


def compare(before, after):
    old, new = verified(before, True), verified(after, False)
    require(old.keys() == new.keys(), "artifact inventory")
    for name, data in old.items():
        require(data == new[name], str(name))
        if name != KIT / "manifest.json":
            print(digest(data), name)


if __name__ == "__main__":
    require(Path.cwd().is_relative_to(DROPS) and not Path(".git").exists(), "disposable archive only")
    if sys.argv[1] == "compare":
        compare(Path(sys.argv[2]).absolute(), Path(sys.argv[3]).absolute())
    else:
        out = Path.cwd() / "work"
        require(sys.argv[1] in {"legacy", "current"}, "unknown replay mode")
        out.mkdir(mode=0o700)
        generate(out, sys.argv[1] == "legacy")
