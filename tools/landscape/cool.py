"""Passive admission only, before taking a slot. No retries of an editor job."""
from pathlib import Path
import runpy
import time

if __name__ == '__main__':
    thermal = runpy.run_path('tools/twwf/thermal.py')
    path = thermal['sensor']()
    consecutive = 0
    end = time.monotonic() + 360
    while time.monotonic() < end:
        value = int(path.read_text())
        if not 0 < value < thermal['STOP']:
            raise SystemExit('unsafe or unreadable Tctl')
        consecutive = consecutive + 1 if value < thermal['START'] else 0
        if consecutive >= 6:
            print('cool admission', value)
            break
        time.sleep(2)
    else:
        raise SystemExit('no cool window')
