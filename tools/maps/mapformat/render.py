"""Generate original editor inputs in an existing private directory, never native files."""

import argparse
import json
import os
from pathlib import Path

from PIL import Image

from tools.maps import mapio

from .design import design
from .paint import layers


def render(field, folder, styles):
    """Write a relief and graph or named colour layers, exclusively."""
    mapio.private(folder, exact=True)

    def create(name):
        mapio.require(Path(name).name == name and name not in ("", ".."), "output basename")
        return os.fdopen(os.open(name, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600, dir_fd=fd), "wb")

    with mapio.directory(folder) as fd:
        if not styles:
            image, graph = field.recipe["output"]
            raster = field.encode(field.relief())
            with create(image) as output:
                Image.fromarray(raster).convert("RGB").save(output, format="PNG")
            with create(graph) as output:
                output.write((json.dumps(field.graph(raster), indent=2) + "\n").encode())
        for style in styles:
            for name, layer in layers(field, style):
                with create(name) as output:
                    layer.save(output, format="TGA")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("field")
    parser.add_argument("folder", type=Path)
    parser.add_argument("styles", nargs="*")
    args = parser.parse_args()
    render(design(args.field), args.folder, args.styles)
