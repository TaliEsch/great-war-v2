"""Exercise only the proposed Lua. No card, export, install or activation."""

from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from .deploy import map_script, scripts, WAIST, BOURLON


def duty(stem, source):
    # V2_Field already imports the stock script. Requiring it twice would
    # overwrite the wrapped callbacks and reset the map globals.
    duty_name, proxy = {
        WAIST: ("V2_BELLEAU", "FAR_20X22_MAP_04_1917"),
        BOURLON: ("V2_CAMBRAI", "FAR_20X22_MAP_05_1918"),
    }[stem]
    text = (source / (duty_name + ".lua")).read_text()
    spec = rf"(\bbase\s*=\s*)'{proxy}'(\s*,\s*tag\s*=\s*)'TEXT_{duty_name}'"
    text, count = re.subn(spec, rf"\g<1>'{stem}'\g<2>'TEXT_{stem}'", text)
    if count != 1 or text.count("require('MapScripts.V2_Field')") != 1:
        raise ValueError("expected exactly one stock duty binding")
    local = map_script(stem).decode("ascii")
    start = "function FillTrenchDataByInstance()"
    assert local.count(start) == 1 and "require(" not in local[local.index(start) :]
    return (text + f"\nlocal instance = '{stem}'\n" + local[local.index(start) :]).encode("ascii")


def exercise(stem):
    with tempfile.TemporaryDirectory(dir="work") as tmp:
        root = Path(tmp) / "unregistered"
        shutil.copytree("mod", root)
        for name, blob in scripts(stem).items():
            dest = root / "Data/luaversions/current/lua" / name
            dest.parent.mkdir(exist_ok=True)
            with dest.open("xb") as out:
                out.write(blob)
        source = root / "Data/luaversions/current/lua/MapScripts"
        with (source / (stem + "_trial.lua")).open("xb") as out:
            out.write(duty(stem, source))
        print("Proposed coordinates only:", stem, flush=True)
        subprocess.run(
            [sys.executable, "-B", "tools/lua/check.py", "--mod-root", root, "--wood-plan", stem], check=True
        )


if __name__ == "__main__":
    for field in WAIST, BOURLON:
        exercise(field)
