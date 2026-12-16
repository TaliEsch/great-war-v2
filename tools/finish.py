"""Seal the isolated TEST-only Deep Front return helper. No install or launch."""

import argparse
import os
import subprocess
import tempfile
from pathlib import Path

from tools.twwf import package as pkg


def build(*, winner, scale):
    """Check the private stock family and exercise extracted scripts in the Lua harness."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(pkg.TEST_GUIDE)
    src = pkg.WORK / "game/ModTools/src"
    pkg.front_stock(src)

    def validate(root):
        """Run only the sealed script pair against offline engine doubles."""
        lua = Path(os.environ.get("TWWF_CHECK_ENV", pkg.WORK / "checks")) / "usr/bin/lua5.1"
        subprocess.run(
            [lua, "tools/lua/finish.lua", str(root / pkg.LUA) + "/", str(src / "lua") + "/", winner, str(scale)],
            cwd=pkg.ROOT,
            check=True,
        )

    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))
    return pkg.finish_archive(rev, out, winner=winner, scale=scale, validate=validate)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument(
        "--TEST",
        required=True,
        choices=("attacker", "defender"),
        dest="winner",
        help="request a first-battle win for this side",
    )
    parser.add_argument("--scale", type=int, choices=(1, 2), required=True, help="1 ordinary, 2 great (requested only)")
    build(**vars(parser.parse_args()))
