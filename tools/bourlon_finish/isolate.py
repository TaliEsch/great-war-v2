"""Host side of tools/bourlon_finish/launch. No input or display operations here."""
import fcntl
import hashlib
import time
import os
from pathlib import Path
import re
import runpy
import subprocess as sp
import sys


def check(condition, reason):
    if not condition:
        raise SystemExit(reason)


gate = runpy.run_path(str(Path(__file__).with_name('gate.py')))
BASE = Path('/home/tali/Tali/AI/GreatWar')


def slot(pid):
    # editor-lock's short-lived flock -n FD process has exited. Its
    # open file description is kept locked in the parent shell.
    proc = Path('/proc')/str(pid)
    if (proc/'cmdline').read_bytes().split(b'\0')[1:2] != [os.fsencode(BASE/'editor-lock')]:
        return None
    for fd in (proc/'fd').iterdir():
        path = Path(os.readlink(fd))
        if path not in [BASE/'editor-slot-1.lock', BASE/'editor-slot-2.lock']:
            continue
        st = path.stat()
        ident = f'{os.major(st.st_dev):02x}:{os.minor(st.st_dev):02x}:{st.st_ino}'
        for line in (proc/'fdinfo'/fd.name).read_text().splitlines():
            words = line.split()
            if words[2:5] == ['FLOCK','ADVISORY','WRITE'] and words[6:] == [ident,'0','EOF']:
                return path
    return None


def locked():
    held = slot(os.getppid())
    check(held and any(os.path.samestat(fd.stat(), held.stat()) for fd in Path('/proc/self/fd').iterdir()
                       if fd.exists()), 'locked editor parent and inherited slot required')
    return held


def peer(pid, rows):
    sandbox = False
    while pid in rows:
        pid0 = pid
        pid, comm, argv = rows[pid]
        if comm == 'bwrap' and '--unshare-all' in argv and '--chdir /game ' in argv:
            sandbox = True
        if sandbox and comm == 'editor-lock':
            other = slot(pid0)
            return other and other != slot(os.getppid())
    return False


def idle():
    processes = sp.check_output(['ps', '-Aww', '-o', 'pid=,ppid=,comm=,args='], text=True, errors='replace')
    rows = {}
    for line in processes.splitlines():
        pid, parent, comm, *args = line.split(None, 3)
        rows[pid] = parent, comm, ''.join(args)
    for pid, (_, comm, argv) in rows.items():
        line = comm+' '+argv
        if re.search(r'(?i)^\s*(?:\S+\.exe\b|wine|proton|greatwar|thegreatwar|public_pg|pressure-vessel|reaper\b|steam-launch-wr)|(?:[\\/ ]TheGreatWar[\\/]|[\\/]compatdata[\\/]2109370\b|SteamLaunch AppId=)', line):
            if peer(pid, rows) and not re.search(r'(?i)Client(?:Launcher)?G\d+|InstanceServerG|SteamLaunch AppId=|compatdata[\\/]2109370',line):
                continue
            raise SystemExit('Possible game process; refusing editor')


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


def inputs(root, work):
    field = root/'tools/bourlon2/.private/field'
    def sha(path):
        check(path.resolve() == path and path.is_file(), 'not a local input')
        return hashlib.sha256(path.read_bytes()).hexdigest()
    sums = field/'SHA256SUMS'
    check(sha(sums) == '2d658b7d3159c5d10658263df0710a8eef58ee7ef7434992aeb5fea6906af627', 'wrong kit')
    for line in sums.read_text().splitlines():
        digest, name = line.split()
        check(sha(field/name) == digest, name)
    gate["checkpoint"](work/"checkpoint")

def validate(outputs, steps):
    for line in steps.splitlines():
        if not line.startswith('type V2_'):
            continue
        target = line[5:].lower()
        check(re.fullmatch(r'v2_bourlon_01[0-9a-z_]*(?:[.](?:ted|sob))?', target), 'foreign map')
        if target.endswith('.sob'):
            check(all(target[:-3]+ext in outputs for ext in ('sob', 'gpd', 'cpd')), 'incomplete input '+target)
        elif target.endswith('.ted'):
            check(target in outputs, 'missing terrain')
        else:
            check(not any(p.startswith(target+'.') for p in outputs), 'keep previous '+target)


