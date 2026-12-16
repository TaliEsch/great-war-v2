"""Host side of tools/landscape/launch. No input or display operations here."""
import fcntl
import hashlib
import os
from pathlib import Path
import re
import runpy
import subprocess as sp
import sys


def check(condition, reason):
    if not condition:
        raise SystemExit(reason)


LOCK = Path('/home/tali/Tali/AI/GreatWar/editor-lock')
SLOTS = tuple(LOCK.with_name(f'editor-slot-{i}.lock') for i in (1, 2))


def held(pid):
    # editor-lock opens a descriptor in bash and flocks it in a short-lived
    # subprocess. Check fdinfo for the actual locked open file description;
    # /proc/locks can report the exited flock PID, not the living shell.
    base = Path('/proc')/str(pid)
    for fd in (base/'fd').iterdir():
        try:
            stat = fd.stat()
            if not any(os.path.samestat(stat, path.stat()) for path in SLOTS):
                continue
            dev = stat.st_dev
            ident = f'{os.major(dev):02x}:{os.minor(dev):02x}:{stat.st_ino}'
            for line in (base/'fdinfo'/fd.name).read_text().splitlines():
                parts = line.split()
                if (len(parts) == 9 and parts[0] == 'lock:' and
                        parts[2:5] == ['FLOCK','ADVISORY','WRITE'] and parts[6:] == [ident,'0','EOF']):
                    return stat.st_ino
        except FileNotFoundError:
            continue  # e.g. transient directory fd


def locked():
    mine = held('self')
    check(mine and mine == held(os.getppid()), 'editor slot required; use heavy claim and launch')
    return mine


def peer(pid, parents, mine):
    # Only discount descendants of the other live editor-slot owner. A
    # similarly named Wine process elsewhere must still stop the launch.
    seen = set()
    while pid in parents and pid not in seen:
        seen.add(pid)
        parent, command = parents[pid]
        if re.match(r'^(?:/bin/)?bash '+re.escape(str(LOCK))+r' (?!\-\-game\b)', command):
            try:
                other = held(pid)
            except OSError:
                return False
            return other and other != mine
        pid = parent
    return False


def idle(mine=None):
    processes = sp.check_output(['ps', '-Aww', '-o', 'pid=,ppid=,comm=,args='], text=True, errors='replace')
    parents = {}
    suspect = []
    for line in processes.splitlines():
        match = re.match(r'^\s*(\d+)\s+(\d+)\s+(\S+)\s+(.*)', line)
        if match:
            pid, parent, name, args = match.groups()
            parents[pid] = (parent, args)
            line = name+' '+args
        if re.search(r'(?i)^\s*(?:\S+\.exe\b|wine|proton|greatwar|thegreatwar|public_pg|pressure-vessel|reaper\b|steam-launch-wr)|(?:[\\/ ]TheGreatWar[\\/]|[\\/]compatdata[\\/]2109370\b|SteamLaunch AppId=)', line):
            suspect.append((pid if match else None, line))
    for pid, line in suspect:
        if (mine and pid and not re.search(r'(?i)Client(?:Launcher)?G\d+|InstanceServerG|SteamLaunch AppId=|compatdata[\\/]2109370', line)
                and peer(pid, parents, mine)):
            continue
        raise SystemExit('Possible game process; refusing editor (' + ('shell or tool' if line.split()[0] in ('bash', 'sh', 'node', 'python3') else 'other') + ')')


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


source = runpy.run_path(str(Path(__file__).with_name('source.py')))


TERRAIN = {'original': source['TED'],
           'pair8': '5ebb702de7b5ceff7ce38c1fb1703d7a7db4b84db58aea3484543a0268d16c53',
           'pair7': '0d029371b9154302a8791cbca7ad8106fe595fafb8eba028718dc8ac7f819a11',
           'pair6': 'c21f2045b431c6b522e03bc67e70cced7e14e291c5b4fa54e18dd6aa835df8ac',
           'groves3': 'a80ab940c6c1be46e610b7d3627e1409d62f3cbc8bbae57aa711bb1e6cfbc89c',
           'groves2': 'b7c2faf8cb3706e04e9bf8e252c9d19fc8709b04a89b5c693e7ef420ad29ebbd',
           'pilot1': '838b5c9fda8cb94b7ca20067d6a657c0db40c47e216d6306ccb713c53d76d019'}


def approved(recipe):
    folder = Path(__file__).resolve().parent
    check(recipe.parent == folder and recipe.resolve() == recipe, 'bad recipe path')
    pins = dict(reversed(line.split()) for line in (folder/'recipes.sha256').read_text().splitlines())
    steps = recipe.read_bytes()
    check(hashlib.sha256(steps).hexdigest() == pins.get(recipe.name), 'unreviewed recipe')
    return steps


