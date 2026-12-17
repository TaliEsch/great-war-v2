"""Pin the lead's exact field and evidence set, not a prefix or an earlier layer."""

import os
from pathlib import Path

from tools.maps.mapio import (
    COMPANIONS,
    DROPS,
    SEALED,
    copy,
    private,
    waist_field,
)
from tools.maps.mapio import (
    WAIST_PIN as PIN,
)
from tools.maps.mapio import (
    require as need,
)
from tools.maps.mapio import (
    sealed as waist_sealed,
)
from tools.maps.mapio import (
    waist_manifest as verify,
)

__all__ = ["COMPANIONS", "PIN", "ROOT", "SEALED", "SOURCE", "WORK", "field", "need", "private", "sealed", "verify"]

ROOT = Path(__file__).resolve().parents[3]
WORK = ROOT / "work"
SOURCE = DROPS / SEALED["drop"]


def field(maps, preview):
    """Use the original private work paths only."""
    need(preview == WORK / "inputs", "unexpected input directory")
    waist_field(WORK, maps)


def sealed(create=False):
    """Retain the old W19 audit interface."""
    return waist_sealed(WORK, create)


if __name__ == "__main__":
    os.umask(0o077)
    private(WORK)
    items = verify(SOURCE)
    orig = WORK / "original"
    orig.mkdir()
    for rel in ["manifest.json"] + [r["target"] for r in items]:
        copy(SOURCE / rel, orig / rel, root=orig)
    for row in verify(orig):
        dest = Path(row["target"])
        if dest.parts[0] == "Data":
            copy(orig / dest, WORK / ("inputs" if dest.suffix == ".tga" else "field") / dest.name, root=WORK)
    field(WORK / "field", WORK / "inputs")
    print(len(items), PIN)
