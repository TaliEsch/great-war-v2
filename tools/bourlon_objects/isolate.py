"""Only read-only, pinned recipes in a standalone editor, under one coordinator."""
import fcntl
import os
from pathlib import Path
import re
import runpy
import subprocess as sp
import sys
import time

PACKAGE = Path(__file__).resolve().parent
sys.path.insert(0,str(PACKAGE))
from gate import ROOT, WORK, check, data, digest, local, overlay

HOST = runpy.run_path(str(ROOT/'tools/editor/isolate.py'))
GUARD = runpy.run_path(str(ROOT/'tools/smoke-guard.py'))
HEIGHT = ROOT/'tools/bourlon_finish/heightcheck.steps'
PINS = {'init': ('sparse',ROOT/'tools/start_editor/init.steps',
                 '00f89316034f3ebb30aa0df7c9d35465a844535227639fd77765615f3c44d92c'),
        'objects': ('catalogue',PACKAGE/'catalogue.steps',
                    'c832dbc09763539e35fa27eb99cac394c7f380ac210f7eff2f56b35d20150b8a'),
        'height': ('sparse',HEIGHT,'6e934f55d2b3cb00e7546c2d0047ce7f452e28a5549d2c8c7a1a500cccecb291')}
CUSTOM = Path('prefix/pfx/drive_c/users/steamuser/Documents/Petroglyph/TheGreatWar/Custom_Maps')


def inputs(recipe):
    check(recipe in PINS, 'unknown recipe')
    variant,path,pin = PINS[recipe]
    check(path.resolve()==path and digest(path)==pin, 'recipe drift')
    return variant,path.read_text()


def locked():
    # The dispatch requires game.lock: use just one invocation of the
    # coordinator in exclusive mode. Do not acquire or wait on a second lock.
    slot = HOST['locked']()
    paths = (*HOST['SLOTS'],HOST['LOCK'].with_name('game.lock'))
    for path in paths:
        check(not path.is_symlink(), 'linked lock file')
        # Same kernel fdinfo check, restricted to one required file at a time.
        held = runpy.run_path(str(ROOT/'tools/editor/isolate.py'))['held']
        held.__globals__['SLOTS'] = (path,)
        check(held('self') == path.stat().st_ino, 'exclusive coordinator required')
    return slot


def sandbox(run, variant, sensor, init=False):
    args = ['bwrap','--unshare-all','--unshare-user','--disable-userns','--die-with-parent',
            '--new-session','--clearenv','--proc','/proc','--dev','/dev','--tmpfs','/tmp',
            '--tmpfs','/run','--dir','/run/xdg','--dir','/steam']
    for name in ('bin','lib','lib64','sbin'):
        args.extend(['--symlink','usr/'+name,'/'+name])
    for d in ['/usr','/etc/fonts','/etc/ld.so.cache','/etc/passwd','/etc/group','/etc/localtime',
              '/etc/X11/xkb','/sys/devices/system/cpu']:
        args.extend(['--ro-bind',d,d])
    for name in ('proton','x','game','home','prefix'):
        local(WORK/name,True)
        args.extend(['--ro-bind' if name in ('proton','x') else '--bind',str(WORK/name),'/'+name])
    check((WORK/CUSTOM).resolve()==WORK/CUSTOM,'nonlocal Documents')
    args.extend(['--ro-bind',str(WORK/'game/Data'),'/game/Data'])
    if init:
        check(not any((WORK/'prefix').iterdir()), 'need empty prefix')
        args.extend(['--setenv','INIT_ONLY','1'])
    else:
        check(not any((WORK/CUSTOM).glob('*')), 'map overlay not empty')
        args.extend(['--ro-bind',str(WORK/variant),'/'+str(CUSTOM)])
    args.extend(['--bind',str(run),'/evidence',
                 '--ro-bind',str(ROOT/'tools/editor/drive.py'),'/drive.py',
                 '--ro-bind',str(ROOT/'tools/editor/watch.py'),'/watch.py',
                 '--ro-bind',str(PACKAGE/'preflight.py'),'/preflight.py',
                 '--ro-bind',str(sensor.resolve(strict=True)),'/temp'])
    env = dict(PATH='/usr/bin:/bin', HOME='/home', USER='tali', LANG='C.UTF-8', DISPLAY=':93',
               XDG_RUNTIME_DIR='/run/xdg', STEAM_COMPAT_DATA_PATH='/prefix', STEAM_COMPAT_CLIENT_INSTALL_PATH='/steam',
               STEAM_COMPAT_INSTALL_PATH='/game', VK_DRIVER_FILES='/usr/share/vulkan/icd.d/lvp_icd.json',
               __EGL_VENDOR_LIBRARY_FILENAMES='/usr/share/glvnd/egl_vendor.d/50_mesa.json', LIBGL_ALWAYS_SOFTWARE='1',
               LP_NUM_THREADS='1', DXVK_FRAME_RATE='6', PROTON_USE_WINED3D='1', PROTON_USE_XALIA='0',
               DXVK_LOG_LEVEL='info', DXVK_LOG_PATH='Z:\\evidence', WINEDEBUG='-all,err+all')
    for key,val in env.items():
        args.extend(['--setenv',key,val])
    args.extend(['--chdir','/game','/usr/bin/python3','-I','/preflight.py'])
    return args


def main(tag, recipe):
    slot = locked()
    check(os.sched_getaffinity(0)=={0} and os.nice(0)==19, 'CPU 0 +19 required')
    prefix_lock = os.open(WORK,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
    fcntl.flock(prefix_lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    os.chdir(ROOT)
    sp.run(['git','check-ignore','-q','work/probe'],check=True)
    variant,steps = inputs(recipe)
    before = overlay(variant)
    data(WORK/'game/Data')
    check([p.name for p in (WORK/'game').iterdir() if p.suffix.lower()=='.exe'] ==
          ['Public_PGTerrainEditor64.exe'], 'not editor only')
    check(re.fullmatch('[a-zA-Z0-9_-]+',tag), 'bad run label')
    local(WORK/'runs',True)
    run = WORK/'runs'/tag
    run.mkdir()
    (run/'steps').write_text(steps)
    (run/'overlay').write_text(variant+'\n'+before)
    sensor = GUARD['sensor']()
    args = sandbox(run,variant,sensor,recipe=='init')
    for _ in range(60):
        check(GUARD['safe'](sensor,85000),'Tctl unsafe')
        if GUARD['safe'](sensor,62000):
            break
        time.sleep(5)
    else:
        raise SystemExit('Tctl not cool')
    HOST['idle'](slot)
    HOST['inkling'](user=True)
    HOST['inkling']()
    HOST['idle'](slot)
    check(locked()==slot, 'lost slot')
    check(GUARD['safe'](sensor,62000),'Tctl rose')
    with (run/'console').open('x') as out:
        code = sp.run(args,stdin=sp.DEVNULL,stdout=out,stderr=sp.STDOUT).returncode
    check(locked()==slot and overlay(variant)==before,'lock or field drift')
    data(WORK/'game/Data')
    if code == 0:
        (run/'complete').write_text(before)
    raise SystemExit(code)


if __name__ == '__main__':
    main(*sys.argv[1:])
