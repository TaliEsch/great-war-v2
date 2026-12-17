"""Print private map diagnostics as JSON lines. Never open the editor."""

import argparse
import json
from pathlib import Path

from . import files, identity


def inventory(path):
    data = path.read_bytes()
    return {
        "file": str(path),
        **identity(data),
        "xml": data.startswith((b"<?xml", b"<ChunkFile", b"\xef\xbb\xbf<")),
        "head": data[:48].hex(),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    verbs = parser.add_subparsers(required=True)
    scan = verbs.add_parser("inventory")
    scan.add_argument("paths", type=Path, nargs="*")
    args = parser.parse_args()
    for path in files(args.paths):
        print(json.dumps(inventory(path)))


if __name__ == "__main__":
    main()
