"""Temperature guard for this machine's short private game probes only."""

import os
import runpy
import signal
import subprocess
import sys
import time
from pathlib import Path

# Also used by legacy launch scripts under python -I.
thermal = runpy.run_path(str(Path(__file__).with_name("twwf") / "thermal.py"))
safe, sensor = thermal["safe"], thermal["sensor"]


def guard(path, args):
    window = thermal["Window"]()
    if not safe(path, window):
        return 75
    with subprocess.Popen(args) as child:
        try:
            deadline = time.monotonic() + 90
            while True:
                try:
                    return child.wait(timeout=0.5)
                except subprocess.TimeoutExpired:
                    if not safe(path, window) or time.monotonic() >= deadline:
                        return 75
        finally:
            if child.poll() is None:
                child.terminate()
                try:
                    child.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait()


if __name__ == "__main__":
    if sys.argv[1:3] != ["bwrap", "--die-with-parent"]:
        sys.exit(2)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    os.sched_setaffinity(0, {0, 1, 8, 9})  # two physical cores, including their SMT siblings
    os.nice(max(0, 15 - os.nice(0)))
    sys.exit(guard(sensor(), sys.argv[1:]))
