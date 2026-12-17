"""Read back an isolated skirmish. Never use a design to stand in for an SOB."""

from tools.maps.mapio import ROOT, inspect, require, targets
from tools.maps.selector import selector

from .tile import briefing, positions, tile


def saved(stem, result):
    require(not result["review"], "unreviewed object list")
    actual = {k: result["anchors"][k]["xy"] for k in "SNABXY"}
    require(actual == {k: list(v) for k, v in positions(stem).items()}, "staged coordinates differ")
    return actual


def check_files(folder, stem, texts, *, sparse=False):
    # Post-build consistency only. The builder must first authenticate the
    # original receipt and separately survey the reopens, including exits.
    selector(folder, ROOT / "work/game", solo=True, wood=stem, sparse=sparse)
    tag = "TEXT_" + stem
    require((texts[tag], texts[tag + "_DESC"]) == briefing(stem, sparse=sparse), "incorrect briefing")
    names = {str(p.relative_to(folder)) for p in (folder / "Data/Art").rglob("*") if p.is_file()}
    require(names == targets(stem), "field inventory")
    files = {k: (folder / k).read_bytes() for k in names if k.endswith(".sob")}
    coords = saved(stem, inspect(stem, files))
    require((folder / "TheGreatWar_Mod.jpg").read_bytes() == tile(stem, coords, sparse=sparse), "diagram mismatch")
    return coords
