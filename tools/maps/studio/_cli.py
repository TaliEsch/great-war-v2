"""Keep documented script commands without mutating the importing process."""

import os
import sys
from pathlib import Path


def as_module(script):
    """Restart the command as its package module at the repository root."""
    path = Path(script).resolve()
    if Path.cwd() != path.parents[3]:
        raise SystemExit("Run editor scripts from the repository root; relative paths are not rebased.")
    os.execv(sys.executable, [sys.executable, "-B", "-m", "tools.maps.studio." + path.stem, *sys.argv[1:]])
