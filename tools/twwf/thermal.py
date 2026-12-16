"""Shared host and editor PID-namespace Tctl policy, in millidegrees Celsius."""
import os
from pathlib import Path
import runpy
import threading
import time

START = 74_000
STOP = 85_000


def sensor(root=Path('/sys/class/hwmon')):
    """Refuse missing or ambiguous CPU sensors."""
    device, = [p.parent for p in root.glob('hwmon*/name') if p.read_text().strip() == 'k10temp'
               and (p.parent/'temp1_label').read_text().strip() == 'Tctl']
    return device/'temp1_input'


def safe(path, limit=START):
    """Accept only a positive reading strictly below the applicable limit."""
    value = int(path.read_text())
    print(f'Tctl {time.monotonic():.2f} {value}', flush=True)
    return 0 < value < limit


def read(path, limit=START):
    """Fail closed when the editor cannot get a valid, safe reading."""
    try:
        if safe(path, limit):
            return
    except (OSError, ValueError):
        pass
    raise RuntimeError('temperature unsafe or unavailable')


def monitor(path, pause=time.sleep, stop=os._exit):
    """Exit the editor driver on a hot or missing reading; bwrap reaps children."""
    try:
        while True:
            pause(.5)
            read(path, STOP)
    finally:
        stop(75)


if __name__ == '__main__':
    path = Path('/temp')
    read(path)
    threading.Thread(target=monitor, args=(path,), daemon=True).start()
    runpy.run_path('/drive.py', run_name='__main__')
