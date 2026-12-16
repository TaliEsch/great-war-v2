"""Private X server and standalone editor driver. Runs only in isolate.py."""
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
tall = Path('/evidence/steps').read_text().startswith('tall\n')
signal.alarm(240 if tall else 120)
Path('/run/xdg').chmod(0o700)
Path('/home/Documents').mkdir(exist_ok=True)
screen = '1600x1600x24' if tall else '1600x1050x24'
x = sp.Popen(['/x/usr/bin/Xvfb', ':93', '-screen', '0', screen, '-nolisten', 'tcp', '-noreset'])
for _ in range(50):
    if Path('/tmp/.X11-unix/X93').is_socket():
        break
    time.sleep(.1)
else:
    raise SystemExit('Xvfb failed')
editor = sp.Popen(['/proton/proton', 'run', './Public_PGTerrainEditor64.exe'])
folder = Path('/evidence')


def do(*args):
    sp.run(['xdotool', *args], check=True, timeout=7)


def snap(name):
    ImageGrab.grab(xdisplay=':93').save(folder/(name+'.png'), compress_level=1)
    with (folder/(name+'.txt')).open('w') as out:
        sp.run(['xwininfo', '-root', '-tree'], stdout=out, check=True)


def box(a):
    do('mousemove', *a[:2], 'sleep', '.8', 'keydown', 'Control_L', 'sleep', '.6',
       'mousedown', '1', 'sleep', '.75', 'mousemove', *a[2:], 'sleep', '.95',
       'mouseup', '1', 'sleep', '.6', 'keyup', 'Control_L')


with (folder/'steps').open() as f:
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
        elif op == 'move':
            do('mousemove', *a)
        elif op == 'wheel':
            do('click', '--repeat', a[0], '--delay', '85', a[1])
        elif op == 'box':
            box(a)
        elif op == 'await_pixel':
            # Wait for a positive GUI indication, never infer readiness from time alone.
            x, y, r, g, b, seconds = map(int, a)
            for _ in range(seconds):
                patch = ImageGrab.grab(bbox=(x-2, y-2, x+3, y+3), xdisplay=':93')
                if sum(n for n, color in patch.getcolors() if color[:3] == (r,g,b)) >= 16:
                    break
                time.sleep(1)
            else:
                snap('notready')
                raise SystemExit('missing indication: '+line)
        elif op == 'black':
            # The delayed click failure sometimes leaves a five-pixel spot
            # in the neutral waist. Require the whole 11x11 patch clean.
            x, y = map(int, a)
            patch = ImageGrab.grab(bbox=(x-5, y-5, x+6, y+6), xdisplay=':93')
            if patch.convert('RGB').getbbox():
                snap('stray')
                raise SystemExit('contaminated neutral patch')
        elif op == 'paint':
            # Only evaluate a small patch of the rendered overview. Wine can
            # lose individual drags under load; never save a partial layout.
            x0, y0, x1, y1, x, y, r, g, b = map(int, a)
            for attempt in range(5):
                patch = ImageGrab.grab(bbox=(x-2, y-2, x+3, y+3), xdisplay=':93')
                if sum(n for n, color in patch.getcolors() if color[:3] == (r,g,b)) >= 16:
                    break
                if attempt == 4:
                    snap('miss')
                    raise SystemExit('missed paint: '+line)
                box(a[:4])
                do('mousemove', '550', '820')
                time.sleep(2.0)
        elif op == 'type':
            do('type', '--delay', '25', '--', ' '.join(a))
        elif op == 'key':
            do('key', *a)
        else:
            raise ValueError(op)
        time.sleep(.18)
print('closing private session', editor.poll(), flush=True)
