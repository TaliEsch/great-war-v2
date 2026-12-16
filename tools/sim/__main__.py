"""python3 -B -m tools.sim compare --synthetic"""

import argparse
import json
import sys
import time
from xml.etree.ElementTree import ParseError

from .battle import layouts
from .calibration import calibrate
from .data import SEATS, document, integer, load, require, synthetic
from .experiment import compare
from .settlement import auto_step


def arguments():
    parser = argparse.ArgumentParser(description="Offline screening, not a map balance verdict.")
    sub = parser.add_subparsers(dest="command", required=True)
    for cmd in ("compare", "auto", "calibrate"):
        p = sub.add_parser(cmd)
        src = p.add_mutually_exclusive_group(required=True)
        src.add_argument("--src", help="trusted private copy of ModTools/src")
        if cmd != "calibrate":
            src.add_argument("--synthetic", action="store_true")
        p.add_argument("--build", help="required version label with --src")
        p.add_argument("--allied", choices=("british", "french"), help="private base roster (default british)")
        if cmd != "calibrate":
            p.add_argument("--will", nargs=2, type=int, metavar=("ALLIED", "CENTRAL"))
            p.add_argument("--advance-to", type=int, default=2)
        if cmd != "auto":
            p.add_argument("--seed", type=int, default=271828)
            p.add_argument("--trials", type=int, default=500)
        if cmd == "compare":
            p.add_argument("--hold", type=int, default=40)
            p.add_argument("--end", type=int, default=120)
            p.add_argument("--projection")
            p.add_argument("--objective")
            p.add_argument("--speed", type=float, help="movement costs per game second")
            p.add_argument("--tired", action="store_true", help="one fatigue increment for attacker")
            p.add_argument("--crowded", action="store_true", help="sensitivity: excess companies also exposed")
        if cmd == "auto":
            p.add_argument("--supply", nargs=2, type=int, required=True, metavar=("ALLIED", "CENTRAL"))
            p.add_argument("--corps", nargs=2, type=int, default=(1, 1), metavar=("ALLIED", "CENTRAL"))
            p.add_argument("--fatigue", nargs=2, type=int, default=(0, 0), metavar=("ALLIED", "CENTRAL"))
            p.add_argument("--human", choices=SEATS, required=True)
        if cmd == "calibrate":
            p.add_argument("observations")
    return parser.parse_args()


def main():
    start = time.perf_counter()
    args = arguments()
    require(bool(args.src) == bool(args.build) and args.src != "", "provide --src with --build, or --synthetic alone")
    if args.src:
        args.allied = args.allied or "british"
        r = load(args.src, args.build, args.allied)
    else:
        require(not args.allied, "no game rosters in synthetic mode")
        r = synthetic()
    if args.command != "auto":
        integer(args.seed, 0, 2**63 - 1)
    if args.command != "calibrate":
        before = dict(zip(SEATS, args.will, strict=False)) if args.will else r.will
        for v in before.values():
            integer(v, 1, r.ceiling)
        integer(args.advance_to, 2, r.stop)
    if args.command == "compare":
        scenes = layouts(args.projection, args.objective, args.speed)
        result = compare(
            r, scenes, args.trials, args.seed, args.end, args.hold, args.tired, args.crowded, before, args.advance_to
        )
    elif args.command == "auto":
        result = {
            s: auto_step(
                r,
                s,
                dict(zip(SEATS, args.supply, strict=False)),
                dict(zip(SEATS, args.fatigue, strict=False)),
                before,
                args.advance_to,
                args.human,
                dict(zip(SEATS, args.corps, strict=False)),
            )
            for s in SEATS
        }
    else:
        result = calibrate(r, document(args.observations), args.seed, args.trials, args.allied)
    status = (
        "insufficient"
        if result.get("insufficient")
        else ("diagnostic_only" if args.command == "calibrate" else "uncalibrated_proxy")
    )
    print(
        json.dumps(
            {
                "status": status,
                "build": r.version,
                "fingerprint": r.fingerprint,
                "options": vars(args),
                "result": result,
                "elapsed_s": time.perf_counter() - start,
            },
            allow_nan=False,
            indent=2,
        )
    )
    return 3 if status == "insufficient" else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, TypeError, KeyError, ParseError, OverflowError, RecursionError) as exc:
        sys.exit(f"abstain: {exc}")
