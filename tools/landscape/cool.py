"""Passive admission only, before taking a slot. No retries of an editor job."""
from pathlib import Path
import runpy
import time

if __name__ == '__main__':
    path = runpy.run_path('tools/smoke-guard.py')['sensor']()
    consecutive = 0
    end = time.monotonic() + 360
    while time.monotonic() < end:
        value = int(path.read_text())
        if not 0 < value < 85000:
            raise SystemExit('unsafe or unreadable Tctl')
        consecutive = consecutive + 1 if value < 64000 else 0
        if consecutive >= 8:
            print('cool admission', value)
            break
        time.sleep(2)
    else:
        raise SystemExit('no cool window')
