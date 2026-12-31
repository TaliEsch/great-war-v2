"""Seal one isolated TEST-only probe. No install or launch."""

import argparse
import os
import subprocess
import tempfile
from functools import partial
from pathlib import Path

from tools.twwf import (
    ai_cheats,
    bellicourt_grid_test,
    breach,
    game_data,
    heavy_return_test,
    held_ground_test,
    impact_test,
    indian_crews_test,
    legion_sappers_test,
    rain_showers_test,
    scars_look_test,
    scars_stock_test,
    trench_shock_test,
    winter_fog_test,
)
from tools.twwf import (
    package as pkg,
)

_MODULE_BUILDERS = {
    "ai-cheats": ai_cheats.build,
    "heavy-return": heavy_return_test.build,
    "held-ground": held_ground_test.build,
    "hg-return": partial(held_ground_test.build, continuation=True),
    "hg-grid": bellicourt_grid_test.build,
    "impacts": impact_test.build,
    "indian-crews": indian_crews_test.build,
    "pimprez-return": heavy_return_test.build_pimprez,
    "rain-showers": rain_showers_test.build,
    "sappers": legion_sappers_test.build,
    "scars-look": scars_look_test.build,
    "scars-stock": scars_stock_test.build,
    "trench-shock": trench_shock_test.build,
    "winter-fog": winter_fog_test.build,
}


def _build_standalone(winner, scale):
    if winner in _MODULE_BUILDERS:
        pkg.require(scale is None)
        return _MODULE_BUILDERS[winner]()
    if winner == "layers":
        pkg.require(scale is None)
        rev = pkg.revision(pkg.LAYERS_GUIDE)
        return pkg.layers_archive(rev, Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK)))
    if winner == "bombers":
        pkg.require(scale is None)
        rev = pkg.revision(pkg.BOMBERS_GUIDE)
        src = pkg.WORK / "game/ModTools/src"
        pkg.bombers_stock(src)
        out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))
        return pkg.bombers_archive(rev, out, lambda root: game_data.check_xml(root, src))
    if winner == "modsettings":
        pkg.require(scale is None)
        rev = pkg.revision(pkg.MODSETTINGS_GUIDE)
        src = pkg.WORK / "game/ModTools/src"
        out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))
        return pkg.modsettings_archive(rev, out, lambda root: game_data.check_xml(root, src))
    return None


