"""W21 only. Use master editor guards and a pinned, read-only field."""
import fcntl
import os
from pathlib import Path
import re
import runpy
import subprocess as sp
import sys

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent/'editor')]
from intake import ROOT, WORK, field, private
from isolate import check, idle, inkling, locked

DOCS = 'prefix/pfx/drive_c/users/steamuser/Documents/Petroglyph/TheGreatWar/Custom_Maps'
RECIPES = {'init': HERE.parent/'start_editor/init.steps', 'survey': HERE/'survey.steps'}


def cold(sensor):
    t = int(sensor.read_text())
    print('Preflight Tctl', t, flush=True)
    check(0 < t < 58000, 'not cold; defer without waiting')


def bind(work, init):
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
        args.extend(['--ro-bind', str(work/'field'), '/'+DOCS])
    args.extend(['--ro-bind', str(work/'original/regions.png'), '/baseline.png'])
    return args


def main(tag, recipe):
    slot = locked()
    check(os.sched_getaffinity(0) == {0} and os.nice(0) == 19, 'require slot wrapper')
    check(Path.cwd() == ROOT, 'wrong checkout')
    private(ROOT)
    private(WORK)
    sp.run(['git','check-ignore','-q','work/probe'], check=True)
    prefix_lock = os.open(WORK, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    fcntl.flock(prefix_lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    check(re.fullmatch('[a-zA-Z0-9_-]+', tag) and recipe in RECIPES, 'unknown run')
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
    args.extend(bind(WORK, recipe == 'init'))
    args.extend(['--bind', str(run), '/evidence', '--ro-bind', str(HERE/'drive.py'), '/drive.py'])
    (run/'source').write_text('field')
    root = ROOT
    env = dict(PATH='/usr/bin:/bin', HOME='/home', USER='tali', LANG='C.UTF-8', DISPLAY=':93',
               XDG_RUNTIME_DIR='/run/xdg', STEAM_COMPAT_DATA_PATH='/prefix', STEAM_COMPAT_CLIENT_INSTALL_PATH='/steam',
               STEAM_COMPAT_INSTALL_PATH='/game', VK_DRIVER_FILES='/usr/share/vulkan/icd.d/lvp_icd.json',
               __EGL_VENDOR_LIBRARY_FILENAMES='/usr/share/glvnd/egl_vendor.d/50_mesa.json', LIBGL_ALWAYS_SOFTWARE='1', COLD_SEAM='1', LP_NUM_THREADS='1', DXVK_FRAME_RATE='12', PROTON_USE_WINED3D='1', PROTON_USE_XALIA='0', DXVK_LOG_LEVEL='info', DXVK_LOG_PATH='Z:\\evidence', WINEDEBUG='-all,err+all')
    for key, val in env.items():
        args.extend(['--setenv', key, val])
    guard = runpy.run_path(str(root/'tools/smoke-guard.py'))
    sensor = guard['sensor']()
    cold(sensor)
    args.extend(['--ro-bind', str(sensor.resolve(strict=True)), '/temp',
                 '--ro-bind', str(root/'tools/editor/watch.py'), '/watch.py',
                 '--chdir', '/game', '/usr/bin/python3', '-I', '/watch.py'])
    idle()
    inkling(user=True)
    inkling()
    idle()
    check(locked() == slot, 'lost slot')
    cold(sensor)
    # Timeout inside PID namespace: PID 1 exits with driver; kernel reaps
    # namespace children before the outer bwrap (and then editor-lock) returns.
    with (run/'console').open('w') as out:
        raise SystemExit(sp.run(args, stdin=sp.DEVNULL, stdout=out, stderr=sp.STDOUT).returncode)


if __name__ == '__main__':
    main(*sys.argv[1:])
