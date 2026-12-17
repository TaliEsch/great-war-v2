"""Offline migration oracle. Run in separate archived trees; see workers/W83-report.md."""

import json
import subprocess
import sys
from contextlib import nullcontext, redirect_stdout
from importlib import import_module
from io import BytesIO
from pathlib import Path
from unittest.mock import patch

from PIL import Image

from tools.maps import mapio, mesh, selector
from tools.maps.bourlon2 import build
from tools.maps.fields import deploy, kit, reserves, stage, tile, waist_cores
from tools.maps.fields import survey as field
from tools.maps.mapio import DROPS, private
from tools.maps.studio import bundle, scenery, survey
from tools.maps.topology import require
from tools.twwf import package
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


def handoffs(legacy):
    if legacy:
        sparse = import_module("tools.maps.fields.bourlon_sparse")
        source = import_module("tools.maps.fields.waist_evidence")

        before = stage.Handoff(deploy.WAIST, source.BASE, True, source.ORIGINAL, source.BEFORE)
        second = stage.Handoff(deploy.BOURLON, sparse.DIRECTORY, True, sparse.RECEIPT, sparse.VIEWS)
    else:
        source = field
        before, second = field.SEALED["before"], field.SPARSE["selected"]
    return source, (before, stage.REVIEWED["belleau-setup"], second)


def reopen(out, legacy, work, checkout, revision):
    source, records = handoffs(legacy)
    reader = import_module("tools.maps.fields.intake" if legacy else "tools.maps.mapformat.evidence")
    require(work.is_absolute() and work.resolve() == work and work.name == "work", "physical inputs")
    with (
        patch.object(package, "ROOT", checkout),
        patch.object(stage, "WORK", work),
        patch.object(source, "ROOT", work.parent) if legacy else nullcontext(),
        patch.object(deploy, "reference", return_value=960),
    ):
        package.stage(out / "card", stage.assemble("belleau-setup", revision))
        with (out / "drags.txt").open("x") as report, redirect_stdout(report):
            waist_cores.screen()
        for row in records:
            stem, folder = row.stem, work / row.directory
            require(folder.parent == work and row.directory.startswith(stem + "-"), "receipt name")
            files = reader.collect(stem, folder, folder / "receipt.json", *row.receipt)
            raw = {k: reader.fetch(folder, folder / (k + ".png"), *pin) for k, pin in row.views.items()}
            layout, objects, samples = field.surveyed(stem, files, raw)
            result = dict(objects=objects, samples=samples, plan=field.survey(stem, folder, row.receipt, row.views))
            result["sites"] = mesh.sites(stem)
            anchors = mapio.inspect(stem, files)["anchors"]
            if stem == deploy.WAIST:
                result["distances"] = waist_cores.target(
                    files, field.panes(raw["grid"], raw["regions"], raw["movement"], stem=stem)
                )
                if row == records[1]:
                    data, scripts, result["height"] = field.verified(stem, folder, row.receipt, row.views)
                    require(data == files and scripts == layout, "deployment drift")
            dest = out / row.directory
            package.stage(dest, layout)
            write(dest / "survey.json", result)
            for sparse in (True, False):
                guide = kit.guide(Path(kit.GUIDE).read_text(), stem, sparse)
                (dest / f"{sparse}.md").write_text(guide)
                image = tile.tile(stem, {k: v["xy"] for k, v in anchors.items()}, sparse=sparse)
                (dest / f"{sparse}.jpg").write_bytes(image)
            picture = files[f"Data/Art/Textures/SRGB/{stem}.tga"]
            selector.minimap(stem, files[f"Data/Art/Maps/{stem}.ted"], picture, True)
            with Image.open(BytesIO(picture)) as im:
                reserves.draw(stem, im.convert("RGB"), anchors, row.receipt[1]).save(dest / "reserves.png")


def verified(root, legacy):
    out = root / "work"
    private(out, exact=True)
    files = {p.relative_to(out): p.read_bytes() for p in sorted(out.rglob("*")) if p.is_file()}
    require(files, "empty replay")
    if legacy is None:
        return files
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


def compare(before, after, *, exact=False):
    old, new = verified(before, None if exact else True), verified(after, None if exact else False)
    require(old.keys() == new.keys(), "artifact inventory")
    for name, data in old.items():
        require(data == new[name], str(name))
        if exact or name != KIT / "manifest.json":
            print(digest(data), name)


if __name__ == "__main__":
    require(Path.cwd().is_relative_to(DROPS) and not Path(".git").exists(), "disposable archive only")
    mode, *args = sys.argv[1:]
    if mode in {"compare", "exact"}:
        compare(*(Path(arg).absolute() for arg in args), exact=mode == "exact")
    else:
        out = Path.cwd() / "work"
        require(mode in {"legacy", "current"}, "unknown replay mode")
        out.mkdir(mode=0o700)
        if args:
            inputs, repo, rev = args
            reopen(out, mode == "legacy", Path(inputs), Path(repo), rev)
        else:
            generate(out, mode == "legacy")
