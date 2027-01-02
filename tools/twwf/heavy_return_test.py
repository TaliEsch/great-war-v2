"""Private Hardécourt and Pimprez recording probes. Never modify a player adapter or its pins."""

import subprocess
import tempfile
from dataclasses import dataclass
from pathlib import Path

from tools.twwf import game_data, march, pilot, player_front
from tools.twwf import package as pkg

GUIDE = "docs/tests/heavy-return.md"
PIMPREZ_GUIDE = "docs/tests/pimprez-return.md"
HELPER = "V2_TESTHeavyReturn.lua"
SOURCES = {
    march.SCRIPTS + HELPER: "tools/lua/" + HELPER,
    **{
        pkg.LUA + name: "mod/" + pkg.LUA + name
        for name in ("V2/V2_Scars.lua", "V2/Mechanics/scars.lua", "V2/Mechanics/scarsData.lua")
    },
}
RULES = march.SCRIPTS + "V2_MarchRules.lua"
ORDERS = march.SCRIPTS + "V2_MarchOrders.lua"
ENV = b"    return env\nend"
BIND = b"V2Engine.Get_Native_Recreate_Suppressed, bind_hg)"


@dataclass(frozen=True)
class _Binding:
    """Named TEST-only Heavy Return binding profile."""

    name: str
    description: str
    label: str
    subtitle: str
    attach: bytes
    profile: str | None


def _seams(attach):
    return {
        RULES: (ENV, b"    require('MapScripts.V2_TESTHeavyReturn').install(env)\n" + ENV),
        ORDERS: (BIND, BIND[:-1] + b", require('MapScripts.V2_TESTHeavyReturn')." + attach + b")"),
    }


HARDECOURT = _Binding(
    name="heavy-return",
    description=(
        "Fresh Allied campaign. Record a Heavy barrage at Hardécourt and follow it back to the map. No visual replay."
    ),
    label="HEAVY RETURN",
    subtitle="ALLIES   /   PERONNE D1 1916",
    attach=b"attach",
    profile=None,
)
PIMPREZ = _Binding(
    name="pimprez-return",
    description=(
        "Fresh Allied campaign. Record a Heavy barrage at Pimprez (38:1) and follow it back to the map."
        " No visual replay."
    ),
    label="PIMPREZ RETURN",
    subtitle="ALLIES   /   NOYON D0 1916",
    attach=b"attach_pimprez",
    profile="pimprez",
)
SEAMS = _seams(HARDECOURT.attach)
PIMPREZ_SEAMS = _seams(PIMPREZ.attach)


def _overlay(rev):
    blobs = pkg.snapshot(rev, SOURCES.values())
    return {dest: blobs[src] for dest, src in SOURCES.items()}


def _player_subset(rev, files, seams=SEAMS):
    """Reverse just the two calls and four additions; run the unchanged player checks."""
    game_data.unique_scripts([Path(k) for k in files if k.lower().endswith(".lua")])
    rest = {k: v for k, v in files.items() if k not in {pkg.META, pkg.ART}}
    for name, value in _overlay(rev).items():
        pkg.require(rest.pop(name, None) == value)
    for name, (old, new) in seams.items():
        data = rest.get(name, b"")
        pkg.require(data.count(new) == 1)
        rest[name] = data.replace(new, old)
    player_front.check_player(rest)
    return rest


def _payload(rev, pair, order, art, binding):
    """Leave all field relays, campaign rules, AI and other adapters byte-identical."""
    seams = _seams(binding.attach)
    base = player_front.assemble(rev, pair, order, art)
    pkg.require(not base.keys() & SOURCES.keys())
    files = base | _overlay(rev)
    for name, (old, new) in seams.items():
        pkg.require(files[name].count(old) == 1 and b"V2_TEST" not in files[name])
        files[name] = files[name].replace(old, new)
    pkg._test_identity(files, binding.name, binding.description, binding.label, binding.subtitle)
    pkg.require(_player_subset(rev, files, seams) == {k: v for k, v in base.items() if k not in {pkg.META, pkg.ART}})
    return files


def payload(rev, pair, order, art):
    """Assemble the default Hardécourt (40:2) Heavy Return TEST payload."""
    return _payload(rev, pair, order, art, HARDECOURT)


def pimprez_payload(rev, pair, order, art):
    """Assemble the separate Pimprez (38:1) Heavy Return TEST payload."""
    return _payload(rev, pair, order, art, PIMPREZ)


def _replay_profile(root, stock, profile):
    lua, paths = pilot.replay_inputs(root, stock)
    cmd = [lua, "tools/lua/test_heavy_return.lua", paths[0]]
    if profile is not None:
        cmd.append(profile)
    subprocess.run(cmd, cwd=pkg.ROOT, check=True)


def replay(root, stock=None):
    """Exercise the Hardécourt recording path against the actual TEST extraction."""
    _replay_profile(root, stock, HARDECOURT.profile)


def pimprez_replay(root, stock=None):
    """Exercise the Pimprez recording path against the actual TEST extraction."""
    _replay_profile(root, stock, PIMPREZ.profile)


def _verify_extracted(rev, root, stock, pair, binding):
    files = player_front.campaign_files(root)
    game_data.check_xml(root, stock)
    rest = _player_subset(rev, files, _seams(binding.attach))
    with tempfile.TemporaryDirectory(dir=pkg.WORK, prefix=binding.name + "-") as tmp:
        campaign = Path(tmp) / "campaign"
        pkg.stage(campaign, {k: v for k, v in rest.items() if k.endswith(".lua") and k not in pair})
        game_data.check_lua(campaign, stock, pkg.WORK / "web/manual.txt")
        player = Path(tmp) / "player"
        pkg.stage(player, rest)
        player_front.replay(player, stock)


def _exercise(rev, root, stock, pair):
    _verify_extracted(rev, root, stock, pair, HARDECOURT)
    replay(root, stock)


def _exercise_pimprez(rev, root, stock, pair):
    _verify_extracted(rev, root, stock, pair, PIMPREZ)
    pimprez_replay(root, stock)


def build(art=None):
    """Seal the Hardécourt TEST-only kit without installing it or starting a game."""
    return player_front.seal_test(GUIDE, HARDECOURT.name, payload, _exercise, art)


def build_pimprez(art=None):
    """Seal the Pimprez TEST-only kit without installing it or starting a game."""
    return player_front.seal_test(PIMPREZ_GUIDE, PIMPREZ.name, pimprez_payload, _exercise_pimprez, art)
