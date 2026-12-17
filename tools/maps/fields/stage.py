"""Stage exactly one reviewed wood handoff. No activation or public output."""

import argparse
import os
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path

from tools.maps.field_card import register
from tools.package import snapshot
from tools.twwf.package import WORK, checksums, digest, git, payload, readback
from tools.twwf.package import stage as write_tree

from . import kit
from . import waist_extension as waist
from .contract import saved
from .deploy import BOURLON, WAIST
from .intake import ROOT, inspect, require, targets
from .survey import verified
from .tile import briefing, tile

LAYOUT_FILES = 5
FIELD_FILES = 18


@dataclass(frozen=True)
class Handoff:
    stem: str
    directory: str
    sparse: bool
    receipt: tuple[int, str]
    views: dict[str, tuple[int, str]]


# Lead approvals only. Add one after reviewing the completion report, native
# reopens, boundary, and exactly which gameplay layers the preview represents.
REVIEWED: dict[str, Handoff] = {
    "belleau-setup": Handoff(WAIST, waist.DIRECTORY, True, waist.RECEIPT, waist.VIEWS),
}


def assemble(name, rev):
    require(name in REVIEWED, "not a reviewed handoff")
    record = REVIEWED[name]
    stem = record.stem
    base = WORK / record.directory
    require(base.parent == WORK and base.resolve() == base and base.name.startswith(stem + "-"), "unsafe receipt root")
    require(stem in (WAIST, BOURLON) and type(record.sparse) is bool, "ambiguous card")
    field, layout, heights = verified(stem, base, record.receipt, record.views)
    require(set(field) == targets(stem) and len(layout) == LAYOUT_FILES, "incomplete field")
    coords = saved(stem, inspect(stem, field))
    labels = briefing(stem, sparse=record.sparse)
    files = {k[3:]: v for k, v in snapshot(rev).items() if k.startswith("V2/")}
    register(
        files,
        stem,
        solo=True,
        labels=labels,
        description="PRIVATE SMOKE ONLY. " + labels[0] + ". English.",
        art=tile(stem, coords, sparse=record.sparse),
    )
    files.update(field)
    files.update({"Data/luaversions/current/lua/" + k: v for k, v in layout.items()})
    require(len(files) == FIELD_FILES, "unexpected number of files")
    print("Rechecked heights:", heights)
    return files


def stage(name, *, archive=False):
    os.umask(0o077)
    require(
        __debug__
        and Path.cwd() == ROOT
        and WORK.resolve() == WORK
        and WORK.stat().st_uid == os.getuid()
        and not WORK.stat().st_mode & 0o077,
        "private root required",
    )
    require(
        not git("status", "--porcelain", "--untracked-files=all", "--", "tools", "mod", kit.GUIDE),
        "commit tools, guide and mod first",
    )
    rev = git("rev-parse", "HEAD").decode().strip()
    files = assemble(name, rev)
    record = REVIEWED[name]

    def validate(folder):
        options = ["--sparse"] if record.sparse else []
        subprocess.run(
            [sys.executable, "-B", "tools/lua/check.py", "--mod-root", folder, "--wood", record.stem, *options],
            check=True,
        )
        require(readback(folder) == files, "stage changed during check")

    checks = checksums(payload(files))
    with tempfile.TemporaryDirectory(dir=WORK) as tmp:
        out = Path(tmp)
        if archive:
            basename = kit.seal(name, record, files, checks, out, rev, validate)
        else:
            folder = out / "V2"
            write_tree(folder, files)
            validate(folder)
            (out / "SHA256SUMS").write_bytes(checks)
            (out / "SOURCE").write_text(f"{rev}\n{name}\n{record.receipt[1]}\n")
        final = Path(tempfile.mkdtemp(dir=WORK, prefix="field-" + name + "-"))
        out.rename(final)
    if archive:
        print("Private archive:", final / basename, "SHA256", digest((final / basename).read_bytes()))
    else:
        print("Private smoke root:", final / "V2", "SHA256SUMS", digest(checks))
    print("No game verification or installation.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(allow_abbrev=False, description=__doc__)
    parser.add_argument("name", choices=sorted(REVIEWED))
    parser.add_argument("--archive", action="store_true", help="requires a separately pinned kit")
    stage(**vars(parser.parse_args()))
