"""Thermal watch inside the editor PID namespace, before X or Proton starts."""
import os
from pathlib import Path
import runpy
import threading
import time


def read(path, limit):
    try:
        temp = int(path.read_text())
        print('Tctl', round(time.monotonic(), 2), temp, flush=True)
        if 0 < temp < limit:
            return
    except (OSError, ValueError):
        pass
    raise RuntimeError('temperature unsafe or unavailable')


def monitor(path, pause=time.sleep, stop=os._exit, cold=False):
    try:
        while True:
            pause(.5)
            read(path, 80000 if cold else 85000)
    finally:
        # Exit the driver itself. Keep bwrap and editor-lock alive until
        # the PID namespace has been torn down, including all Wine children.
        stop(75)


if __name__ == '__main__':
    path = Path('/temp')
    cold = os.environ.get('COLD_SEAM') == '1'
    read(path, 58000 if cold else 62000)
    threading.Thread(target=monitor, args=(path,), kwargs=dict(cold=cold), daemon=True).start()
    runpy.run_path('/drive.py', run_name='__main__')
