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
    ImageGrab.grab(xdisplay=':93').save(folder/(name+'.png'))
    with (folder/(name+'.txt')).open('w') as out:
        sp.run(['xwininfo', '-root', '-tree'], stdout=out, check=True)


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
        elif op == 'hover':
            # Absolute unbuttoned moves can leave the editor's readout stale.
            # Stay within the sample; send motion but no clicks or wheel.
            x, y = map(int, a)
            if not (tall and 650 <= x <= 1460 and 250 <= y <= 1410):
                raise SystemExit('outside tall view')
            do('mousemove', str(x-6), str(y), 'sleep', '.4')
            for _ in range(3):
                do('mousemove_relative', '2', '1', 'sleep', '.35',
                   'mousemove_relative', '--', '2', '-1', 'sleep', '.35')
            with (folder/'hover.txt').open('a') as dst:
                sp.run(['xdotool', 'getmouselocation'], stdout=dst, check=True, timeout=3)
        elif op == 'wheel':
            do('click', '--repeat', a[0], '--delay', '85', a[1])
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
        elif op == 'rectangle':
            # One narrow rectangle only after fitting the entire terrain and
            # seeing skirt, band, lip and inboard clear. Fail closed on lag.
            if a != ['560','1421','1573','1458']:
                raise ValueError(a)
            im = ImageGrab.grab(xdisplay=':93').convert('RGB')
            for x in [668, 961, 1365]:
                for y, channel in [(1360,'g'), (1410,'b'), (1439,'g'), (1460,'m')]:
                    r,g,b = im.getpixel((x,y))
                    observed = 'b' if b>g+5 and b>r+7 else 'g' if g>max(b,r)+10 else 'm' if min(r,b)>g+7 else '?'
                    if observed != channel:
                        snap('view')
                        raise SystemExit(f'bad view {x},{y}: {observed}')
            do('mousemove', *a[:2], 'sleep', '1.2', 'keydown', 'Control_L', 'sleep', '.8',
               'mousedown', '1', 'sleep', '1.15', 'mousemove', *a[2:], 'sleep', '1.8',
               'mouseup', '1', 'sleep', '1', 'keyup', 'Control_L')
        elif op == 'sealed':
            im = ImageGrab.grab(xdisplay=':93').convert('RGB')
            for x in range(115,399):
                if any(im.getpixel((x,y)) != (18,52,86) for y in range(737,740)):
                    raise SystemExit(f'not sealed at {x}')
        elif op == 'type':
            do('type', '--delay', '25', '--', ' '.join(a))
        elif op == 'key':
            do('key', *a)
        else:
            raise ValueError(op)
        time.sleep(.18)
print('closing private session', editor.poll(), flush=True)
