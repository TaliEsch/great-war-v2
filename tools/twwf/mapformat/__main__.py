"""Print private map diagnostics as JSON lines. Never open the editor."""

import argparse
import json
from pathlib import Path

from . import files, identity
from .probe import survey


def inventory(path, layout):
    data = path.read_bytes()
    return {
        "file": str(path),
        **identity(data),
        "xml": data.startswith((b"<?xml", b"<ChunkFile", b"\xef\xbb\xbf<")),
        "head": data[:48].hex(),
        **(survey(path, data) if layout else {}),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    verbs = parser.add_subparsers(required=True)
    scan = verbs.add_parser("inventory")
    scan.add_argument("paths", type=Path, nargs="*")
    scan.add_argument("--layout", action="store_true")
    args = parser.parse_args()
    for path in files(args.paths):
        print(json.dumps(inventory(path, args.layout)))


if __name__ == "__main__":
    main()
