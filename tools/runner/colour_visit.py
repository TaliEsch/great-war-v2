"""Validate the closed evidence of exactly one new visit; the guard controls file moves."""

import re

from tools.runner.guard_files import digest, regular, require


def colour_preference(visit):
    require(visit in (1, 2, 3))
    look = b"neutral_daylight" if visit == 1 else b"warm"
    return b'{"schema":1,"ui":{"colour_look":"' + look + b'"},"mods":{}}'


def colour_logs(folder, names, visit):
    require(visit in (1, 2, 3))
    # Different PIDs on each side of a game are normal. A single clear cannot cover a reload.
    clients = 0
    sums = {}
    for name in names:
        require(re.fullmatch(r"(?:client-)?step4-[1-9][0-9]*\.log", name))
        raw = regular(folder / name, 16 << 20)
        require(raw)
        if name.startswith("client-"):
            clients += 1
            clears = [row for row in raw.splitlines() if b"event=gfx_latch_cleared" in row]
            require(len(clears) == 1 and re.fullmatch(rb"utc=\S+ event=gfx_latch_cleared frames=3", clears[0]))
        sums[name] = digest(raw)
    require(clients == {1: 2, 2: 1, 3: 2}[visit] and len(sums) == 2 * clients)
    return sums
