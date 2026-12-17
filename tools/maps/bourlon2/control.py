"""Local experiment outputs; never overwrite an earlier run."""

import os
import re
import sys

from tools.maps.mapio import digest
from tools.twwf.sim import REFERENCE, Scenario, compare, sweep

from .models import Grid, Mesh, compile_grid
from .terrain import CASES, GOALS, RESERVES, ROOT, SEATS, SIZE, VARIANTS, WITHHELD, D, check, pixel, require

PRIVATE_MODE = 0o700
SINGLE_ARGC = 2


def directory(tag):
    """Create one fresh private experiment directory."""
    base = ROOT / "tools/maps/bourlon2/.private"
    require(
        base.resolve() == base
        and base.is_dir()
        and base.stat().st_uid == os.getuid()
        and base.stat().st_mode & 0o777 == PRIVATE_MODE,
        "need real 0700 private directory",
    )
    require(re.fullmatch("[a-z][a-z0-9-]{0,25}", tag), "tag")
    out = base / tag
    out.mkdir(mode=0o700)
    return out


def sums(out):
    """Record sorted result checksums for an offline comparison."""
    rows = [f"{digest(p)}  {p.relative_to(out)}\n" for p in sorted(out.rglob("*")) if p.is_file()]
    path = out / "SHA256SUMS"
    with path.open("x") as f:
        f.writelines(rows)
    print(out, len(rows), digest(path))


def closure(path, goal, full=False):
    """The central 3,200-unit band and 800-unit square obstacle on the W14 grid."""
    return sweep(path, GOALS[goal], full, size=SIZE, pixel=pixel, band=(379, 459), radius=20, clear=30)


def scenario(case):
    """Bind Bourlon exit tags, omitted exits and reserve seats to a comparison."""
    owners = {g: side for side, pair in SEATS.items() for g in pair}
    owners.update(S="allied", N="central")
    exits, transfers = {}, {}
    for i, (key, *_) in enumerate(D["exits"]):
        if (case.get("fixed") and key in GOALS) or (case.get("short") and i in (1, 4)):
            continue
        name = f"e{i}"
        exits[name] = owners[key]
        if key in GOALS:
            transfers[name] = key
    reserves = {k: "allied" if y < 0 else "central" for k, (_, y) in RESERVES.items()}
    return Scenario(SEATS, exits, transfers, reserves, closure, allow_blocked=case == WITHHELD)


def run(out, variants, cases):
    """Compare the same validated field cases on mesh and grid models."""
    known = CASES | {"withheld": WITHHELD}
    require(
        variants
        and len(set(variants)) == len(variants)
        and set(variants) <= VARIANTS.keys()
        and cases
        and all(label in known and case == known[label] for label, case in cases.items()),
        "scenario selection",
    )
    search = compile_grid(out)
    for name in variants:
        check(name)
        for label, case in cases.items():
            p = out / (name + "-" + label)
            p.mkdir(mode=0o700)
            models = [
                ("mesh", Mesh(name, case)),
                ("40", Grid(name, case, 40, search)),
                ("80", Grid(name, case, 80, search)),
            ]
            radii = [0, 1800, REFERENCE, 2600] if label in ("plain", "sealed", "reverse", "withheld") else [REFERENCE]
            compare(p, scenario(case), models, radii)
    sums(out)


if __name__ == "__main__":
    if len(sys.argv) == SINGLE_ARGC:
        run(directory(sys.argv[1]), VARIANTS, CASES)
    else:
        run(directory(sys.argv[1]), sys.argv[2:], {"withheld": WITHHELD})
