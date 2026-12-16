"""Shared host and editor PID-namespace Tctl policy, in millidegrees Celsius."""

import os
from pathlib import Path
import runpy
import threading
import time

LIMIT = 92_000


def sensor(root=Path("/sys/class/hwmon")):
    """Refuse missing or ambiguous CPU sensors."""
    (device,) = [
        p.parent
        for p in root.glob("hwmon*/name")
        if p.read_text().strip() == "k10temp" and (p.parent / "temp1_label").read_text().strip() == "Tctl"
    ]
    return device / "temp1_input"


def allowed(value):
    """Apply the same millidegree cutoff to admission, monitoring and evidence."""
    return 0 < value < LIMIT


def safe(path):
    """Report one CPU sample; sensor failure is never a cool reading."""
    try:
        value = int(path.read_text())
    except (OSError, ValueError):
        return False
    print(f"Tctl {time.monotonic():.2f} {value}", flush=True)
    return allowed(value)


def read(path):
    """Fail closed when the editor cannot get a valid, safe reading."""
    if not safe(path):
        raise RuntimeError("temperature unsafe or unavailable")


def monitor(path, pause=time.sleep, stop=os._exit):
    """Exit the editor driver on a hot or missing reading; bwrap reaps children."""
    try:
        while True:
            pause(0.5)
            read(path)
    finally:
        stop(75)


if __name__ == "__main__":
    path = Path("/temp")
    read(path)
    threading.Thread(target=monitor, args=(path,), daemon=True).start()
    runpy.run_path("/drive.py", run_name="__main__")
