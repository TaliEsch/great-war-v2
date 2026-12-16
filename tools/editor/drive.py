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
display_process = sp.Popen(['/x/usr/bin/Xvfb', ':93', '-screen', '0', screen, '-nolisten', 'tcp', '-noreset'])
for _ in range(50):
    if display_process.poll() is not None:
        raise SystemExit('Xvfb exited')
    if Path('/tmp/.X11-unix/X93').is_socket():
        # The socket can exist before the server can accept an X client.
        ready = sp.run(['xwininfo', '-root'], stdout=sp.DEVNULL, timeout=3)
        if ready.returncode == 0:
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
        if display_process.poll() is not None or editor.poll() is not None:
            raise SystemExit('private display or editor stopped before recipe end')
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
        elif op == 'await_rgb':
            # Wait for actual selection/overview redraw before moving the
            # cursor back over the terrain; never infer it from elapsed time.
            x, y, r, g, b, timeout = map(int, a)
            if not (tall and 0 < x < 500 and 0 < y < 950 and 0 < timeout <= 55):
                raise SystemExit('outside editor pane or deadline')
            deadline = time.monotonic() + timeout
            while time.monotonic() < deadline:
                patch = ImageGrab.grab(bbox=(x,y,x+1,y+1), xdisplay=':93')
                if patch.getpixel((0,0))[:3] == (r,g,b):
                    break
                time.sleep(.75)
            else:
                snap('stale')
                raise SystemExit('missing pane colour: '+line)
        elif op == 'click':
            do('mousemove', *a, 'sleep', '0.12', 'click', '1')
        elif op == 'prop':
            # Props pane: place decorative model, not an interactive object.
            x, y = a
            if not (590 <= int(x) <= 1520 and 186 <= int(y) <= 1440):
                raise SystemExit('outside terrain')
            do('mousemove', x, y, 'sleep', '.45', 'keydown', 'Shift_L',
               'sleep', '.3', 'click', '1', 'sleep', '.35', 'keyup', 'Shift_L')
        elif op == 'move':
            do('mousemove', *a)
        elif op == 'look':
            # Read-only motion with rectangle tool armed, no button events.
            x, y = map(int, a)
            if not (tall and 650 <= x <= 1460 and 250 <= y <= 1410):
                raise SystemExit('outside tall view')
            do('mousemove', str(x-8), str(y), 'sleep', '.5', 'keydown', 'Control_L',
               'sleep', '.5', 'mousemove', str(x), str(y), 'sleep', '1.0',
               'keyup', 'Control_L', 'sleep', '1.5')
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
        elif op == 'seam':
            if os.environ.get('POCKET_RECIPE') != '1' or a != ['1305','776','1450','875']:
                raise SystemExit('not the approved pocket recipe')
            do('mousemove', *a[:2], 'keydown', 'Control_L', 'sleep', '1.3',
               'mousedown', '1', 'sleep', '1.3', 'mousemove', *a[2:], 'sleep', '1.6',
               'mouseup', '1', 'sleep', '.9', 'keyup', 'Control_L')
        elif op == 'box':
            box(a)
        elif op in ('paint', 'inset'):
            # Only evaluate a small patch of the rendered overview. Wine can
            # lose individual drags under load; never save a partial layout.
            x0, y0, x1, y1, x, y, *rgb = map(int, a)
            def matches(color):
                if op == 'paint':
                    return color[:3] == tuple(rgb)
                # Brush colours depend on context. This is a retry gate on
                # initially clear land only, not verification of its value.
                return color[:3] != (0,255,0)
            for attempt in range(5):
                patch = ImageGrab.grab(bbox=(x-2, y-2, x+3, y+3), xdisplay=':93')
                if sum(n for n, color in patch.getcolors() if matches(color)) >= 16:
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