def main(tag, name, candidate='original'):
    os.umask(0o077)
    check(os.sched_getaffinity(0)=={0} and os.nice(0)>=15, 'use taskset and nice')
    slot = locked()
    root = Path.cwd()
    work = root/'work'
    source['private'](work, True)
    sp.run(['git', 'check-ignore', '-q', 'work/probe'], check=True)
    recipe = root/'tools/landscape'/(name+'.steps')
    steps = approved(recipe)
    writable = name.startswith('save-')
    check(candidate == 'original' if writable else candidate in TERRAIN, 'bad input')
    check(re.fullmatch('[a-zA-Z0-9_-]+', tag), 'bad run name')
    # Two workers may run; two jobs may never use the same writable tree.
    prefix_lock = os.open(work, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    fcntl.flock(prefix_lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    run = work / 'runs' / tag
    check(run.resolve() == run and not run.exists(), 'need fresh run directory')
    run.mkdir(mode=0o700, parents=True)
    (run/'steps').write_bytes(steps)
    source['verify_data'](work/'game/Data')
    check([f.name for f in (work/'game').iterdir() if f.suffix.lower() == '.exe'] == ['Public_PGTerrainEditor64.exe'], 'foreign executable')
    for path in (work/'game').rglob('*'):
        check(not path.is_symlink() and (path.is_dir() or path.is_file() and
              (path.parent == work/'game/Data' or path.stat().st_nlink == 1)), 'unsafe game tree')
    terrain = work/candidate/'maps' if candidate=='original' else work/'runs'/candidate/'maps'
    if writable:
        terrain = run/'maps'
        source['copy'](terrain)
    source['verify'](terrain,TERRAIN[candidate])
    (run/'input').write_text(candidate+' '+TERRAIN[candidate]+'\n')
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
    data = work/'game/Data'
    check(data.resolve() == data and data.is_dir(), 'need private game data')
    args.extend(['--ro-bind', str(data), '/game/Data'])
    maps = work/'prefix/pfx/drive_c/users/steamuser/Documents/Petroglyph/TheGreatWar/Custom_Maps'
    check(maps.resolve() == maps, 'unsafe Documents')
    args.extend(['--bind' if writable else '--ro-bind', str(terrain), '/'+str(maps.relative_to(work))])
    # No alias of the writer or its recipe through a writable evidence mount.
    outputs = run/'evidence'
    outputs.mkdir()
    args.extend(['--ro-bind', str(run/'steps'), '/steps'])
    args.extend(['--bind', str(outputs), '/evidence', '--ro-bind', str(root/'tools/landscape/drive.py'), '/drive.py'])
    env = dict(PATH='/usr/bin:/bin', HOME='/home', USER='tali', LANG='C.UTF-8', DISPLAY=':93',
               XDG_RUNTIME_DIR='/run/xdg', STEAM_COMPAT_DATA_PATH='/prefix', STEAM_COMPAT_CLIENT_INSTALL_PATH='/steam',
               STEAM_COMPAT_INSTALL_PATH='/game', VK_DRIVER_FILES='/usr/share/vulkan/icd.d/lvp_icd.json',
               __EGL_VENDOR_LIBRARY_FILENAMES='/usr/share/glvnd/egl_vendor.d/50_mesa.json', LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='1', DXVK_FRAME_RATE='12', PROTON_USE_WINED3D='1', PROTON_USE_XALIA='0', DXVK_LOG_LEVEL='info', DXVK_LOG_PATH='Z:\\evidence', WINEDEBUG='-all,err+all')
    for key, val in env.items():
        args.extend(['--setenv', key, val])
    guard = runpy.run_path(str(root/'tools/smoke-guard.py'))
    sensor = guard['sensor']()
    check(guard['safe'](sensor, 74000), 'Tctl too high')
    os.sched_setaffinity(0, {0} & os.sched_getaffinity(0))
    if os.nice(0) < 15:
        os.nice(15 - os.nice(0))
    args.extend(['--ro-bind', str(sensor.resolve(strict=True)), '/temp',
                 '--ro-bind', str(root/'tools/landscape/watch.py'), '/watch.py',
                 '--chdir', '/game', '/usr/bin/python3', '-I', '/watch.py'])
    idle(slot)
    inkling(user=True)
    inkling()
    idle(slot)
    check(locked() == slot, 'lost slot')
    # Timeout inside PID namespace: PID 1 exits with driver; kernel reaps
    # namespace children before the outer bwrap (and then editor-lock) returns.
    with (run/'console').open('w') as out:
        raise SystemExit(sp.run(args, stdin=sp.DEVNULL, stdout=out, stderr=sp.STDOUT).returncode)


if __name__ == '__main__':
    main(*sys.argv[1:])
