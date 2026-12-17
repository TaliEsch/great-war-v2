"""Shared host and editor PID-namespace Tctl policy, in millidegrees Celsius."""

import os
import runpy
import sys
import threading
import time
from pathlib import Path

HOT = 92_000
LIMIT = 95_000
SECOND = 1_000_000_000
HOLD = 10 * SECOND


def sensor(root=Path("/sys/class/hwmon")):
    """Refuse missing or ambiguous CPU sensors."""
    (device,) = [
        p.parent
        for p in root.glob("hwmon*/name")
        if p.read_text().strip() == "k10temp" and (p.parent / "temp1_label").read_text().strip() == "Tctl"
    ]
    return device / "temp1_input"


def allowed(value):
    """Check one sample against the immediate limit, not the duration rule."""
    return 0 < value < LIMIT


class Window:
    """One run's uninterrupted hot interval. Only a cooler sample resets it."""

    def __init__(self, token="clear"):
        """Resume the first hot monotonic nanosecond, never a wall clock."""
        self.start = None if token == "clear" else int(token)
        self.last = self.start

    def token(self):
        """Carry the hot interval between guarded invocations, entirely in memory."""
        return "clear" if self.start is None else str(self.start)

    def accept(self, stamp, value):
        """Check one timed sample from the run or its trace."""
        if not allowed(value) or stamp < 0 or (self.last is not None and not 0 <= self.last <= stamp):
            return False
        self.last = stamp
        if value < HOT:
            self.start = None
        elif self.start is None:
            self.start = stamp
        return self.start is None or stamp - self.start < HOLD


def safe(path, window):
    """Report one CPU sample; sensor failure is never a cool reading."""
    try:
        value = int(path.read_text())
    except (OSError, ValueError):
        return False
    stamp = time.monotonic_ns()
    seconds, nanos = divmod(stamp, SECOND)
    print(f"Tctl {seconds}.{nanos:09d} {value}", flush=True)
    return window.accept(stamp, value)


def read(path, window):
    """Fail closed when the runner cannot get a valid, safe reading."""
    if not safe(path, window):
        raise RuntimeError("temperature unsafe or unavailable")


def monitor(path, window, pause=time.sleep, stop=os._exit):
    """Exit the editor driver on a hot or missing reading; bwrap reaps children."""
    try:
        while True:
            pause(0.5)
            read(path, window)
    finally:
        stop(75)


if __name__ == "__main__":
    path = Path("/temp")
    watch = Window(sys.argv[1])
    read(path, watch)
    threading.Thread(target=monitor, args=(path, watch), daemon=True).start()
    runpy.run_path("/drive.py", run_name="__main__")
