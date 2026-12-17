"""Private Bellicourt skirmish smoke root. No installation or game launch."""

if __name__ == "__main__" and not __package__:
    from _cli import as_module

    as_module(__file__)

import argparse
import json
import os
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from math import dist
from pathlib import Path

import numpy as np
from PIL import Image

from tools.maps.field_card import register as register_card
from tools.maps.fort_grid import BASE, PHASES, SRC, dimensions, endpoints
from tools.maps.selector import selector
from tools.maps.studio.bundle import patch, screen
from tools.maps.studio.cross_bundle import OUTPUT, PRIVATE, TITLE, digest, inventory, require
from tools.maps.studio.integration import prepare
from tools.maps.studio.scenery import reviewed
from tools.maps.studio.smoke_card import artwork
from tools.maps.studio.verify import ROOT, WORK
from tools.package import snapshot
from tools.twwf.package import archive_check, checksums, git, readback
from tools.twwf.package import payload as mod_payload
from tools.twwf.package import stage as write_tree

PLOT_GAP = 1250
CENTRE_GAP = 1500
LIMIT_X = 11390
LIMIT_Y = 14490
COMMAND_GAP = 2800
RUN_GAP = 800
END_STEP = 8


LUA = "Data/luaversions/current/lua/"
CONTROL = "V2_BELLICOURT_00_ALLIED_CTRL"
NAMES = (
    "V2 | Bellicourt: Three approaches",
    "Skirmish. Allies start west with the station. Central Powers hold the village and the southern crossing. "
    "Only one road spans the cut. Watch your reserves when a point changes"
    " hands. The optional layout requests two basic trenches per route.",
)


# Ordered N / village / S, with a separate return bend in each central sector.
# The west station strip is narrow and the east command is recessed. Never
# reflect the coordinates blindly: different banks have different boundaries.
EXTRA = {
    "SOUTH": [(0, -9580, 8420), (1, -5740, 3620), (1, -8140, -5180), (2, -6700, -9180), (2, -9580, -9180)],
    "NORTH": [(0, 8660, 8420), (1, 7700, 5220), (1, 8180, -5180), (2, 6740, -9180), (2, 9620, -9180)],
}
PLOTS = [(-4860, -5250), (6000, 5300), (-7650, 7810)]


def layouts(view, depth=False):
    size = dimensions()[BASE]
    obj = ET.parse(SRC / "xml/Objects/Prototype_Test/Trench_Firing_Basic.xml").find("ObjectTypeClass")
    assert obj.findtext(".//Entry[Key='TacticalPrice']/Value/OverrideValue") == "2"
    assert obj.findtext("StructureConstructionComponent/InitialPrice") == "2"
    assert obj.findtext("StructureConstructionComponent/DeductInitialPriceOnPlacement") == "true"

    def image(name, bounds):
        with Image.open(view / (name + ".png")) as im:
            return np.asarray(im.convert("RGB").crop(bounds))

    regions = image("regions", (104, 521, 410, 898))
    movement = image("movement", (101, 369, 413, 754))
    west, east = (18, 92, 40), (0, 121, 121)
    for key, axis_x, advance, colors, variants in [
        ("SOUTH", -4780, 1, [(181, 230, 29), west, west], [(1, 329.05499267578), (2, 30.945068359375)]),
        ("NORTH", 4820, -1, [east, east, (94, 72, 0)], [(5, 210.98901367188), (4, 149.0110168457)]),
    ]:
        rows = ["return {"]
        pairs = [(i, axis_x, y) for i, y in enumerate((8420, -1180, -9180))]
        if depth:
            pairs += EXTRA[key]
        command = (-8620, -380) if key == "SOUTH" else (8180, 420)
        centres, runs = [], []
        for lane, x, y in pairs:
            color = colors[lane]
            points = []
            tip = (x + 480 * advance, y)
            for sign, (number, angle) in zip((-1, 1), variants, strict=True):
                centre = (x, y + sign * 800)
                assert min(dist(centre, p) for p in PLOTS) > PLOT_GAP, centre
                assert all(dist(centre, c) > CENTRE_GAP for c in centres), centre
                centres.append(centre)
                assert (x % 960, centre[1] % 1600) in PHASES
                tail = (x - 480 * advance, y + sign * 1600)
                assert set(endpoints(centre, angle, size, "grid")) == {tip, tail}
                # Manual pp.72-75: midpoint eligibility vs whole protected run.
                # The exposed end on the eastern deck is near a colour seam.
                for k in range(9):
                    xy = (tip[0] - advance * 120 * k, y + sign * 200 * k)
                    assert abs(xy[0]) < LIMIT_X and abs(xy[1]) < LIMIT_Y and dist(command, xy) > COMMAND_GAP, xy
                    assert all(dist(xy, p) > RUN_GAP for p in runs), xy
                    points.append(xy)
                    assert (patch(movement, *xy, 2) == (0, 255, 0)).all(), xy
                    assert (patch(regions, *xy, 0 if k == END_STEP else 2) == color).all(), xy
                rows.append(
                    f'    {{ObjectType="{BASE}_0{number:d}", '
                    f"Position={{X={centre[0]:d}, Y={centre[1]:d}}}, Facing={angle!s}}},"
                )
            # Keep a physical break between adjacent pairs, not between joined halves.
            runs.extend(points)
        assert len(centres) == (16 if depth else 6)
        data = ("\n".join(rows) + "\n}\n").encode("ascii")
        for suffix in ("", "_PLAYER"):
            yield LUA + "TrenchTemplates/" + TITLE + "_TMP_" + key + "_000" + suffix + ".lua", data


