"""Host side of tools/editor/launch. No input or display operations here."""
import json
import os
import signal
import time
from pathlib import Path
import re
import subprocess as sp
import sys


def check(condition, reason):
    if not condition:
        raise SystemExit(reason)


SLOTS = [Path(f'/home/tali/Tali/AI/GreatWar/editor-slot-{i}.lock') for i in (1, 2)]


def exclusive(info, stat):
    dev = stat.st_dev
    ident = f'{os.major(dev):02x}:{os.minor(dev):02x}:{stat.st_ino}'
    # editor-lock runs flock -n FD, then runs us with that same open file
    # description inherited. The short-lived flock PID may already be gone.
    return any(row[:1] == ['lock:'] and row[2:5] == ['FLOCK', 'ADVISORY', 'WRITE']
               and row[6:] == [ident, '0', 'EOF'] for row in map(str.split, info.splitlines()))


def locked():
    for fd in Path('/proc/self/fd').iterdir():
        try:
            stat = fd.stat()
        except FileNotFoundError:
            continue
        if any(path.exists() and os.path.samestat(stat, path.stat()) for path in SLOTS):
            if exclusive((Path('/proc/self/fdinfo') / fd.name).read_text(), stat):
                return
    raise SystemExit('shared editor slot required; use heavy claim and launch')


def check_processes(processes, host):
    # The coordinator permits a second *private editor*. Only recognise the
    # W3-style bwrap PID namespace with the actual editor present. Never
    # exempt the host, an arbitrary Wine prefix, an unknown EXE or a game.
    rows = [line.split(None, 2) for line in processes.splitlines()]
    check(all(len(row) == 3 for row in rows), 'unknown process')
    boxes = {n for n,c,a in rows if n.isdigit() and n != host and c == 'bwrap'
             and '--unshare-all' in a and '/drive.py' in a}
    peers = {n for n,c,a in rows if n in boxes and c == 'Public_PGTerrai'
             and 'Public_PGTerrainEditor64.exe' in a}
    check(len(peers) <= 1, 'both editors already active')
    supervisors = {a for n,c,a in rows if n in peers and c == 'bwrap'
                   and '--unshare-all' in a and '/drive.py' in a and '--clearenv' in a}
    wine = {'wineserver', 'services.exe', 'winedevice.exe', 'plugplay.exe', 'svchost.exe',
            'explorer.exe', 'rpcss.exe', 'tabtip.exe'}
    for n, comm, args in rows:
        line = comm + ' ' + args
        # A peer can bind its private Documents using the game directory
        # name. Exempt only the exact supervisor/namespace command pair.
        if comm == 'bwrap' and args in supervisors and (n in peers or n == host):
            check(not re.search(r'(?i)compatdata|SteamLaunch|\.exe\b', args), 'unexpected bind')
            continue
        if n in peers and (comm in wine or (comm in {'steam.exe', 'Public_PGTerrai'} and
                                            'Public_PGTerrainEditor64.exe' in args)):
            check(not re.search(r'(?i)TheGreatWar|compatdata|SteamLaunch', args), 'unexpected peer')
            continue
        if re.search(r'(?i)^\s*(?:\S+\.exe\b|wine|proton|greatwar|thegreatwar|public_pg|pressure-vessel|reaper\b|steam-launch-wr)|(?:[\\/ ]TheGreatWar[\\/]|[\\/]compatdata[\\/]2109370\b|SteamLaunch AppId=)', line):
            raise SystemExit('Possible game process; refusing editor')


def idle():
    processes = sp.check_output(['ps', '-Aww', '-o', 'pidns=,comm=,args='], text=True, errors='replace')
    check_processes(processes, str(Path('/proc/self/ns/pid').stat().st_ino))


def inkling(user=False):
    cmd = ['systemctl', '--no-ask-password'] + (['--user'] if user else [])
    def state():
        return sp.check_output(cmd + ['show', 'llama.service', '-p', 'LoadState', '-p', 'ActiveState'], text=True).splitlines()
    s = state()
    if user and set(s) == {'LoadState=not-found', 'ActiveState=inactive'}:
        return
    check('LoadState=loaded' in s, 'Cannot identify Inkling')
    if 'ActiveState=active' in s:
        sp.run(cmd + ['stop', 'llama.service'], check=True, timeout=30)
    check('ActiveState=inactive' in state(), 'Inkling not inactive')


