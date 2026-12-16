"""Temperature guard for this machine's short private game probes only."""
from pathlib import Path
import os
import signal
import subprocess
import sys
import time


def sensor():
    files = [p.parent / 'temp1_input' for p in Path('/sys/class/hwmon').glob('hwmon*/name')
             if p.read_text().strip() == 'k10temp' and (p.parent / 'temp1_label').read_text().strip() == 'Tctl']
    if len(files) != 1:
        raise RuntimeError('Require one k10temp Tctl input')
    return files[0]


def safe(path, limit):
    value = int(path.read_text())
    print(f'Tctl {time.monotonic():.2f} {value}', flush=True)
    return 0 < value < limit


def guard(path, args):
    if not safe(path, 62000):
        return 75
    with subprocess.Popen(args) as child:
        try:
            deadline = time.monotonic() + 90
            while True:
                try:
                    return child.wait(timeout=.5)
                except subprocess.TimeoutExpired:
                    if not safe(path, 85000) or time.monotonic() >= deadline:
                        return 75
        finally:
            if child.poll() is None:
                child.terminate()
                try:
                    child.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait()


if __name__ == '__main__':
    if sys.argv[1:3] != ['bwrap', '--die-with-parent']:
        sys.exit(2)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    os.sched_setaffinity(0, {0, 1, 8, 9})  # two physical cores, including their SMT siblings
    os.nice(max(0, 15 - os.nice(0)))
    sys.exit(guard(sensor(), sys.argv[1:]))