def main(tag, recipe, variant):
    held = locked()
    # Explicit dispatch interlock in addition to the slot. Never wait on
    # game.lock under a slot (lead acquires them in the opposite order).
    game = os.open(BASE/'game.lock', os.O_RDONLY | os.O_NOFOLLOW)
    fcntl.flock(game, fcntl.LOCK_EX | fcntl.LOCK_NB)
    time.sleep(90)  # settle while the acquired locks remain held
    check(variant in ('sparse','wood'), 'unknown overlay')
    package = Path(__file__).resolve().parent
    root = package/'private'
    check(root.resolve() == root and root.stat().st_uid == os.getuid() and
          not root.stat().st_mode & 0o077, 'private checkout required')
    os.chdir(root)
    recipe = (package/(recipe+'.steps')).resolve()
    work = root/'work'
    check(work.resolve() == work and work.is_dir(), 'work must be private local directory')
    check(work.stat().st_uid == os.getuid() and not work.stat().st_mode & 0o077, 'use chmod 700 on private work')
    sp.run(['git', 'check-ignore', '-q', str(work/'probe')], check=True)
    check(recipe.parent == package and recipe.is_file(), 'unknown editor recipe')
    private = os.open(work, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    fcntl.flock(private, fcntl.LOCK_EX | fcntl.LOCK_NB)
    inputs(root, work)
    gate['data'](work/'game/Data')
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
    args.extend(['--ro-bind', str(work/'game/Data'), '/game/Data'])
    source = work/variant
    gate['overlay'](source, work)
    writable = any(re.fullmatch('type V2_BOURLON_01_[A-Z0-9]+', line) for line in recipe.read_text().splitlines())
    args.extend(['--bind' if writable else '--ro-bind', str(source), '/'+str(maps.relative_to(work))])
    (run/'overlay').write_text(variant+'\n')
    maps = source
    outputs = {p.name.casefold() for p in maps.glob('*')}
    check([f.name for f in (work/'game').iterdir() if f.suffix.lower() == '.exe'] == ['Public_PGTerrainEditor64.exe'], 'foreign executable')
    validate(outputs, recipe.read_text())
    args.extend(['--bind', str(run), '/evidence', '--ro-bind', str(package/'drive.py'), '/drive.py'])
    env = dict(PATH='/usr/bin:/bin', HOME='/home', USER='tali', LANG='C.UTF-8', DISPLAY=':93',
               XDG_RUNTIME_DIR='/run/xdg', STEAM_COMPAT_DATA_PATH='/prefix', STEAM_COMPAT_CLIENT_INSTALL_PATH='/steam',
               STEAM_COMPAT_INSTALL_PATH='/game', VK_DRIVER_FILES='/usr/share/vulkan/icd.d/lvp_icd.json',
               __EGL_VENDOR_LIBRARY_FILENAMES='/usr/share/glvnd/egl_vendor.d/50_mesa.json', LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='1', DXVK_FRAME_RATE='6', PROTON_USE_WINED3D='1', PROTON_USE_XALIA='0', DXVK_LOG_LEVEL='info', DXVK_LOG_PATH='Z:\\evidence', WINEDEBUG='-all,err+all')
    for key, val in env.items():
        args.extend(['--setenv', key, val])
    guard = runpy.run_path(str(root/'tools/smoke-guard.py'))
    sensor = guard['sensor']()
    for _ in range(24):
        if guard['safe'](sensor, 63000):
            break
        time.sleep(5)
    check(guard['safe'](sensor, 67000), 'Tctl too high')
    os.sched_setaffinity(0, {0, 1} & os.sched_getaffinity(0))
    if os.nice(0) < 15:
        os.nice(15 - os.nice(0))
    args.extend(['--ro-bind', str(sensor.resolve(strict=True)), '/temp',
                 '--ro-bind', str(package/'watch.py'), '/watch.py',
                 '--chdir', '/game', '/usr/bin/python3', '-I', '/watch.py'])
    idle()
    inkling(user=True)
    inkling()
    idle()
    check(locked() == held, 'lost editor lock')
    # Timeout inside PID namespace: PID 1 exits with driver; kernel reaps
    # namespace children before the outer bwrap (and then editor-lock) returns.
    with (run/'console').open('w') as out:
        code = sp.run(args, stdin=sp.DEVNULL, stdout=out, stderr=sp.STDOUT).returncode
    gate['overlay'](source, work)
    if not code:
        (run/'digests').write_text(''.join(gate['digest'](p)+'  '+p.name+'\n' for p in sorted(source.iterdir()) if p.is_file()))
    raise SystemExit(code)


if __name__ == '__main__':
    main(*sys.argv[1:])
