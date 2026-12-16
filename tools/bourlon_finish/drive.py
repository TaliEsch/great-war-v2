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
if not any(l.split()[4] == '/game/Data' and 'ro' in l.split()[5].split(',')
           for l in Path('/proc/self/mountinfo').read_text().splitlines()):
    raise SystemExit('not read-only')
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
    sp.run(['xdotool', *args], check=True, timeout=18)


def snap(name):
    ImageGrab.grab(xdisplay=':93').save(folder/(name+'.png'))
    with (folder/(name+'.txt')).open('w') as out:
        sp.run(['xwininfo', '-root', '-tree'], stdout=out, check=True)


def box(a):
    do('mousemove', *a[:2], 'sleep', '1.5', 'keydown', 'Control_L', 'sleep', '1.5',
       'mousedown', '1', 'sleep', '2', 'mousemove', *a[2:], 'sleep', '2',
       'mouseup', '1', 'sleep', '1.5', 'keyup', 'Control_L')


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
            for _ in range(20):
                tree = sp.check_output(["xwininfo", "-root", "-tree"], text=True, timeout=5)
                if " ".join(title) in tree:
                    break
                time.sleep(1)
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
        elif op == 'look':
            # Read-only motion with rectangle tool armed, no button events.
            x, y = map(int, a)
            if not (tall and 650 <= x <= 1460 and 250 <= y <= 1410):
                raise SystemExit('outside tall view')
            do('mousemove', str(x-8), str(y), 'sleep', '.5', 'keydown', 'Control_L',
               'sleep', '.5', 'mousemove', str(x), str(y), 'sleep', '1.0',
               'keyup', 'Control_L', 'sleep', '1.5')
        elif op in ('probe','release'):
            # Diagnostic on a read-only overlay: while the left button is
            # held a Ctrl rectangle is pending, not yet painted.
            if not tall or not (folder/'steps').read_text().endswith('release\nend\n'):
                raise SystemExit('not a probe')
            if op=='probe':
                do('keydown','Control_L','sleep','1.5','mousedown','1','sleep','2')
            else:
                do('mouseup','1','sleep','1.5','keyup','Control_L')
        elif op in ('down','up'):
            if a not in (['2'],['3']):
                raise SystemExit('expected non-paint button')
            do('mouse'+op,*a)
        elif op == 'focus':
            with (folder/'trace.txt').open('a') as dst:
                def active():
                    sp.run(['xdotool','getwindowfocus','-f','getwindowname'],stdout=dst,stderr=dst,timeout=3)
                active()
                windows = sp.check_output(['xdotool','search','--onlyvisible','--name',
                                          '^V2_BOURLON_01.*TerrainEditor$'],text=True).split()
                if len(windows)!=1:
                    raise SystemExit('missing editor')
                do('windowfocus',windows[0])
                active()
        elif op == 'motion':
            # Absolute XTEST vs xdotool's XWarpPointer, private Xvfb only.
            import ctypes as ct
            x11=ct.CDLL('libX11.so.6')
            xtst=ct.CDLL('libXtst.so.6')
            x11.XOpenDisplay.restype=ct.c_void_p
            display=ct.c_void_p(x11.XOpenDisplay(b':93'))
            if not display:
                raise SystemExit('missing private display')
            xx,yy=map(int,a)
            for k in range(12):
                xtst.XTestFakeMotionEvent(display,0,xx+k%3,yy,ct.c_ulong(0))
                x11.XFlush(display)
                time.sleep(.1)
            x11.XCloseDisplay(display)
            time.sleep(1)
        elif op == 'delta':
            dx,dy=map(int,a)
            if not (tall and abs(dx)<260 and abs(dy)<260):
                raise SystemExit('excessive motion')
            do('mousemove_relative','--',*a,'sleep','2')
            with (folder/'trace.txt').open('a') as dst:
                sp.run(['xdotool','getmouselocation'],stdout=dst,check=True,timeout=3)
        elif op == 'trace':
            # Repeated genuine motion within a sample, without paint. A single
            # warp may miss an editor input poll even though X sees the move.
            x,y = map(int,a)
            if not (tall and 650<=x<=1460 and 250<=y<=1410):
                raise SystemExit('outside sample area')
            do('mousemove',str(x-5),str(y),'sleep','.4',
               *(['mousemove_relative','2','1','sleep','.05',
                  'mousemove_relative','--','-2','-1','sleep','.05']*20),
               'mousemove',str(x),str(y),'sleep','1.3')
            with (folder/'trace.txt').open('a') as dst:
                sp.run(['xdotool','getmouselocation'],stdout=dst,check=True,timeout=3)
        elif op == 'wheel':
            do('click', '--repeat', a[0], '--delay', '85', a[1])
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
