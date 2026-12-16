"""W19 only. Use master editor guards and a pinned, read-only field."""
import fcntl
import os
from pathlib import Path
import re
import runpy
import subprocess as sp
import sys
import time

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent/'editor')]
from intake import ROOT, WORK, copy, field, private, sealed
from isolate import check, idle, inkling, locked

DOCS = 'prefix/pfx/drive_c/users/steamuser/Documents/Petroglyph/TheGreatWar/Custom_Maps'
W9 = HERE.parent/'woodland/editor'
EDIT = {'extend'}
RECIPES = {'extend': HERE/'extend.steps',
           'init': HERE.parent/'start_editor/init.steps',
           'scout': HERE/'scout.steps',
           'detail': HERE/'detail.steps',
           'south': HERE/'south.steps',
           'close': HERE/'close.steps',
           'stripe': HERE/'stripe.steps',
           'corners': HERE/'corners.steps',
           **{name: W9/(name+'.steps') for name in ('heightcheck','grid','finalcheck')}}


def cooldown(sensor, attempts=180, pause=time.sleep):
    thermal = runpy.run_path(str(ROOT/'tools/twwf/thermal.py'))
    cold = 0
    for _ in range(attempts):
        t = int(sensor.read_text())
        check(0 < t < thermal['STOP'], 'invalid or hot sensor')
        cold = cold+1 if t < thermal['START'] else 0
        if cold >= 3:
            return
        pause(1)
    raise SystemExit('not cool enough')


def bind(work, init, duplicate=None, reopen=False):
    args = []
    for d in ['proton', 'x', 'game', 'home', 'prefix', 'inputs']:
        src = work/d
        private(src)
        args.extend(['--bind' if d in ('home','prefix','game') else '--ro-bind', str(src), '/'+d])
    data = work/'game/Data'
    private(data)
    check(not any(p.is_symlink() or not p.is_file() for p in data.iterdir()), 'unsafe Data')
    check([f.name for f in (work/'game').iterdir() if f.suffix.lower() == '.exe'] ==
          ['Public_PGTerrainEditor64.exe'], 'foreign executable')
    args.extend(['--ro-bind', str(data), '/game/Data'])
    field(work/'field', work/'inputs')
    if init:
        check(not any((work/'prefix').iterdir()), 'need fresh prefix')
    else:
        maps = work/DOCS
        check(maps.resolve() == maps and not any(maps.glob('*')), 'unsafe Documents')
        src = sealed() if reopen else work/'field'
        if duplicate:
            duplicate.mkdir(mode=0o700)
            for p in src.iterdir():
                copy(p, duplicate/p.name)
            field(duplicate,work/'inputs')
            src = duplicate
        args.extend(['--bind' if duplicate else '--ro-bind', str(src), '/'+DOCS])
    return args


def main(tag, recipe, version=None):
    slot = locked()
    check(os.sched_getaffinity(0) == {0} and os.nice(0) == 19, 'require slot wrapper')
    check(Path.cwd() == ROOT, 'wrong checkout')
    private(ROOT)
    private(WORK)
    sp.run(['git','check-ignore','-q','work/probe'], check=True)
    prefix_lock = os.open(WORK, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    fcntl.flock(prefix_lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    check(re.fullmatch('[a-zA-Z0-9_-]+', tag) and recipe in RECIPES, 'unknown run')
    check(version is None or (version == 'sealed' and recipe not in EDIT | {'init'}), 'bad source')
    run = WORK/'runs'/tag
    private(run.parent)
    run.mkdir(mode=0o700)
    (run/'steps').write_text(RECIPES[recipe].read_text())
    args = ['bwrap', '--unshare-all', '--unshare-user', '--disable-userns', '--die-with-parent', '--new-session', '--clearenv',
            '--proc', '/proc', '--dev', '/dev', '--tmpfs', '/tmp', '--tmpfs', '/run', '--dir', '/run/xdg', '--dir', '/steam']
    for d in ['bin', 'lib', 'lib64', 'sbin']:
        args.extend(['--symlink', 'usr/' + d, '/' + d])
    for d in ['/usr', '/etc/fonts', '/etc/ld.so.cache', '/etc/passwd', '/etc/group', '/etc/localtime', '/etc/X11/xkb', '/sys/devices/system/cpu']:
        args.extend(['--ro-bind', d, d])
    args.extend(bind(WORK, recipe == 'init', run/'copy' if recipe in EDIT else None, version == 'sealed'))
    args.extend(['--bind', str(run), '/evidence', '--ro-bind', str(HERE/'drive.py'), '/drive.py'])
    (run/'source').write_text(version or 'field')
    root = ROOT
    env = dict(PATH='/usr/bin:/bin', HOME='/home', USER='tali', LANG='C.UTF-8', DISPLAY=':93',
               XDG_RUNTIME_DIR='/run/xdg', STEAM_COMPAT_DATA_PATH='/prefix', STEAM_COMPAT_CLIENT_INSTALL_PATH='/steam',
               STEAM_COMPAT_INSTALL_PATH='/game', VK_DRIVER_FILES='/usr/share/vulkan/icd.d/lvp_icd.json',
               __EGL_VENDOR_LIBRARY_FILENAMES='/usr/share/glvnd/egl_vendor.d/50_mesa.json', LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS=str(min(2,len(os.sched_getaffinity(0)))), DXVK_FRAME_RATE='12', PROTON_USE_WINED3D='1', PROTON_USE_XALIA='0', DXVK_LOG_LEVEL='info', DXVK_LOG_PATH='Z:\\evidence', WINEDEBUG='-all,err+all')
    for key, val in env.items():
        args.extend(['--setenv', key, val])
    guard = runpy.run_path(str(root/'tools/smoke-guard.py'))
    sensor = guard['sensor']()
    cooldown(sensor)
    check(guard['safe'](sensor), 'Tctl too high')
    os.sched_setaffinity(0, {0, 1} & os.sched_getaffinity(0))
    if os.nice(0) < 15:
        os.nice(15 - os.nice(0))
    args.extend(['--ro-bind', str(sensor.resolve(strict=True)), '/temp',
                 '--ro-bind', str(root/'tools/twwf/thermal.py'), '/watch.py',
                 '--chdir', '/game', '/usr/bin/python3', '-I', '/watch.py'])
    idle(slot)
    inkling(user=True)
    inkling()
    idle(slot)
    check(locked() == slot, 'lost slot')
    check(guard['safe'](sensor), 'Tctl rose during preflight')
    # Timeout inside PID namespace: PID 1 exits with driver; kernel reaps
    # namespace children before the outer bwrap (and then editor-lock) returns.
    with (run/'console').open('w') as out:
        raise SystemExit(sp.run(args, stdin=sp.DEVNULL, stdout=out, stderr=sp.STDOUT).returncode)


if __name__ == '__main__':
    main(*sys.argv[1:])
