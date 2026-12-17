#!/usr/bin/env python3
"""Build a private offline preview from one committed snapshot; never install it."""

import os
import subprocess
import sys
import tempfile
from importlib import import_module
from pathlib import Path

if __package__:
    from .twwf.package import ROOT, WORK, archive_check, manifest, revision
    from .twwf.package import snapshot as selected
else:
    from twwf.package import ROOT, WORK, archive_check, manifest, revision
    from twwf.package import snapshot as selected

PAYLOAD = {
    "TheGreatWar_Mod.xml",
    "TheGreatWar_Mod.jpg",
    "Data/Text/V2.csv",
    "Data/XML/ModConfig.xml",
    "Data/XML/V2_Fields.xml",
    *("Data/luaversions/current/lua/MapScripts/" + name + ".lua" for name in ("V2_Field", "V2_BELLEAU", "V2_CAMBRAI")),
}


def snapshot(rev):
    # The tactical preview must never include unregistered campaign modules or contracts.
    source = selected(rev, {"mod/" + name for name in PAYLOAD})
    return manifest({k[4:]: v for k, v in source.items()}, rev, "INSTALL.md")


def validate_preview(folder):
    # Keep preview validation dependencies out of snapshot-only clients.
    selector = (
        import_module(".maps.selector", __package__).selector
        if __package__
        else import_module("maps.selector").selector
    )
    selector(folder, WORK / "game")
    subprocess.run([sys.executable, "-B", "tools/lua/check.py", "--mod-root", folder], cwd=ROOT, check=True)


def package():
    rev = revision("INSTALL.md")
    files = snapshot(rev)
    out = Path(tempfile.mkdtemp(prefix="preview-", dir=WORK))
    archive_check(files, out, f"V2-offline-{rev[:12]}.zip", validate_preview)


if __name__ == "__main__":
    os.umask(0o077)
    package()
