"""Offline inspection and controlled changes to private map layers."""

from hashlib import sha256
from pathlib import Path

SUFFIXES = {".sob", ".ted", ".cpd", ".gpd"}
STOCK = (Path("work/game/SampleMods"), Path("work/game/TerrainEditorData/ModSampleFiles"))


def identity(data):
    """Return byte count and SHA-256 for private comparisons."""
    return {"bytes": len(data), "sha256": sha256(data).hexdigest()}


def files(paths):
    """Expand explicit paths or walk both stock sample roots."""
    for path in paths or STOCK:
        if path.is_file():
            yield path
        elif path.is_dir():
            yield from sorted(p for p in path.rglob("*") if p.suffix.lower() in SUFFIXES and p.is_file())
        else:
            raise FileNotFoundError(path)