def register(files, depth=False, solo=False):
    assert OUTPUT == CONTROL == TITLE + "_ALLIED_CTRL"
    fields = "Bellicourt" if solo else "Bellicourt, Belleau Wood and Cambrai"
    pieces = 16 if depth else 6
    description = f"PRIVATE SMOKE ONLY. {fields}. Bellicourt layout: {pieces} pieces. English."
    labels = NAMES
    if depth:
        labels = (
            NAMES[0],
            NAMES[1].replace("two basic trenches per route.", "16 basic trenches: four north, six centre, six south."),
        )
    register_card(files, TITLE, solo=solo, labels=labels, description=description, art=artwork(depth, solo))


def autumn_field(files, depth):
    inventory, view = reviewed()
    updated = files.copy()
    for row in inventory:
        data = Path(row["source"]).read_bytes()
        require(digest(data) == row["sha256"], "changed survey input")
        updated[row["target"]] = data
    updated.update(layouts(view, depth))
    verify_repaint(files, updated)
    key = "TheGreatWar_Mod.xml"
    meta = ET.fromstring(updated[key])
    desc = meta.find("ModInfo/Description")
    desc.text = desc.text.replace("Bellicourt layout:", "Autumn layout:")
    updated[key] = ET.tostring(meta, encoding="utf-8", xml_declaration=True) + b"\n"
    require("Autumn layout:" in desc.text, "missing trial label")
    return updated


def verify_repaint(control, updated):
    require(control.keys() == updated.keys(), "changed file list")
    changes = {key: digest(data) for key, data in updated.items() if control[key] != data}
    require(
        changes
        == {
            "Data/Art/Maps/" + TITLE + ".ted": "25c42fef6fd4ea89d084f85a733f6c5b7b553300a5b9bfea32de8af59ca5959f",
            "Data/Art/Textures/SRGB/"
            + TITLE
            + ".tga": "098dfa7938ee2b922e205f10cae954608ddc8fa45b87cbb2343165cf2f5ee448",
        },
        "not the reviewed pair of autumn files",
    )


def reviewed_files():
    os.umask(0o077)
    require(__debug__ and PRIVATE.resolve() == PRIVATE and not PRIVATE.stat().st_mode & 0o077, "private root")
    require(
        not git("status", "--porcelain", "--untracked-files=all", "--", "tools", "mod"), "commit tools and mod first"
    )
    rev = git("rev-parse", "HEAD").decode().strip()
    files = {k[3:]: v for k, v in snapshot(rev).items() if k.startswith("V2/")}
    record = (PRIVATE / "crossing.json").read_bytes()
    assert digest(record) == "9c0b8116a85cda9b810542db0915dae20c5362f57b24d0b6a40fbde4c69d3d09"
    manifest = json.loads(record)
    assert manifest["files"] == inventory() and manifest["stem"] == TITLE
    view = screen("swground", "crossground", PRIVATE)
    assert manifest["evidence"]["shared"] == str(view)
    for item in manifest["files"]:
        data = Path(item["source"]).read_bytes()
        assert digest(data) == item["sha256"]
        files[item["target"]] = data
    return rev, files, view


