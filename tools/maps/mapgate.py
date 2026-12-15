"""Run from repo root: python3 tools/maps/mapgate.py --help"""
import argparse
import json
import sys
from pathlib import Path
from xml.etree.ElementTree import ParseError

from editor import editor, woods
from topology import analyse, projection, require


def load(path):
    def unique(items):
        obj = dict(items)
        require(len(obj) == len(items), 'duplicate JSON field')
        return obj
    return json.loads(Path(path).read_text(encoding='utf-8'), object_pairs_hook=unique)


def dump(report):
    return json.dumps(report, indent=2, sort_keys=True, allow_nan=False) + '\n'


def main(argv=None):
    parser = argparse.ArgumentParser(description='Static map screen. JSON to stdout; only screened exits 0.')
    sub = parser.add_subparsers(dest='mode', required=True)
    graph = sub.add_parser('graph', help='shared v1 topology')
    graph.add_argument('file')
    graph.add_argument('--expect-units')
    sob = sub.add_parser('sob', help='editor objects, optional surveyed corridor graph')
    sob.add_argument('files', nargs='+')
    sob.add_argument('--layers')
    for p in (graph, sob):
        p.add_argument('--w1', help='create NEW projection file; inspect gate before use')
    sub.add_parser('woods', help='inventory SM03 sources in private game copy').add_argument('game')
    args = parser.parse_args(argv)
    try:
        if args.mode == 'woods':
            report = woods(args.game)
        elif args.mode == 'graph':
            report = analyse(load(args.file), args.expect_units)
        else:
            report = editor(args.files, load(args.layers) if args.layers else None)
        output = dump(report)
        if getattr(args, 'w1', None):
            payload = dump(projection(report))
            with open(args.w1, 'x', encoding='utf-8') as f:
                f.write(payload)
    except (OSError, ValueError, OverflowError, RecursionError, ParseError, LookupError) as error:
        print(dump({'version': 1, 'gate': {'status': 'invalid', 'balance': 'unverified',
                                          'error': str(error)}}), end='')
        return 2
    sys.stdout.write(output)
    return {'screened': 0, 'review': 1, 'incomplete': 3, 'blocked': 4}[report['gate']['status']]


if __name__ == '__main__':
    sys.exit(main())
