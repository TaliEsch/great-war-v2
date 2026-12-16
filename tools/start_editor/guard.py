"""Host Tctl, inherited CPU envelope, and PID-namespace shutdown (W15)."""
import json
import os
from pathlib import Path
import signal
import subprocess as sp
import time


def sensor(root=Path('/sys/class/hwmon')):
    devices = [p.parent for p in root.glob('hwmon*/name') if p.read_text().strip() == 'k10temp'
               and (p.parent/'temp1_label').read_text().strip() == 'Tctl']
    device, = devices
    return device/'temp1_input'


def safe(path, limit):
    sample = int(path.read_text())
    print(f'{time.monotonic():.2f} Tctl {sample}', flush=True)
    return 0 < sample < limit


def restrict():
    cpus = {0, 1, 8, 9}
    topology = Path('/sys/devices/system/cpu')
    cores = {(topology/f'cpu{i}/topology/thread_siblings_list').read_text().strip() for i in cpus}
    if cores != {'0,8', '1,9'}:
        raise RuntimeError('unexpected CPU topology')
    os.sched_setaffinity(0, cpus)
    if os.nice(10) < 10 or not os.sched_getaffinity(0) <= cpus:
        raise RuntimeError('need two cores at low priority')


def monitor(child, path, deadline):
    while True:
        try:
            return child.wait(timeout=.5)
        except sp.TimeoutExpired:
            if not safe(path, 85000) or time.monotonic() >= deadline:
                return 75


def run(args, folder, limit):
    # Keep outer bwrap (and flock) waiting for PID 1 even on a hot abort.
    # bwrap writes child-pid before unblocking the sandbox.
    signal.signal(signal.SIGTERM, lambda *_: exit_signal())
    path = sensor()
    if not safe(path, 74000):
        return 75
    deadline = time.monotonic()+limit
    info = folder/'namespace.json'
    with info.open('xb') as fd, sp.Popen(
            [args[0], '--info-fd', str(fd.fileno()), *args[1:]], pass_fds=(fd.fileno(),),
            stdin=sp.DEVNULL) as child:
        try:
            return monitor(child, path, deadline)
        finally:
            if child.poll() is None:
                try:
                    pid = json.loads(info.read_bytes())['child-pid']
                    if pid <= 1 or str(pid) not in Path(f'/proc/{child.pid}/task/{child.pid}/children').read_text().split():
                        raise ValueError('lost sandbox')
                    os.kill(pid, signal.SIGKILL)
                except (OSError, ValueError, KeyError):
                    # Setup failed before PID 1; --die-with-parent also armed.
                    child.kill()
                child.wait()


def exit_signal():
    raise SystemExit(143)
