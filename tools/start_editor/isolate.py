"""Host side of tools/start_editor/launch. No input or display operations here."""
import fcntl
import os
from pathlib import Path
import re
import subprocess as sp
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.start_editor import guard
from tools.bellicourt import stage, field
from tools.bellicourt_start import check as w13

MAPS = ROOT/'work/prefix/pfx/drive_c/users/steamuser/Documents/Petroglyph/TheGreatWar/Custom_Maps'


def inputs(seed=False):
    w13.private_root()
    data = stage.snapshot(w13.PRIVATE/'field')
    print('CTRL ground:', w13.ground(data[field.OBJECTS+field.CTRL+'.sob']), flush=True)
    for _, (idx, _, _) in w13.SEATS.items():
        name, x, y = field.ROLES[field.CTRL][idx]
        check((x % 960, y % 1600) == (20, 1220), name)
    check(MAPS.resolve() == MAPS, 'unsafe Documents')
    if seed:
        MAPS.mkdir(parents=True, exist_ok=True)
        check(not any(MAPS.iterdir()), 'need empty map folder')
    for rel, blob in data.items():
        target = MAPS/Path(rel).name
        if seed:
            with target.open('xb') as f:
                f.write(blob)
            target.chmod(0o400)
        check(w13.read(target) == blob, 'field drift: '+rel)



def check(condition, reason):
    if not condition:
        raise SystemExit(reason)


BASE = Path('/home/tali/Tali/AI/GreatWar')
SLOTS = {BASE/f'editor-slot-{n}.lock' for n in (1, 2)}


def locked():
    # The slot wrapper opens a descriptor in bash. Its flock -n subprocess
    # exits immediately so don't look for bash's PID in /proc/locks.
    parent = Path(f'/proc/{os.getppid()}')
    args = (parent/'cmdline').read_bytes().split(b'\0')
    check(bytes(BASE/'editor-lock') in args and b'--game' not in args, 'use editor-lock')
    for fd in Path('/proc/self/fd').iterdir():
        slot = fd.resolve()
        if slot not in SLOTS or not fd.samefile(parent/'fd'/fd.name):
            continue
        info = (Path('/proc/self/fdinfo')/fd.name).read_text()
        if re.search(r'^lock:\s+\d+: FLOCK +ADVISORY +WRITE ', info, re.M):
            return
    raise SystemExit('missing inherited exclusive editor slot')


def idle():
    # Ignore only the separate editor slot's process tree; not arbitrary Wine.
    processes = sp.check_output(['ps', '-Aww', '-o', 'pid=,ppid=,comm=,args='], text=True, errors='replace')
    rows = [line.split(None, 2) for line in processes.splitlines()]
    wrappers = {pid for pid, _, line in rows if re.match(
        r'^(?:editor-lock|bash)\s+(?:/bin/)?bash /home/tali/Tali/AI/GreatWar/editor-lock (?!.*--game)', line)}
    wrappers.discard(str(os.getppid()))
    while True:
        children = {pid for pid, parent, _ in rows if parent in wrappers}
        if children <= wrappers:
            break
        wrappers.update(children)
    for pid, _, line in rows:
        if pid in wrappers and not re.search(r'(?i)TheGreatWar(?:64)?\.exe|SteamLaunch AppId=|compatdata/', line):
            continue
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


def main(tag, recipe):
    locked()
    guard.restrict()
    root = Path.cwd()
    check(root == ROOT and root.stat().st_uid == os.getuid() and not root.stat().st_mode & 0o077,
          'private checkout required')
    work = root / 'work'
    check(work.resolve() == work and work.is_dir(), 'work must be private local directory')
    check(work.stat().st_uid == os.getuid() and not work.stat().st_mode & 0o077, 'use chmod 700 on private work')
    sp.run(['git', 'check-ignore', '-q', 'work/probe'], check=True)
    lease = os.open(work, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    fcntl.flock(lease, fcntl.LOCK_EX | fcntl.LOCK_NB)
    recipe = Path(recipe).resolve()
    check(recipe.parent == root/'tools/start_editor' and recipe.name in
          ('init.steps', 'shared.steps', 'survey.steps', 'cp.steps', 'ally.steps',
           'checkcp.steps', 'checkally.steps', 'finalcp.steps', 'finalally.steps'), 'unknown editor recipe')
    check(re.fullmatch('[a-zA-Z0-9_-]+', tag), 'bad run name')
    run = work / 'runs' / tag
    check(run.resolve() == run and not run.exists(), 'need fresh run directory')
    run.mkdir(mode=0o700, parents=True)
    (run/'steps').write_text(recipe.read_text())
    (run/'final').mkdir()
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
    if recipe.stem == 'init':
        check(not any((work/'prefix').iterdir()), 'use fresh prefix')
        stage.snapshot(w13.PRIVATE/'field')
    else:
        inputs()
        outputs = {p.name.lower() for p in MAPS.iterdir()}
        for line in recipe.read_text().splitlines():
            if line.startswith('type V2_BELLICOURT_00_'):
                target = line.split()[1].lower()
                if target.endswith('.sob'):
                    check(all(target[:-3]+ext in outputs for ext in ('sob','gpd','cpd')), 'missing layer')
                else:
                    check(not any(p.startswith(target+'.') for p in outputs), 'would overwrite')
    args.extend(['--bind', str(run), '/evidence', '--ro-bind', str(root/'tools/start_editor/drive.py'), '/drive.py'])
    env = dict(PATH='/usr/bin:/bin', HOME='/home', USER='tali', LANG='C.UTF-8', DISPLAY=':93',
               XDG_RUNTIME_DIR='/run/xdg', STEAM_COMPAT_DATA_PATH='/prefix', STEAM_COMPAT_CLIENT_INSTALL_PATH='/steam',
               STEAM_COMPAT_INSTALL_PATH='/game', VK_DRIVER_FILES='/usr/share/vulkan/icd.d/lvp_icd.json',
               __EGL_VENDOR_LIBRARY_FILENAMES='/usr/share/glvnd/egl_vendor.d/50_mesa.json', LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='2', DXVK_FRAME_RATE='5', PROTON_USE_WINED3D='1', PROTON_USE_XALIA='0', DXVK_LOG_LEVEL='info', DXVK_LOG_PATH='Z:\\evidence', WINEDEBUG='-all,err+all')
    for key, val in env.items():
        args.extend(['--setenv', key, val])
    args.extend(['--chdir', '/game', '/usr/bin/python3', '-I', '/drive.py'])
    idle()
    inkling(user=True)
    inkling()
    idle()
    locked()
    limit = 240 if recipe.read_text().startswith('tall\n') else 120
    with (run/'console').open('x') as out:
        os.dup2(out.fileno(), 1)
        os.dup2(out.fileno(), 2)
        rc = guard.run(args, run, limit)
    if recipe.stem != 'init':
        inputs()
    raise SystemExit(rc)


if __name__ == '__main__':
    main(*sys.argv[1:])
