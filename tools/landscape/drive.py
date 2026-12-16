"""Private X server and standalone editor driver. Runs only in isolate.py."""
import hashlib
import os
from pathlib import Path
import signal
import subprocess as sp
import time
from PIL import ImageGrab

start = time.monotonic()
if not (os.environ.get('DISPLAY') == ':93' and Path('/drive.py').samefile(__file__) and
        os.getppid() == 1 and not Path('/tmp/.X11-unix').exists() and os.getcwd() == '/game'):
    raise SystemExit('not in editor sandbox')
tall = Path('/steps').read_text().startswith('tall\n')
signal.alarm(240 if tall else 120)
Path('/run/xdg').chmod(0o700)
Path('/home/Documents').mkdir(exist_ok=True)
screen = '1600x1600x24' if tall else '1600x1050x24'
if not os.statvfs('/game/Data').f_flag & os.ST_RDONLY:
    raise SystemExit('unprotected Data')
x = sp.Popen(['/x/usr/bin/Xvfb', ':93', '-screen', '0', screen, '-nolisten', 'tcp', '-noreset'])
for _ in range(50):
    if Path('/tmp/.X11-unix/X93').is_socket():
        break
    time.sleep(.1)
else:
    raise SystemExit('Xvfb failed')
editor = sp.Popen(['/proton/proton', 'run', './Public_PGTerrainEditor64.exe'])
folder = Path('/evidence')


def do(*args, timeout=7):
    sp.run(['xdotool', *args], check=True, timeout=timeout)


def snap(name):
    ImageGrab.grab(xdisplay=':93').save(folder/(name+'.png'), compress_level=1)
    with (folder/(name+'.txt')).open('w') as out:
        sp.run(['xwininfo', '-root', '-tree'], stdout=out, check=True)


# GUI-only feedback for a four-tree writer. Glyph hashes read at rest
# (no hover preview) on the tall layout. Reject an unknown count.
GLYPHS = [
    'ed313c1690ce17182f8ffcb46018942c1707e253942ec744cfed09c1aad81d44',
    '45f8aab788d673b5624f7baee7417456cf6f5d4f8866e109fb7e6440696a3846',
    '2271607ebc3904b5298fb2c66976d327e68322a87cc81040ae1778f70c1b62d4',
    'a73978e425a60a74d5eb091a87b4909c2065c1de1064d1830f1df87e1ed49bc3',
    '08c23661292040a387255a910fd9c3c58c63071dff31c36424995639bec7bab6',
]


def count():
    patch = ImageGrab.grab(xdisplay=':93').crop((1109,1584,1131,1597)).convert('L')
    return GLYPHS.index(hashlib.sha256(patch.tobytes()).hexdigest())


def place(number, x, y):
    if not tall or not (1 <= number <= 4 and 880 <= x <= 1320 and 590 <= y <= 1060):
        raise SystemExit('check site')
    for attempt in range(3):
        if count() != number-1:
            raise SystemExit('wrong initial count')
        do('mousemove', '152', '286', 'sleep', '.2', 'click', '1', 'sleep', '1.8',
           'mousemove', str(x-2), str(y), 'sleep', '1', 'keydown', 'Shift_L',
           'sleep', '1', 'mousemove', str(x), str(y), 'sleep', '1.7',
           'mousedown', '1', 'sleep', '.45', 'mouseup', '1', 'sleep', '.75',
           'keyup', 'Shift_L', 'sleep', '1.6', 'mousemove', '1430', '1330',
           'sleep', '1', 'click', '1', 'sleep', '3', timeout=17)
        snap(f'tree{number}-{attempt}')
        actual = count()
        print('tree',number,'attempt',attempt,'resting count',actual,flush=True)
        if actual == number:
            return
    raise SystemExit('missing prop')


