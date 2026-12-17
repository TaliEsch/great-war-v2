"""Provision an isolated room from an existing private editor, never a host installation."""

import argparse
import os
import subprocess
from pathlib import Path

from tools.maps import isolate, mapio

PARTS = (
    isolate.EDITOR,
    "Public_PGTerrainEditor64.ver",
    "TerrainEditor.logger.properties",
    "TerrainEditorData",
    "TerrainMasks",
    "KeplerAPI.dll",
    "libcrypto-1_1-x64.dll",
    "libcurl-x64.dll",
    "libssl-1_1-x64.dll",
    "mfc140.dll",
    "steam_api64.dll",
    "tbbG.dll",
    "xaudio2_9redist64.dll",
)


def provision(source, work):
    """Require fresh scratch and authenticated local roots before copying any file."""
    mapio.private(source, exact=True)
    mapio.private(work, exact=True)
    mapio.require(not any(work.iterdir()) and not work.is_relative_to(source), "not fresh scratch")
    for root in ("proton", "x", "game"):
        isolate.independent(source / root, runtime=root == "proton", skip=source / "game/Data")
    isolate.data(source / "game/Data")
    isolate.binaries(source)
    isolate.data(isolate.DATA)
    for name in ("game", "home", "inputs", "prefix"):
        (work / name).mkdir(mode=0o700)
    for root in ("proton", "x"):
        subprocess.run(["cp", "-aT", source / root, work / root], check=True)
    for name in PARTS:
        subprocess.run(["cp", "-aT", source / "game" / name, work / "game" / name], check=True)
    subprocess.run(["cp", "-alT", isolate.DATA, work / "game/Data"], check=True)
    isolate.data(work / "game/Data")
    isolate.binaries(work)


def main():
    """Initialize only the checkout's own empty work directory."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="absolute private editor work directory")
    os.umask(0o077)
    provision(parser.parse_args().source, mapio.ROOT / "work")


if __name__ == "__main__":
    main()