def sensor(root=Path('/sys/class/hwmon')):
    paths = [p.parent/'temp1_input' for p in root.glob('hwmon*/name')
             if p.read_text().strip() == 'k10temp' and
             (p.parent/'temp1_label').read_text().strip() == 'Tctl']
    check(len(paths) == 1, 'need one k10temp Tctl')
    return paths[0]


def cool(path, limit, log):
    try:
        value = int(path.read_text())
    except (OSError, ValueError):
        value = None
    print(time.monotonic(), value, file=log, flush=True)
    return value is not None and 0 < value < limit


def supervise(child, init_fd, path, log):
    # Terminate namespace PID 1, NOT the outer bwrap monitor. PID namespace
    # teardown and monitor exit must complete before releasing the flock.
    try:
        while True:
            if not cool(path, 85000, log):
                return 75
            try:
                return child.wait(timeout=.5)
            except sp.TimeoutExpired:
                pass
    finally:
        if child.poll() is None:
            try:
                signal.pidfd_send_signal(init_fd, signal.SIGKILL)
            except ProcessLookupError:
                pass
            child.wait()


def guarded(args, run):
    # Pin as smoke-guard.py on this host. Refuse different SMT topology.
    cores = {0, 1, 8, 9}
    for i in cores:
        siblings = Path(f'/sys/devices/system/cpu/cpu{i}/topology/thread_siblings_list')
        check(siblings.read_text().strip() == f'{i%8},{i%8+8}', 'unexpected core layout')
    os.sched_setaffinity(0, cores)
    os.nice(10)
    path = sensor()
    with (run/'temperature').open('x') as log, (run/'console').open('x') as out:
        if not cool(path, 74000, log):
            print('Tctl missing, invalid or >=74 C', file=sys.stderr)
            return 75
        read, write = os.pipe()
        with os.fdopen(read) as info, sp.Popen([args[0], '--info-fd', str(write), *args[1:]],
                pass_fds=(write,), stdin=sp.DEVNULL, stdout=out, stderr=sp.STDOUT) as child:
            os.close(write)
            status = info.read()
            if not status:
                return child.wait() or 75
            pid = json.loads(status)['child-pid']
            fd = os.pidfd_open(pid)
            try:
                # Only accept the direct sandbox child; never signal a reused PID.
                check(Path(f'/proc/{pid}/status').read_text().split('PPid:')[1].split()[0]
                      == str(child.pid), 'unexpected sandbox parent')
                signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
                return supervise(child, fd, path, log)
            finally:
                os.close(fd)


def waist_inputs(recipe, outputs):
    for line in recipe.read_text().splitlines():
        if not line.startswith('type V2_WAIST_00'):
            continue
        name = line.split()[1].lower()
        if name.endswith('.ted'):
            check(name in outputs, 'missing Waist terrain')
        elif name.endswith('.sob'):
            check(all(name[:-3]+ext in outputs for ext in ('sob', 'gpd', 'cpd')), 'missing Waist layer')
        else:
            check(not any(n.startswith(name+'.') for n in outputs), 'preserve existing Waist save')


def settle(path):
    # Bounded quiet interval before normal preflight. No editor running yet.
    streak = 0
    for _ in range(80):
        value = int(path.read_text())
        check(value > 0, 'missing Tctl')
        streak = streak+1 if value < 71000 else 0
        if streak >= 3:
            return
        time.sleep(1)
    raise SystemExit('background load too high')