with Path('/steps').open() as f:
    while True:
        line = f.readline()
        if not line:
            time.sleep(.1)
            continue
        op, *a = line.strip().split()
        print(round(time.monotonic()-start, 2), line.strip(), flush=True)
        if op == 'tall':
            continue
        if op == 'end':
            break
        if op == 'wait':
            time.sleep(float(a[0]))
        elif op == 'snap':
            snap(a[0])
        elif op == 'expect':
            name, *title = a
            snap(name)
            if (' '.join(title)) not in (folder/(name+'.txt')).read_text():
                raise SystemExit('wrong window at ' + name)
        elif op == 'dialog':
            # Wine can miss a modal click while rebuilding the region list.
            # Require an actual named window before sending any text.
            title = '"' + ' '.join(a[2:]) + '"'
            for attempt in range(8):
                tree = sp.check_output(['xwininfo', '-root', '-tree'], text=True, timeout=5)
                if title in tree:
                    time.sleep(.6)
                    break
                if attempt % 2 == 0:
                    do('mousemove', *a[:2], 'sleep', '.2', 'click', '1')
                time.sleep(1.4)
            else:
                snap('timeout')
                raise SystemExit('missing dialog ' + title)
        elif op == 'click':
            do('mousemove', *a, 'sleep', '0.12', 'click', '1')
        elif op in ('prop', 'plant'):
            # Props pane: place decorative model, not an interactive object.
            x, y = a
            if not (590 <= int(x) <= 1520 and 186 <= int(y) <= 1440):
                raise SystemExit('outside terrain')
            rest = '1.8' if op == 'plant' else '1.2'
            do('mousemove', x, y, 'sleep', rest, 'keydown', 'Shift_L',
               'sleep', rest, 'mousedown', '1', 'sleep', '1.1' if op == 'plant' else '.55', 'mouseup', '1',
               'sleep', '.8', 'keyup', 'Shift_L')
        elif op in ('group','slowgroup','prime'):
            if not tall or len(a)!=8 or count()!=0:
                raise SystemExit('bad group')
            first = a[-2:] if op == 'prime' else a[:2]
            do('mousemove',*first,'sleep','2','keydown','Shift_L','sleep','2')
            if op == 'prime':
                do('mousemove','903','1033','sleep','2','mousemove',*first,'sleep','4')
                snap('primed')
            for i, (x,y) in enumerate(zip(a[::2],a[1::2])):
                if not (880 <= int(x) <= 1320 and 590 <= int(y) <= 1060):
                    raise SystemExit('check site')
                do('mousemove',str(int(x)-2),y,'sleep','1.5','mousemove',x,y,'sleep','3')
                if op == 'slowgroup':
                    do('mousemove',x,str(int(y)+1),'sleep','2','mousemove',x,y,'sleep','3')
                snap(f'hover{i}')
                do('mousedown','1','sleep','.35','mouseup','1','sleep','4')
                snap(f'planted{i}')
            do('keyup','Shift_L','sleep','4')
        elif op == 'four':
            if count()!=4:
                raise SystemExit('wrong final count')
        elif op == 'tree':
            place(*map(int,a))
        elif op == 'pan':
            # Manual p6: Alt+right. Endpoints must remain in the viewport.
            if not tall or len(a) != 4 or not all(590 <= int(x) <= 1520 and 186 <= int(y) <= 1440
                                                   for x,y in zip(a[::2], a[1::2])):
                raise SystemExit('bad pan')
            do('mousemove', *a[:2], 'sleep', '.55', 'keydown', 'Alt_L', 'sleep', '.45',
               'mousedown', '3', 'sleep', '.6', 'mousemove', *a[2:], 'sleep', '.7',
               'mouseup', '3', 'sleep', '.5', 'keyup', 'Alt_L')
        elif op == 'move':
            do('mousemove', *a)
        elif op == 'wheel':
            do('click', '--repeat', a[0], '--delay', '85', a[1])
        elif op == 'type':
            do('type', '--delay', '25', '--', ' '.join(a))
        elif op == 'key':
            do('key', *a)
        else:
            raise ValueError(op)
        time.sleep(.18)
print('closing private session', editor.poll(), flush=True)
