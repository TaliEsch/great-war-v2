"""Seal one isolated TEST-only tactical probe. No install or launch."""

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
    if winner == "layers":
        pkg.require(scale is None)
        rev = pkg.revision(pkg.LAYERS_GUIDE)
        return pkg.layers_archive(rev, Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK)))
    wallet = winner == "wallet"
    lua = Path(os.environ.get("TWWF_CHECK_ENV", pkg.WORK / "checks")) / "usr/bin/lua5.1"
    if winner == "ground":
        pkg.require(scale is None)
        rev = pkg.revision(pkg.GROUND_GUIDE)
        return pkg.ground_archive(rev, Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK)), lua)
    rev = pkg.revision(pkg.WALLET_GUIDE if wallet else pkg.TEST_GUIDE)
    src = pkg.WORK / "game/ModTools/src"
    if not wallet:
        pkg.front_stock(src)

    def validate(root):
        """Run only the sealed script pair against offline engine doubles."""
        script = "test_wallet" if wallet else "finish"
        params = [] if wallet else [winner, str(scale)]
        subprocess.run(
            [lua, f"tools/lua/{script}.lua", str(root / pkg.LUA) + "/", str(src / "lua") + "/", *params],
            cwd=pkg.ROOT,
            check=True,
        )

    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))
    if wallet:
        pkg.require(scale is None)
        return pkg.wallet_archive(rev, out, validate)
    return pkg.finish_archive(rev, out, winner=winner, scale=scale, validate=validate)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument(
        "--TEST",
        required=True,
        choices=("attacker", "defender", "clock", "hq", "offer", "wallet", "ground", "layers"),
        dest="winner",
        help="request victory, shorten time, test HQ, offer German surrender, observe budgets, try VALE to RIDGE or check sample layers",
    )
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--scale", type=int, choices=(1, 2), help="1 ordinary, 2 great (requested only)")
    mode.add_argument("--multiplier", type=int, choices=(11, 40), help="clock or hq: 11 stock, 40 probe")
    args = parser.parse_args()
    if (args.winner in {"clock", "hq"}) != (args.multiplier is not None) or (
        args.winner in {"attacker", "defender"}
    ) != (args.scale is not None):
        parser.error("clock or hq: --multiplier; winner: --scale; offer, wallet, layers and ground take neither")
    build(winner=args.winner, scale=11 if args.winner == "offer" else args.multiplier or args.scale)
