"""python3 -B -m tools.relief_alt traces | screen | audit"""
import argparse
import hashlib
import json
import time

from tools.relief.model import VARIANTS
from .screen import screen
from .traces import traces


def main():
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest='job', required=True)
    sub.add_parser('traces')
    s = sub.add_parser('screen')
    s.add_argument('seed', type=int, choices=(271828, 314159, 161803))
    s.add_argument('variant', choices=VARIANTS)
    sub.add_parser('audit').add_argument('runs', nargs='+')
    args = p.parse_args()
    if args.job == 'audit':
        from .audit import audit
        return audit(args.runs)
    if args.job == 'traces':
        print(json.dumps(traces(), sort_keys=True))
        return
    t = time.perf_counter()
    result = screen(args.seed, args.variant)
    elapsed = time.perf_counter()-t
    digest = hashlib.sha256(json.dumps(result, sort_keys=True).encode()).hexdigest()
    print(json.dumps(dict(schema=1, source='synthetic', seconds=elapsed,
                          sha256=digest, result=result), sort_keys=True))


if __name__ == '__main__':
    main()
