"""Copy 2 supervisor, outside the game service. Never touch another job's controls."""

import os
import re
import runpy
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
P = runpy.run_path(str(ROOT / "progress.py"))
require = P["require"]
CONTROL = Path.home() / "setup" / "copy2.sh"
START_SECONDS = 15
DRAIN_SECONDS = 180
PAIRED_HOT = 88_000


def game_state():
    result = subprocess.run(
        ["systemctl", "--user", "is-active", "copy2-game.service"],
        check=False,
        capture_output=True,
        text=True,
        timeout=1,
    )
    return {
        (0, "active"): "open",
        (0, "reloading"): "open",
        (3, "activating"): "starting",
        (3, "deactivating"): "draining",
        (3, "inactive"): "closed",
        (3, "failed"): "closed",
        (4, "unknown"): "closed",
        (4, "inactive"): "closed",
    }.get((result.returncode, result.stdout.strip()))


def status():
    result = subprocess.run([CONTROL, "status"], check=True, capture_output=True, text=True, timeout=4)
    state, count, *_ = result.stdout.splitlines()
    require(state in ("OPEN", "STARTING", "DRAINING", "CLOSED") and re.fullmatch(r"programs left: [0-9]+", count))
    return state == "OPEN", state == "CLOSED" and count == "programs left: 0"


def close(name):
    # The same run-bound, serialized stop as the operator. No second attempt.
    result = subprocess.run([CONTROL, "stop", name], timeout=20, check=False)
    if result.returncode:
        print("stop reason=operator need=shutdown got=unconfirmed", flush=True)


def drain(record=None):
    until = time.monotonic() + DRAIN_SECONDS
    while time.monotonic() < until:
        if record:
            record.check()
        if status() == (False, True):
            if record:
                record.check()
            print("CLOSED programs left: 0", flush=True)
            return
        time.sleep(0.25)
    raise ValueError("drain unconfirmed")


class Lifetime:
    """Serve the point gates until closure begins; never issue a permit through drain."""

    def __init__(self, root, thermal):
        self.paired = root / ".game-run-active"
        self.hot_since = None
        self.until = time.monotonic() + START_SECONDS
        self.opened = False
        self.thermal = thermal
        self.window = thermal["Window"]()
        self.peak = 0

    def sample(self):
        # Preserve the game's own paired, memory and time caps. Reject a bad sensor or 95°C now.
        value = int(self.thermal["sensor"]().read_text())
        if value > self.peak:
            print(f"Copy 2 peak Tctl {value}", flush=True)
            self.peak = value
        now = time.monotonic_ns()
        require(self.window.accept(now, value))
        try:
            self.paired.lstat()
        except FileNotFoundError:
            self.hot_since = None
            return
        if value < PAIRED_HOT:
            self.hot_since = None
        elif self.hot_since is None:
            self.hot_since = now
        require(self.hot_since is None or now - self.hot_since < self.thermal["HOLD"])

    def __call__(self):
        self.sample()
        state = game_state()
        require(state is not None)
        if state == "open":
            self.opened = True
        elif self.opened or state == "draining":
            return False
        else:
            require(time.monotonic() < self.until)
        return True


def watch(root, name):
    record = P["Record"](root, "2", name)
    # A successful or interrupted start spends this job. Do not unlink even on failure.
    (record.folder / "operator.started").touch(mode=0o600, exist_ok=False)
    try:
        record.check()
        thermal = runpy.run_path(str(root / "thermal.py"))
        P["supervise"](root, "2", name, Lifetime(root, thermal), record)
        drain(record)
    except BaseException:
        try:
            record.stop()
        finally:
            try:
                close(name)
            finally:
                drain()
        raise


def main(root, args):
    os.umask(0o077)
    mode, name, *extra = args
    require(re.fullmatch(P["RUN"], name))
    require(not extra or mode == "permit")
    if mode == "watch":
        watch(root, name)
    elif mode == "flush":
        P["Record"](root, "2", name).stop()
    else:
        require(mode == "permit")
        (pid,) = extra
        require(int(pid) > 1)
        P["permit"](root, "2", name, int(pid))


if __name__ == "__main__":
    try:
        main(ROOT, sys.argv[1:])
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"stop reason=operator need=active got={type(error).__name__}", flush=True)
        sys.exit(75)
