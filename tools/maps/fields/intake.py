"""Ordinary field intake. Authenticate files before touching a worker export.

No dispatch to an editor, no activation. Run from repo root. Never guess a
worker path or digest: the caller supplies reviewed, pinned handoff metadata.
"""

import hashlib
import json
import os
import tempfile
from pathlib import Path

from tools.maps.mapformat.evidence import collect, fetch
from tools.maps.mapio import ROOT, directory, inspect, require

from .deploy import BOURLON, WAIST


def receive(stem, root, manifest, size, digest):
    os.umask(0o077)
    files = collect(stem, root, manifest, size, digest)
    private = ROOT / "work"
    with directory(private) as folder:
        s = os.fstat(folder)
        require(s.st_uid == os.getuid() and not s.st_mode & 0o077, "unsafe work")
    receipt = Path(tempfile.mkdtemp(prefix=stem + "-", dir=private))
    print("Private field copy, not registered:", receipt, flush=True)
    index = []
    for name, data in sorted(files.items()):
        dest = receipt / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        with dest.open("xb") as f:
            f.write(data)
        sha = hashlib.sha256(data).hexdigest()
        require(fetch(receipt, dest, len(data), sha) == data, "short copy")
        index.append(dict(source=str(dest), target=name, bytes=len(data), sha256=sha))
    result = inspect(stem, files)
    record = dict(input_sha256=digest, stem=stem, files=index, objects=result)
    with (receipt / "receipt.json").open("x") as out:
        json.dump(record, out, sort_keys=True, indent=2)
        out.write("\n")
    print("receipt:", hashlib.sha256((receipt / "receipt.json").read_bytes()).hexdigest())
    print(json.dumps(result, indent=2))
    require(not result["review"], "manual review required")
    return receipt


if __name__ == "__main__":
    import argparse

    p = argparse.ArgumentParser(allow_abbrev=False, description=__doc__)
    p.add_argument("stem", choices=[WAIST, BOURLON])
    p.add_argument("root", type=Path)
    p.add_argument("manifest", type=Path)
    p.add_argument("size", type=int)
    p.add_argument("digest")
    receive(**vars(p.parse_args()))