@dataclass(frozen=True, slots=True)
class StageModes:
    depth: bool = False
    solo: bool = False
    archive: bool = False
    autumn: bool = False
    observe: bool = False
    integration: bool = False


def stage(*args, **kwargs):
    mode = StageModes(*args, **kwargs)
    if mode.integration and (mode.solo or mode.depth or mode.archive or mode.autumn or mode.observe):
        raise ValueError("integration requires the ordinary three-card control only")
    if mode.observe and (not mode.solo or mode.archive or mode.autumn or mode.depth):
        raise ValueError("observe requires the single six-piece control only, never archive")
    if mode.autumn and (mode.archive or not mode.solo):
        raise ValueError("autumn needs --solo, no archive")
    if mode.archive and (not mode.solo or mode.depth):
        raise ValueError("only the single six-piece field has an archive guide")
    rev, files, view = reviewed_files()
    register(files, mode.depth, mode.solo)
    files.update(layouts(view, mode.depth))
    files[LUA + "MapScripts/" + TITLE + ".lua"] = Path(__file__).with_name(TITLE + ".lua").read_bytes()
    assert len(files) == (18 if mode.solo else 21)
    prefix = ("solo-" if mode.solo else "") + ("depth-" if mode.depth else "smoke-")
    if mode.observe:
        # Keep the private probe out of the released descriptor and all other roots.
        control = checksums(mod_payload(files))
        require(
            digest(control) == "7af891528c434be6e270305318b87508eaf86e0cb0837aead00368dc4f8031ef",
            "not the reviewed 18-file field",
        )
        files[LUA + "MapScripts/" + TITLE + ".lua"] += Path(__file__).with_name("check_start.lua").read_bytes()
        prefix = "observe-" + prefix
    if mode.autumn:
        files = autumn_field(files, mode.depth)
        prefix = "autumn-" + prefix
    if mode.integration:
        prepare(files)
        prefix = "integration-"
    out = Path(tempfile.mkdtemp(prefix=prefix, dir=PRIVATE))
    folder = out / "V2"
    print("private stage:", folder, flush=True)

    def validate(folder):
        selector(folder, WORK / "game", crossing=True, solo=mode.solo, integration=mode.integration)
        subprocess.run(
            [sys.executable, "-B", "tools/lua/check.py", "--mod-root", folder, "--solo" if mode.solo else "--crossing"],
            cwd=ROOT,
            check=True,
        )

    if mode.archive or mode.integration:
        payload = mod_payload(files)
        if not mode.integration:
            require(
                digest(checksums(payload)) == "7af891528c434be6e270305318b87508eaf86e0cb0837aead00368dc4f8031ef",
                "not the reviewed 18-file field",
            )
        name = "Integration" if mode.integration else "Bellicourt"
        guide = "INTEGRATION" if mode.integration else "BELLICOURT"
        payload["INSTALL.md"] = git("show", rev + ":docs/" + guide + ".md")
        payload["REVISION.txt"] = (rev + "\n").encode("ascii")
        payload["SHA256SUMS"] = checksums(payload)
        archive_check(payload, out, f"V2-{name}-private-{rev[:12]}.zip", validate)
        return
    write_tree(folder, files)
    validate(folder)
    assert readback(folder) == files
    checks = checksums(mod_payload(files))
    (out / "SHA256SUMS").write_bytes(checks)
    (out / "SOURCE").write_text(rev + "\n")
    print("Unverified game, no install. SHA256SUMS", digest(checks))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument("--solo", action="store_true", help="only the real field; omit both studies and bonus code")
    parser.add_argument("--depth", action="store_true", help="second, longer layout instead of first smoke control")
    parser.add_argument("--archive", action="store_true", help="internal trial with its own guide; requires --solo")
    parser.add_argument("--autumn", action="store_true", help="trial on the repainted ground; requires --solo")
    parser.add_argument(
        "--observe", action="store_true", help="private first-deployment diagnostic only; requires --solo"
    )
    parser.add_argument(
        "--integration", action="store_true", help="after solo trials: verify and seal the exact three-card rehearsal"
    )
    stage(**vars(parser.parse_args()))