def main(tag, recipe, quiet=False):
    locked()
    if quiet:
        settle(sensor())
    root = Path.cwd()
    work = root / 'work'
    check(work.resolve() == work and work.is_dir(), 'work must be private local directory')
    check(work.stat().st_uid == os.getuid() and not work.stat().st_mode & 0o077, 'use chmod 700 on private work')
    sp.run(['git', 'check-ignore', '-q', 'work/probe'], check=True)
    recipe = Path(recipe).resolve()
    waist = (recipe.parent == root/'tools/woodland/editor' and recipe.name in
             ('create.steps', 'generate.steps', 'reopen.steps', 'tint.steps', 'control.steps',
              'grid.steps', 'first.steps', 'second.steps', 'zone.steps', 'claims.steps',
              'homes.steps', 'finalcheck.steps', 'heightcheck.steps', 'north.steps', 'east.steps',
              'far.steps'))
    check(waist or recipe.parent == root/'tools/editor' and recipe.name in
          ('create.steps', 'generate.steps', 'reopen.steps', 'tint.steps', 'control.steps', 'grid.steps',
           'first.steps', 'second.steps', 'zone.steps', 'banks.steps', 'claims.steps', 'homes.steps',
           'finalcheck.steps', 'heightcheck.steps'), 'unknown editor recipe')
    check(re.fullmatch('[a-zA-Z0-9_-]+', tag), 'bad run name')
    run = work / 'runs' / tag
    check(run.resolve() == run and not run.exists(), 'need fresh run directory')
    run.mkdir(mode=0o700, parents=True)
    (run/'steps').write_text(recipe.read_text())
    args = ['bwrap', '--unshare-all', '--unshare-user', '--disable-userns', '--die-with-parent', '--new-session', '--clearenv',
            '--proc', '/proc', '--dev', '/dev', '--tmpfs', '/tmp', '--tmpfs', '/run', '--dir', '/run/xdg', '--dir', '/steam']
    for d in ['bin', 'lib', 'lib64', 'sbin']:
        args.extend(['--symlink', 'usr/' + d, '/' + d])
    for d in ['/usr', '/etc/fonts', '/etc/ld.so.cache', '/etc/passwd', '/etc/group', '/etc/localtime', '/etc/X11/xkb', '/sys/devices/system/cpu']:
        args.extend(['--ro-bind', d, d])
    for d in ['proton', 'x', 'game', 'home', 'prefix', 'inputs']:
        src = work/d
        check(src.resolve() == src, 'unsafe bind')
        src.mkdir(exist_ok=True)
        args.extend(['--bind' if d in ('home','prefix','game') else '--ro-bind', str(src), '/'+d])
    maps = work/'prefix/pfx/drive_c/users/steamuser/Documents/Petroglyph/TheGreatWar/Custom_Maps'
    check(maps.resolve() == maps, 'unsafe Documents')
    outputs = {p.name.casefold() for p in maps.glob('*')}
    if waist:
        waist_inputs(recipe, outputs)
    elif recipe.stem == 'create':
        check(not any(n.startswith('v2_qc_portal') for n in outputs), 'keep previous map safe')
    else:
        layer = 'base' if recipe.stem == 'generate' else 'shared'
        check('v2_qc_portal.ted' in outputs and
              all(f'v2_qc_portal_{layer}.{ext}' in outputs for ext in ('sob', 'gpd', 'cpd')),
              'missing input map')
        if layer == 'base':
            check(not any(n.startswith('v2_qc_portal_shared') for n in outputs), 'already generated')
    if not waist and recipe.stem not in ('create', 'generate', 'reopen'):
        check('v2_bellicourt_00.ted' in outputs, 'missing W5 copy')
        for line in recipe.read_text().splitlines():
            if line.startswith('type V2_BELLICOURT_00_'):
                target = line.split()[1].lower()
                if target.endswith('.sob'):
                    check(all(target[:-3] + ext in outputs for ext in ('sob', 'gpd', 'cpd')), 'missing W5 layer')
                else:
                    check(not any(p.startswith(target + '.') for p in outputs), 'keep previous W5 layer')
    args.extend(['--bind', str(run), '/evidence', '--ro-bind', str(root/'tools/editor/drive.py'), '/drive.py'])
    env = dict(PATH='/usr/bin:/bin', HOME='/home', USER='tali', LANG='C.UTF-8', DISPLAY=':93',
               XDG_RUNTIME_DIR='/run/xdg', STEAM_COMPAT_DATA_PATH='/prefix', STEAM_COMPAT_CLIENT_INSTALL_PATH='/steam',
               STEAM_COMPAT_INSTALL_PATH='/game', VK_DRIVER_FILES='/usr/share/vulkan/icd.d/lvp_icd.json',
               __EGL_VENDOR_LIBRARY_FILENAMES='/usr/share/glvnd/egl_vendor.d/50_mesa.json', LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='2', WINE_CPU_TOPOLOGY='4:0,1,8,9', DXVK_FRAME_RATE='12', PROTON_USE_WINED3D='1', PROTON_USE_XALIA='0', DXVK_LOG_LEVEL='info', DXVK_LOG_PATH='Z:\\evidence', WINEDEBUG='-all,err+all')
    for key, val in env.items():
        args.extend(['--setenv', key, val])
    args.extend(['--chdir', '/game', '/usr/bin/python3', '-I', '/drive.py'])
    idle()
    inkling(user=True)
    inkling()
    idle()
    locked()
    # Timeout inside PID namespace: PID 1 exits with driver; kernel reaps
    # namespace children before the outer bwrap (and then flock) returns.
    raise SystemExit(guarded(args, run))


if __name__ == '__main__':
    quiet = sys.argv[1:2] == ['--settle']
    main(*sys.argv[2 if quiet else 1:], quiet=quiet)
