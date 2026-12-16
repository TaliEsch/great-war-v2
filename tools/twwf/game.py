"""Private ZIP installation only. No runtime, Steam or owner paths."""

import os
from pathlib import Path
import stat
import tempfile

from . import package

MODS = Path("pfx/drive_c/users/steamuser/Documents/Petroglyph/TheGreatWar/Mods")


def install(pin):
    """Read back the builder's sealed archive into a never-used private compat root."""
    work = package.WORK
    private = work / "private"
    for root in (work, private):
        if root == private:
            private.mkdir(mode=0o700, exist_ok=True)
        info = root.lstat()
        package.require(
            stat.S_ISDIR(info.st_mode)
            and info.st_uid == os.getuid()
            and stat.S_IMODE(info.st_mode) == 0o700
            and root.resolve() == root
        )
    files = package.original(pin)
    package.require(package.META in files)
    prefix = Path(tempfile.mkdtemp(prefix="daily-", dir=private))
    mods = prefix / MODS
    mods.mkdir(parents=True, mode=0o700)
    package.stage(mods / "V2", files)
    return prefix
