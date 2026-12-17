"""Build into a new ignored local directory; run with python3 -B -m tools.maps.woodland.build TAG."""

import argparse
import hashlib
import json
import re
import subprocess
import sys

import numpy as np
from PIL import Image

from tools.maps.topology import analyse
from tools.maps.woodland.access import contrast, decision, graph, overlap, stress
from tools.maps.woodland.terrain import ROOT, SOURCE, D, H, W, decode, encode, guide, surface, verify

INCOMPLETE_EXIT = 3


PRIVATE = ROOT / "tools/maps/woodland/.private"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def output(tag):
    if not re.fullmatch("[a-zA-Z0-9_-]{1,48}", tag) or PRIVATE.resolve() != PRIVATE:
        raise ValueError("need local private root and simple tag")
    PRIVATE.mkdir(exist_ok=True, mode=0o700)
    if PRIVATE.stat().st_mode & 0o077:
        raise ValueError("private directory permissions")
    target = PRIVATE / tag
    target.mkdir(mode=0o700)
    return target


def save(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True, allow_nan=False) + "\n")


def read_image(path):
    with Image.open(path) as img:
        if img.mode != "RGB" or img.size != (W, H) or img.format != path.suffix[1:].upper():
            raise ValueError("image format")
        return np.asarray(img)


def build(tag):
    out = output(tag)
    z = surface()
    gray = encode(z)
    path = out / "BW.png"
    Image.fromarray(gray).convert("RGB").save(path)
    pixels = read_image(path)
    if not np.all(pixels == gray[:, :, None]):
        raise ValueError("height round trip")
    quantized = decode(pixels[:, :, 0])
    check = verify(quantized)
    check["max_quantization_error"] = float(np.abs(quantized - z).max())
    save(
        out / "manifest.json",
        dict(
            design=D,
            source_sha256=digest(SOURCE),
            checks=check,
            status="proposal only; no native objects or movement observations",
        ),
    )
    for name, sites in D["layouts"].items():
        tga = out / (name + ".tga")
        art = guide(sites)
        art.save(tga)
        if not np.array_equal(read_image(tga), np.asarray(art)):
            raise ValueError("guide round trip")
        data = graph(name, quantized)
        path = out / (name + ".json")
        save(path, data)
        cmd = [sys.executable, "-B", str(ROOT / "tools/maps/mapgate.py"), "graph", str(path)]
        run = subprocess.run(cmd, check=False, capture_output=True, text=True)
        report = json.loads(run.stdout)
        if run.returncode != INCOMPLETE_EXIT or report["gate"]["status"] != "incomplete":
            raise ValueError((run.stderr, report["gate"]))
        save(out / (name + "-gate.json"), report)
        save(out / (name + "-stress.json"), stress(data))
        save(out / (name + "-sensitivity.json"), dict(contrast(data), relay=decision(data)))
        fine = graph(name, quantized, fine=True)
        save(out / (name + "-fine.json"), fine)
        save(out / (name + "-fine-stress.json"), stress(fine))
        refined = analyse(fine)
        save(out / (name + "-fine-gate.json"), refined)
        save(out / (name + "-overlap.json"), dict(coarse=overlap(data, report), fine=overlap(fine, refined)))
    hashes = "".join(f"{digest(p)}  {p.name}\n" for p in sorted(out.iterdir()))
    (out / "SHA256SUMS").write_text(hashes)
    print(out, digest(out / "SHA256SUMS"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag", help="fresh local directory name")
    build(parser.parse_args().tag)
