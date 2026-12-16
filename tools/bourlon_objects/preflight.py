"""Namespace-side additions to the shared watch and driver."""
import os
from pathlib import Path
import runpy


def readonly(mounts, init=False):
    required = {'/game/Data'}
    if not init:
        required.add('/prefix/pfx/drive_c/users/steamuser/Documents/Petroglyph/TheGreatWar/Custom_Maps')
    return required <= {m[4] for m in map(str.split,mounts) if 'ro' in m[5].split(',')}


if __name__ == '__main__':
    init = os.environ.get('INIT_ONLY')=='1'
    if (os.getppid()!=1 or os.environ.get('LP_NUM_THREADS')!='1' or os.nice(0)!=19 or
            os.sched_getaffinity(0)!={0} or not readonly(Path('/proc/self/mountinfo').read_text().splitlines(),init)):
        raise SystemExit('not a sterile reopen')
    print('initialise prefix only' if init else 'read-only Data and Custom_Maps, cpu0 nice19 lp1',flush=True)
    runpy.run_path('/watch.py',run_name='__main__')
