"""Run from repo root: python3 -B -m tools.relief --help"""
import argparse
import hashlib
import json
import sys
import time

from .model import VARIANTS
from .screen import screen
from .traces import traces


def main():
    parser = argparse.ArgumentParser(description='Synthetic relief screen only. No field import.')
    sub = parser.add_subparsers(dest='action', required=True)
    sub.add_parser('traces', help='JSON for lead replay')
    batch = sub.add_parser('screen', help='matched histories and paired comparisons')
    batch.add_argument('--seed', type=int, default=271828)
    batch.add_argument('--trials', type=int, default=500)
    batch.add_argument('--variant', choices=VARIANTS, default='base')
    args = parser.parse_args()
    if args.action == 'traces':
        print(json.dumps(traces(), allow_nan=False))
        return
    start = time.perf_counter()
    result = screen(args.seed, args.trials, args.variant)
    elapsed = time.perf_counter() - start
    digest = hashlib.sha256(json.dumps(result, sort_keys=True, allow_nan=False).encode()).hexdigest()
    print(json.dumps(dict(schema=1, source='synthetic-w1-reference', status='uncalibrated',
                          result=result, seconds=elapsed, sha256=digest), allow_nan=False))


if __name__ == '__main__':
    try:
        main()
    except ValueError as exc:
        sys.exit(f'abstain: {exc}')
