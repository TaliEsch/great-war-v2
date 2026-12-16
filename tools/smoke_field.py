"""Extract one reviewed artifact in work/private. No Steam, game or prefix access."""

import sys
from pathlib import Path

if __package__:
    from .twwf.package import KITS, WORK, original, require
    from .twwf.package import stage as write_tree
else:
    from twwf.package import KITS, WORK, original, require
    from twwf.package import stage as write_tree


def stage(name, run):
    storage = WORK
    root = storage / "private"
    require(root.resolve() == root and run.resolve() == run and run.parent == root)
    require(run.is_dir() and run.name.startswith(name + ".") and not (run.stat().st_mode & 0o077))
    stem, rel, pin = KITS[name]
    contents = original((rel, pin), stem=stem)
    write_tree(run / "V2", contents)
    print(name, stem, pin, len(contents), "files")


if __name__ == "__main__":
    stage(sys.argv[1], Path(sys.argv[2]))
