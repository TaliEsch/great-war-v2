"""Host side of tools/bourlon_editor/launch. No input or display operations here."""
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


LOCK = Path('/home/tali/Tali/AI/GreatWar/game.lock')


def locked():
    # util-linux flock remains the parent through the bwrap call. Match
    # the actual lock inode, not just an argv string or a global flag.
    stat = LOCK.stat()
    dev = stat.st_dev
    ident = f'{os.major(dev):02x}:{os.minor(dev):02x}:{stat.st_ino}'
    target = ['FLOCK', 'ADVISORY', 'WRITE', str(os.getppid()), ident, '0', 'EOF']
    check(any(line.split()[1:] == target for line in Path('/proc/locks').read_text().splitlines()),
          'shared game lock required; use heavy claim and launch')


def idle():
    processes = sp.check_output(['ps', '-Aww', '-o', 'comm=,args='], text=True, errors='replace')
    for line in processes.splitlines():
        if re.search(r'(?i)^\s*(?:\S+\.exe\b|wine|proton|greatwar|thegreatwar|public_pg|pressure-vessel|reaper\b|steam-launch-wr)|(?:[\\/ ]TheGreatWar[\\/]|[\\/]compatdata[\\/]2109370\b|SteamLaunch AppId=)', line):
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
        if name not in ('manifest.json', 'V2_BOURLON_01_guide.tga'):
            check(sha(work/'inputs'/name) == digest, 'wrong input '+name)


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


def main(tag, recipe):
    locked()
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
    inputs(root, work)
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
    check([f.name for f in (work/'game').iterdir() if f.suffix.lower() == '.exe'] == ['Public_PGTerrainEditor64.exe'], 'foreign executable')
    validate(outputs, recipe.read_text())
    args.extend(['--bind', str(run), '/evidence', '--ro-bind', str(package/'drive.py'), '/drive.py'])
    env = dict(PATH='/usr/bin:/bin', HOME='/home', USER='tali', LANG='C.UTF-8', DISPLAY=':93',
               XDG_RUNTIME_DIR='/run/xdg', STEAM_COMPAT_DATA_PATH='/prefix', STEAM_COMPAT_CLIENT_INSTALL_PATH='/steam',
               STEAM_COMPAT_INSTALL_PATH='/game', VK_DRIVER_FILES='/usr/share/vulkan/icd.d/lvp_icd.json',
               __EGL_VENDOR_LIBRARY_FILENAMES='/usr/share/glvnd/egl_vendor.d/50_mesa.json', LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='2', DXVK_FRAME_RATE='12', PROTON_USE_WINED3D='1', PROTON_USE_XALIA='0', DXVK_LOG_LEVEL='info', DXVK_LOG_PATH='Z:\\evidence', WINEDEBUG='-all,err+all')
    for key, val in env.items():
        args.extend(['--setenv', key, val])
    guard = runpy.run_path(str(root/'tools/smoke-guard.py'))
    sensor = guard['sensor']()
    check(guard['safe'](sensor, 74000), 'Tctl too high')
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
    locked()
    # Timeout inside PID namespace: PID 1 exits with driver; kernel reaps
    # namespace children before the outer bwrap (and then flock) returns.
    with (run/'console').open('w') as out:
        raise SystemExit(sp.run(args, stdin=sp.DEVNULL, stdout=out, stderr=sp.STDOUT).returncode)


if __name__ == '__main__':
    main(*sys.argv[1:])
