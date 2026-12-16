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
        choices=("attacker", "defender", "clock"),
        dest="winner",
        help="choose a winning side or shorten the first clock without forcing a result",
    )
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--scale", type=int, choices=(1, 2), help="1 ordinary, 2 great (requested only)")
    mode.add_argument("--multiplier", type=int, choices=(11, 40), help="clock only: 11 stock, 40 probe")
    args = parser.parse_args()
    if (args.winner == "clock") != (args.multiplier is not None):
        parser.error("clock requires --multiplier; a winner requires --scale")
    build(winner=args.winner, scale=args.multiplier or args.scale)