def build(*, winner, scale):
    """Check the private stock family and exercise extracted scripts in the Lua harness."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    lua = Path(os.environ.get("TWWF_CHECK_ENV", pkg.WORK / "checks")) / "usr/bin/lua5.1"
    if winner in pkg.CAMPAIGN_GUIDES:
        pkg.require(scale is None)
        rev = pkg.revision(pkg.CAMPAIGN_GUIDES[winner])
        src = pkg.WORK / "game/ModTools/src"
        stock_check = {
            "rain": pkg.rain_stock,
            "reserve": pkg.reserve_stock,
            "intel": pkg.intel_stock,
            "turn": pkg.turn_stock,
            "siege": pkg.siege_stock,
            "sidings": pkg.sidings_stock,
            "railheads": pkg.railheads_stock,
        }.get(winner)
        if stock_check:
            stock_check(src)
        out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))

        def check_campaign(root):
            game_data.check_xml(root, src)
            if winner == "rain":
                pkg.rain_rule((root / "Data/XML/V2_Rain.xml").read_bytes())
                pkg.rain_buyer(lua, root, src)

        return pkg.campaign_archive(rev, out, check_campaign, kit=winner)
    standalone = _build_standalone(winner, scale)
    if standalone is not None:
        return standalone
    readers = {
        "deepfront": (pkg.ENTRENCH_GUIDE, partial(pkg.advance_archive, mode="deepfront"), "front_memory"),
        "recreate": (pkg.HELD_GUIDE, pkg.recreate_archive, "front_memory"),
        "c5": (pkg.LINE_GUIDE, partial(pkg.advance_archive, mode="c5"), "front_memory"),
        "ai": (pkg.MEASURE_GUIDE, pkg.measure_archive, "test_entry"),
        "ai-stage1": (pkg.STAGE1_AI_GUIDE, pkg.stage1_ai_archive, "test_enemy_commander"),
        "ai-stage2": (pkg.STAGE2_AI_GUIDE, pkg.stage2_ai_archive, "test_enemy_commander_stage2"),
        "ai-stage5": (pkg.STAGE5_AI_GUIDE, pkg.stage5_ai_archive, "test_trench_siting"),
        "ai-stage6": (pkg.STAGE6_AI_GUIDE, pkg.stage6_ai_archive, "test_enemy_commander_strategic"),
        "c6": (pkg.RELOAD_GUIDE, partial(pkg.advance_archive, mode="c6"), "front_memory"),
        "c4": (pkg.DAMAGE_GUIDE, partial(pkg.advance_archive, mode="c4"), "front_memory"),
        "holdline": (pkg.HOLDLINE_GUIDE, pkg.holdline_archive, "test_verdun"),
        "occupation": (pkg.OCCUPATION_GUIDE, pkg.occupation_archive, "test_verdun"),
        "verdun": (pkg.VERDUN_GUIDE, pkg.verdun_archive, "test_verdun"),
        "about": ("docs/tests/about-face.md", partial(pkg.advance_archive, mode="about"), "test_breach"),
        "ornes": (pkg.ORNES_GUIDE, partial(pkg.advance_archive, mode="ornes"), "front_memory"),
        "recovery": (pkg.RECOVERY_GUIDE, partial(pkg.advance_archive, mode="recovery"), "front_memory"),
        "network": (pkg.LANDING_GUIDE, partial(pkg.advance_archive, mode="network"), "front_memory"),
        "landing": (pkg.LANDING_GUIDE, partial(pkg.advance_archive, mode="landing"), "front_memory"),
        "c3": (pkg.ADVANCE_GUIDE, pkg.advance_archive, "front_memory"),
        "c1": (pkg.REVISIT_GUIDE, pkg.revisit_archive, "front_memory"),
        "c2": (pkg.ROSTER_GUIDE, pkg.roster_archive, "front_memory"),
        "carry": (pkg.CARRY_GUIDE, pkg.carry_archive, "front_memory"),
        "upkeep": (pkg.UPKEEP_GUIDE, pkg.upkeep_archive, "front_memory"),
        "commission": (pkg.COMMISSION_GUIDE, pkg.commission_archive, "front_memory"),
        "amiens": (pkg.AMIENS_GUIDE, pkg.amiens_archive, "front_memory"),
        "bread": (pkg.BREAD_GUIDE, pkg.bread_archive, "front_memory"),
        "token": (pkg.TOKEN_GUIDE, pkg.token_archive, "front_memory"),
        "drill": (pkg.DRILL_GUIDE, pkg.drill_archive, "test_drill"),
        "breach": (breach.GUIDE, breach.archive, "test_breach"),
        "joints": (pkg.JOINTS_GUIDE, partial(pkg.sites_archive, joints=True), "survey"),
        "sites": (pkg.SITES_GUIDE, pkg.sites_archive, "survey"),
        "omit": (pkg.SWITCH_GUIDE, pkg.omit_archive, "test_switch"),
        "switch": (pkg.SWITCH_GUIDE, pkg.switch_archive, "test_switch"),
        "offset": (pkg.OFFSET_GUIDE, pkg.offset_archive, "offset"),
        "sweep": (pkg.OFFSET_GUIDE, pkg.sweep_archive, "offset"),
        "salvage": (pkg.SALVAGE_GUIDE, pkg.salvage_archive, "salvage"),
        "approach": (pkg.APPROACH_GUIDE, pkg.approach_archive, "block"),
        "wallet": (pkg.WALLET_GUIDE, pkg.wallet_archive, "test_wallet"),
        "duty": (pkg.DUTY_GUIDE, pkg.duty_archive, "test_wallet"),
        "silent": (pkg.SILENT_GUIDE, pkg.silent_archive, "test_wallet"),
        "entry": (pkg.ENTRY_GUIDE, pkg.entry_archive, "test_entry"),
    }
    reader = readers.get(winner)
    if winner in ("route", "march", "flank"):
        pkg.require(scale is None)
        rev = pkg.revision(pkg.FLANK_GUIDE if winner == "flank" else pkg.ROUTE_GUIDE)
        return pkg.route_archive(
            rev,
            Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK)),
            lua,
            march=winner == "march",
            flank=winner == "flank",
        )
    if winner in ("ground", "dig"):
        pkg.require(scale is None)
        rev = pkg.revision(pkg.GROUND_GUIDE)
        return pkg.ground_archive(rev, Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK)), lua, dig=winner == "dig")
    rev = pkg.revision(reader[0] if reader else pkg.TEST_GUIDE)
    src = pkg.WORK / "game/ModTools/src"
    if winner == "amiens":
        pkg.intel_stock(src)
    if not reader or winner in {
        "deepfront",
        "recreate",
        "c5",
        "c6",
        "c4",
        "c3",
        "holdline",
        "occupation",
        "verdun",
        "about",
        "ornes",
        "recovery",
        "network",
        "landing",
        "c1",
        "c2",
        "carry",
        "salvage",
        "offset",
        "sweep",
        "switch",
        "omit",
        "sites",
        "joints",
        "drill",
    }:
        pkg.front_stock(src)

    def validate(root):
        _replay(root, reader, winner, scale, lua)

    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))
    if reader:
        pkg.require(scale is None)
        return reader[1](rev, out, validate)
    return pkg.finish_archive(rev, out, winner=winner, scale=scale, validate=validate)


def _replay(root, reader, winner, scale, lua):
    """Run only the sealed script pair against offline engine doubles."""
    src = pkg.WORK / "game/ModTools/src"
    script = reader[2] if reader else "finish"
    if winner == "amiens":
        winner = "bread"  # The second rule has only research XML and text, no Lua entry.
    params = [] if reader else [winner, str(scale)]
    if winner in {
        "recreate",
        "ai",
        "duty",
        "sweep",
        "joints",
        "omit",
        "token",
        "bread",
        "commission",
        "upkeep",
        "c2",
        "carry",
        "c1",
        "c3",
        "holdline",
        "occupation",
        "about",
        "ornes",
        "recovery",
        "network",
        "landing",
        "c4",
        "c6",
        "c5",
        "deepfront",
    }:
        params.append(winner)
    paths = [str(root / pkg.LUA) + "/", str(src / "lua") + "/"]
    controls = {
        "upkeep": ("longwy", "11"),
        "deepfront": ("offer", "11"),
        "recreate": ("clock", "11"),
        "c5": ("offer", "11"),
        "c6": ("offer", "11"),
        "c4": ("offer", "11"),
        "about": ("setup", "11"),
        "ornes": ("setup", "11"),
        "recovery": ("offer", "11"),
        "network": ("offer", "11"),
        "landing": ("offer", "11"),
        "c3": ("offer", "11"),
        "salvage": ("offer", "11"),
        "c2": ("offer", "11"),
        "carry": ("offer", "11"),
        "c1": ("clock", "40"),
    }
    if winner in controls:
        subprocess.run([lua, "tools/lua/finish.lua", *paths, *controls[winner]], cwd=pkg.ROOT, check=True)
    if winner in {
        "upkeep",
        "commission",
        "bread",
        "drill",
        "breach",
        "recreate",
        "c2",
        "ai-stage1",
        "ai-stage2",
        "ai-stage5",
        "ai-stage6",
    }:
        game_data.check_xml(root, src)
    if winner in {
        "about",
        "holdline",
        "occupation",
        "verdun",
        "ornes",
        "recovery",
        "network",
        "landing",
        "c3",
        "c4",
        "c6",
        "c5",
        "deepfront",
    }:
        game_data.check_xml(root, src)
        field = (
            "verdun"
            if winner in {"occupation", "holdline"}
            else "ornes"
            if winner == "about"
            else winner
            if winner in {"verdun", "ornes"}
            else "network"
            if winner in {"network", "recovery"}
            else "second"
        )
        subprocess.run([lua, "tools/lua/ground.lua", paths[1], paths[0], field], cwd=pkg.ROOT, check=True)
    if winner == "about":
        subprocess.run([lua, "tools/lua/front_memory.lua", *paths, "about"], cwd=pkg.ROOT, check=True)
    if winner in {"approach", "sites", "joints"}:
        paths.reverse()
    subprocess.run(
        [lua, f"tools/lua/{script}.lua", *paths, *params],
        cwd=pkg.ROOT,
        check=True,
    )


def parse_args(argv=None):
    """Parse and validate CLI arguments for tools.finish."""
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument(
        "--TEST",
        required=True,
        choices=(
            "ai",
            "ai-stage1",
            "ai-stage2",
            "ai-stage5",
            "ai-stage6",
            "approach",
            "attacker",
            "defender",
            "clock",
            "hq",
            "offer",
            "salvage",
            "offset",
            "sweep",
            "switch",
            "omit",
            "sites",
            "joints",
            "drill",
            "breach",
            "token",
            "amiens",
            "bread",
            "commission",
            "upkeep",
            "c1",
            "c3",
            "holdline",
            "occupation",
            "verdun",
            "about",
            "ornes",
            "recovery",
            "network",
            "landing",
            "c4",
            "deepfront",
            "recreate",
            "c5",
            "c6",
            "c2",
            "carry",
            "wallet",
            "ground",
            "dig",
            *pkg.CAMPAIGN_GUIDES,
            "layers",
            "bombers",
            "modsettings",
            *_MODULE_BUILDERS,
            "entry",
            "route",
            "march",
            "flank",
            "silent",
            "duty",
        ),
        dest="winner",
        help="private campaign, AI entry, result, budget, route, flank, ground, dig or terminal map test",
    )
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--scale", type=int, choices=(1, 2), help="1 ordinary, 2 great (requested only)")
    mode.add_argument("--multiplier", type=int, choices=(11, 40), help="clock or hq: 11 stock, 40 probe")
    args = parser.parse_args(argv)
    if (args.winner in {"clock", "hq"}) != (args.multiplier is not None) or (
        args.winner in {"attacker", "defender"}
    ) != (args.scale is not None):
        parser.error("clock or hq: --multiplier; winner: --scale; the remaining tests take neither")
    return args


if __name__ == "__main__":
    args = parse_args()
    build(winner=args.winner, scale=11 if args.winner == "offer" else args.multiplier or args.scale)
