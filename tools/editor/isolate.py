"""Host side of tools/editor/launch. No input or display operations here."""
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


def main(tag, recipe, overlay=None):
    slot = locked()
    root = Path.cwd()
    recipe = Path(recipe).resolve()
    check(overlay is None or (overlay == "visual" and recipe.name in
          {"crosscheck.steps", "crossground.steps", "crossheight.steps", "artcheck.steps", "forest.steps", "seasons.steps", "vertex.steps", "triangle.steps"}), "incorrect overlay")
    pocket = recipe.name in ('pocket.steps', 'pocketsave.steps', 'pocketcheck.steps')
    stand = pocket or recipe.name in ('woodpair.steps', 'woodsave.steps', 'woodcheck.steps')
    visual = overlay == "visual" or recipe.name in {'scenery.steps', 'palette.steps', 'orchard.steps', 'grove.steps', 'dress.steps'}
    crossing = stand or visual or recipe.name in {'crossing.steps', 'crosscheck.steps', 'crossground.steps', 'crossheight.steps'}
    work = root / 'work'
    if crossing:
        work /= 'lead-editor'
    check(work.resolve() == work and work.is_dir(), 'work must be private local directory')
    check(work.stat().st_uid == os.getuid() and not work.stat().st_mode & 0o077, 'use chmod 700 on private work')
    sp.run(['git', 'check-ignore', '-q', str(work/'probe')], check=True)
    check(recipe.parent == root/'tools/editor' and (crossing or recipe.name in
          ('create.steps', 'generate.steps', 'reopen.steps', 'tint.steps', 'control.steps', 'grid.steps',
           'first.steps', 'second.steps', 'zone.steps', 'banks.steps', 'claims.steps', 'homes.steps',
           'finalcheck.steps', 'heightcheck.steps')), 'unknown editor recipe')
    check(re.fullmatch('[a-zA-Z0-9_-]+', tag), 'bad run name')
    # Two workers may run; two jobs may never use the same writable tree.
    prefix_lock = os.open(work, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    fcntl.flock(prefix_lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    run = work / 'runs' / tag
    check(run.resolve() == run and not run.exists(), 'need fresh run directory')
    run.mkdir(mode=0o700, parents=True)
    steps = recipe.read_text()
    if overlay == "visual" and recipe.stem.startswith("cross"):
        steps = runpy.run_path(str(recipe.with_name("reopen.py")))["read_only"](recipe)
    (run/"steps").write_text(steps)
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
    if visual or stand:
        label = 'pocket' if pocket else 'forest' if stand else 'visual'
        source = work/label
        check(source.resolve() == source and source.is_dir() and not source.stat().st_mode & 0o077, 'need separate scenery copy')
        for path in source.rglob('*'):
            check(not path.is_symlink() and (path.is_dir() or path.is_file() and path.stat().st_nlink == 1), 'unsafe scenery copy')
        (run/"overlay").write_text(label+"\n")
        terrain = source / "V2_BELLICOURT_00.ted"
        (run/"terrain.sha256").write_text(hashlib.sha256(terrain.read_bytes()).hexdigest()+"\n")
        if recipe.stem == 'dress':
            check((run/'terrain.sha256').read_text().strip() ==
                  '46c23f83e79385a56d23bb57215adbfb6f6f265ac1756d021c37ba3191b56aca',
                  'refuse to overwrite changed terrain')
            paint = work/'harvest/Harvest.tga'
            check(paint.resolve() == paint and paint.is_file() and paint.stat().st_nlink == 1,
                  'missing vertex colours')
            check(hashlib.sha256(paint.read_bytes()).hexdigest() ==
                  "504d4b52958582d83055df26bdd66901547cbdb8b10d2a6c1f435fe6d1266f09", "unreviewed tint")
            (run/'paint.sha256').write_text(hashlib.sha256(paint.read_bytes()).hexdigest()+'\n')
            args.extend(['--ro-bind', str(paint), '/harvest/Harvest.tga'])
        writable = recipe.stem in ('woodsave','pocketsave') if stand else overlay is None
        if recipe.stem == 'pocketsave':
            check(not any('pocket' in name.name.lower() for name in source.iterdir()), 'keep previous pocket safe')
        args.extend(["--bind" if writable else "--ro-bind", str(source), '/'+str(maps.relative_to(work))])
        maps = source
    outputs = {p.name.casefold() for p in maps.glob('*')}
    if crossing:
        check([f.name for f in (work/'game').iterdir() if f.suffix.lower() == '.exe'] == ['Public_PGTerrainEditor64.exe'], 'foreign executable')
    elif recipe.stem == 'create':
        check(not any(n.startswith('v2_qc_portal') for n in outputs), 'keep previous map safe')
    else:
        layer = 'base' if recipe.stem == 'generate' else 'shared'
        check('v2_qc_portal.ted' in outputs and
              all(f'v2_qc_portal_{layer}.{ext}' in outputs for ext in ('sob', 'gpd', 'cpd')),
              'missing input map')
        if layer == 'base':
            check(not any(n.startswith('v2_qc_portal_shared') for n in outputs), 'already generated')
    if recipe.stem not in ('create', 'generate', 'reopen'):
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
               __EGL_VENDOR_LIBRARY_FILENAMES='/usr/share/glvnd/egl_vendor.d/50_mesa.json', LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS=str(min(2,len(os.sched_getaffinity(0)))), DXVK_FRAME_RATE='12', PROTON_USE_WINED3D='1', PROTON_USE_XALIA='0', DXVK_LOG_LEVEL='info', DXVK_LOG_PATH='Z:\\evidence', WINEDEBUG='-all,err+all')
    if pocket:
        env['COLD_SEAM'] = '1'
    for key, val in env.items():
        args.extend(['--setenv', key, val])
    guard = runpy.run_path(str(root/'tools/smoke-guard.py'))
    sensor = guard['sensor']()
    check(guard['safe'](sensor, 58000 if pocket else 62000), 'Tctl too high')
    os.sched_setaffinity(0, {0, 1} & os.sched_getaffinity(0))
    if os.nice(0) < 15:
        os.nice(15 - os.nice(0))
    args.extend(['--ro-bind', str(sensor.resolve(strict=True)), '/temp',
                 '--ro-bind', str(root/'tools/editor/watch.py'), '/watch.py',
                 '--chdir', '/game', '/usr/bin/python3', '-I', '/watch.py'])
    idle(None if pocket else slot)
    inkling(user=True)
    inkling()
    idle(None if pocket else slot)
    check(locked() == slot, 'lost slot')
    check(guard['safe'](sensor, 58000 if pocket else 62000), 'Tctl rose during preflight')
    # Timeout inside PID namespace: PID 1 exits with driver; kernel reaps
    # namespace children before the outer bwrap (and then editor-lock) returns.
    with (run/'console').open('w') as out:
        raise SystemExit(sp.run(args, stdin=sp.DEVNULL, stdout=out, stderr=sp.STDOUT).returncode)


if __name__ == '__main__':
    main(*sys.argv[1:])
