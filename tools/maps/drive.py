"""Validate a complete declarative script before starting the isolated editor."""

import hashlib
import os
import re
import signal
import subprocess as sp
import time
from importlib import import_module
from pathlib import Path

from tools.maps.mapio import DOCS, MODEL, display, numbers, require

WAIT_LIMIT = 60
MAX_KEYS = 3
WHEEL_FIELDS = 2
WHEEL_LIMIT = 60
WATCH_X = 500
WATCH_Y = 950
COLOUR_FIELDS = 4
PAINT_LEFT = 650
PAINT_RIGHT = 1460
PAINT_TOP = 250
PAINT_BOTTOM = 1410
VIEW_LEFT = 590
VIEW_RIGHT = 1520
VIEW_TOP = 186
VIEW_BOTTOM = 1440
REQUIRED_NICE = 19
LAST_ATTEMPT = 4
# Minimum free space only, not an allocation or cap. Budget 512 MiB in host RAM admission.
# /dev/shm normally shares the fresh /dev tmpfs rather than being a mount.
SCRATCH = {"/tmp": (256 << 20, 4096), "/run": (64 << 20, 1024), "/dev/shm": (192 << 20, 2048)}


folder = Path("/evidence")


def validate(text, mode):
    """Fail before X startup, even on a malformed action near the end."""
    width, height = display(text)
    lines = text.splitlines()
    require(lines and lines[-1] == "end" and lines.count("end") == 1, "incomplete steps")
    for n, line in enumerate(lines):
        op, *a = line.split()
        require(line == " ".join([op, *a]), "noncanonical action")
        if op in ("end", "tall", "sealed"):
            require(not a and (op != "tall" or n == 0) and (op != "sealed" or mode == "duplicate"), line)
        elif op == "wait":
            require(len(a) == 1 and 0 < float(a[0]) <= WAIT_LIMIT, line)
        elif op in ("snap", "expect"):
            require(len(a) > 0 and (len(a) == 1) == (op == "snap") and re.fullmatch("[a-zA-Z0-9_-]+", a[0]), line)
        elif op == "key":
            require(1 <= len(a) <= MAX_KEYS and all(re.fullmatch("[A-Za-z0-9+]+", k) for k in a), line)
        elif op == "type":
            require(
                len(a) == 1
                and re.fullmatch(
                    r"(?:[a-zA-Z0-9_*.-]+|Z:\\(?:inputs|game\\TerrainEditorData|evidence|harvest)\\[a-zA-Z0-9_.]+)",
                    a[0],
                )
                and ".." not in line,
                line,
            )
        elif op == "wheel":
            require(len(a) == WHEEL_FIELDS and 0 < int(a[0]) <= WHEEL_LIMIT and a[1] in ("4", "5"), line)
        else:
            validate_pointer(op, a, line, mode, (width, height))
    return lines


def validate_pointer(op, a, line, mode, size):
    """Check action coordinates, display size and permitted edit mode."""
    width, height = size
    tall = width == height
    if op == "dialog":
        require(" ".join(a[2:]) in ("Open", "Save As", "Search Tree", "Add New Terrain Region"), line)
        a = a[:2]
    coords = {
        "click": 2,
        "dialog": 2,
        "move": 2,
        "look": 2,
        "hover": 2,
        "prop": 2,
        "box": 4,
        "seam": 4,
        "rectangle": 4,
        "paint": 6,
        "inset": 6,
        "await_pixel": 2,
        "await_rgb": 2,
    }
    require(op in coords and all(x.isdecimal() for x in a), line)
    values = list(map(int, a))
    count = coords[op]
    points, extra = values[:count], values[count:]
    require(numbers(points[::2], count // 2, width) and numbers(points[1::2], count // 2, height), line)
    x, y = points[:2]
    if op in ("await_pixel", "await_rgb"):
        require(
            tall
            and 0 < x < WATCH_X
            and 0 < y < WATCH_Y
            and len(extra) == COLOUR_FIELDS
            and numbers(extra[:3], 3, 256)
            and 0 < extra[-1] <= (55 if op == "await_rgb" else 82),
            line,
        )
    else:
        require(numbers(extra, 3 if op == "paint" else 0, 256), line)
    if op in ("look", "hover"):
        require(tall and PAINT_LEFT <= x <= PAINT_RIGHT and PAINT_TOP <= y <= PAINT_BOTTOM, line)
    if op == "prop":
        require(VIEW_LEFT <= x <= VIEW_RIGHT and VIEW_TOP <= y <= VIEW_BOTTOM, line)
    if op in ("seam", "rectangle"):
        require(tall and mode == {"seam": "pocket", "rectangle": "duplicate"}[op] and points == MODEL[op], line)


def readonly(mounts, maps, copied=False):
    """Check effective mounts inside the namespace, not just host arguments."""
    flags = {m[4]: m[5].split(",") for m in map(str.split, mounts)}
    paths = ["/game/Data"]
    if maps:
        paths.append("/" + DOCS)
        if copied:
            paths.append("/evidence/copy")
    return all("ro" in flags.get(path, []) for path in paths)


def do(*args):
    """Send one bounded command to the private X server."""
    sp.run(["xdotool", *args], check=True, timeout=7)


def snap(name):
    """Record both the frame and its actual window titles."""
    grabber = import_module("PIL.ImageGrab")

    grabber.grab(xdisplay=":93").save(folder / (name + ".png"))
    with (folder / (name + ".txt")).open("w") as out:
        sp.run(["xwininfo", "-root", "-tree"], stdout=out, check=True)


def strip(a):
    """Separate Ctrl transitions from the drag on the single-CPU tall display."""
    do("mousemove", *a[:2], "sleep", "1.5", "keydown", "Control_L", "sleep", "1.5")
    do("mousedown", "1", "sleep", "2", "mousemove", *a[2:], "sleep", "2")
    do("mouseup", "1", "sleep", "1.5", "keyup", "Control_L")


def box(a):
    """One calibrated Ctrl-drag."""
    do(
        "mousemove",
        *a[:2],
        "sleep",
        ".8",
        "keydown",
        "Control_L",
        "sleep",
        ".6",
        "mousedown",
        "1",
        "sleep",
        ".75",
        "mousemove",
        *a[2:],
        "sleep",
        ".95",
        "mouseup",
        "1",
        "sleep",
        ".6",
        "keyup",
        "Control_L",
    )


def _volume(path):
    """Read capacity and mount identity from the same physical directory."""
    require(Path(path).resolve(strict=True) == Path(path), "aliased private scratch")
    fd = os.open(path, os.O_DIRECTORY | os.O_RDONLY | os.O_NOFOLLOW)
    try:
        rows = Path(f"/proc/self/fdinfo/{fd}").read_text().splitlines()
        (mount,) = [line.split()[1] for line in rows if line.startswith("mnt_id:")]
        dev = os.fstat(fd).st_dev
        return mount, f"{os.major(dev)}:{os.minor(dev)}", os.fstatvfs(fd)
    finally:
        os.close(fd)


def private_space(mounts):
    """Refuse missing, shared, or undersized sandbox scratch before X starts."""
    seen = set()
    for path, (size, files) in SCRATCH.items():
        mount, device, fs = _volume(path)
        (row,) = [line for line in mounts if line.split()[0] == mount]
        left, right = row.split(" - ")
        _, _, actual, root, target, flags, *_ = left.split()
        allowed = ("/dev", path) if path == "/dev/shm" else (path,)
        require(actual == device and device not in seen and root == "/" and target in allowed, "wrong private mount")
        require(right.split()[0] == "tmpfs" and "rw" in flags.split(",") and not fs.f_flag & os.ST_RDONLY, path)
        free = fs.f_bavail * fs.f_frsize
        require(free >= size and fs.f_favail >= files, f"insufficient private space: {path}")
        seen.add(device)
        print("private scratch", path, mount, device, free, fs.f_favail, flush=True)


def verified_recipe():
    """Return the pinned steps and geometry only inside the expected namespace."""
    if not (
        os.environ.get("DISPLAY") == ":93"
        and Path("/drive.py").samefile(__file__)
        and os.getppid() == 1
        and not Path("/tmp/.X11-unix").exists()
        and os.getcwd() == "/"
        and os.environ.get("LP_NUM_THREADS") == "1"
        and os.nice(0) == REQUIRED_NICE
        and os.sched_getaffinity(0) == {0}
    ):
        raise SystemExit("not in editor sandbox")
    signal.alarm(240)
    maps = os.environ["MAPS_READONLY"] == "1"
    mounts = Path("/proc/self/mountinfo").read_text().splitlines()
    private_space(mounts)
    if not readonly(mounts, maps, (folder / "copy").exists()):
        raise SystemExit("unprotected mount")
    if maps:
        print("read-only Data and Custom_Maps, cpu0 nice19 lp1", flush=True)
    raw = (folder / "steps").read_bytes()
    require(hashlib.sha256(raw).hexdigest() == os.environ["STEPS_HASH"], "changed steps")
    text = raw.decode("ascii")
    lines = validate(text, os.environ["BIND_MODE"])
    width, height = display(text)
    if height != width:
        signal.alarm(120)
    return lines, width, height


def start_display(width, height):
    """Start the private display and wait for its socket before launching the editor."""
    os.chdir("/game")
    Path("/run/xdg").chmod(0o700)
    Path("/home/Documents").mkdir(exist_ok=True)
    size = f"{width}x{height}x24"
    display_process = sp.Popen(["/x/usr/bin/Xvfb", ":93", "-screen", "0", size, "-nolisten", "tcp", "-noreset"])
    for _ in range(50):
        if display_process.poll() is not None:
            raise SystemExit("Xvfb exited")
        if Path("/tmp/.X11-unix/X93").is_socket():
            # The socket can exist before the server can accept an X client.
            ready = sp.run(["xwininfo", "-root"], check=False, stdout=sp.DEVNULL, timeout=3)
            if ready.returncode == 0:
                break
        time.sleep(0.1)
    else:
        raise SystemExit("Xvfb failed")
    return display_process


def open_dialog(a):
    """Wait for the named modal before sending text."""
    # Wine can miss a modal click while rebuilding the region list.
    # Require an actual named window before sending any text.
    title = '"' + " ".join(a[2:]) + '"'
    for attempt in range(8):
        tree = sp.check_output(["xwininfo", "-root", "-tree"], text=True, timeout=5)
        if title in tree:
            time.sleep(0.6)
            break
        if attempt % 2 == 0:
            do("mousemove", *a[:2], "sleep", ".2", "click", "1")
        time.sleep(1.4)
    else:
        snap("timeout")
        raise SystemExit("missing dialog " + title)


def await_colour(op, a, line, grabber, screen):
    """Wait for the expected colour at the point or within its calibrated patch."""
    x, y, r, g, b, timeout = map(int, a)
    radius = 2 if op == "await_pixel" else 0
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        patch = grabber.grab(bbox=(x - radius, y - radius, x + radius + 1, y + radius + 1), xdisplay=":93")
        if screen.matches(patch, (r, g, b)):
            break
        time.sleep(1 if radius else 0.75)
    else:
        snap("notready" if radius else "stale")
        raise SystemExit("missing pane colour: " + line)


def draw_rectangle(a, grabber, screen):
    """Verify the viewport before dragging a selection rectangle."""
    try:
        screen.rectangle_view(grabber.grab(xdisplay=":93"))
    except ValueError:
        snap("view")
        raise
    do(
        "mousemove",
        *a[:2],
        "sleep",
        "1.2",
        "keydown",
        "Control_L",
        "sleep",
        ".8",
        "mousedown",
        "1",
        "sleep",
        "1.15",
        "mousemove",
        *a[2:],
        "sleep",
        "1.8",
        "mouseup",
        "1",
        "sleep",
        "1",
        "keyup",
        "Control_L",
    )


def hover(a):
    """Refresh the editor readout without changing the selected tool."""
    # Absolute unbuttoned moves can leave the editor's readout stale.
    # Stay within the sample; send motion but no clicks or wheel.
    x, y = map(int, a)
    do("mousemove", str(x - 6), str(y), "sleep", ".4")
    for _ in range(3):
        do(
            "mousemove_relative",
            "2",
            "1",
            "sleep",
            ".35",
            "mousemove_relative",
            "--",
            "2",
            "-1",
            "sleep",
            ".35",
        )
    with (folder / "hover.txt").open("a") as dst:
        sp.run(["xdotool", "getmouselocation"], stdout=dst, check=True, timeout=3)


def paint(a, line, grabber, screen):
    """Retry dropped strokes until the overview confirms the requested strip."""
    # Only evaluate a small patch of the rendered overview. Wine can
    # lose individual drags under load; never save a partial layout.
    _x0, _y0, _x1, _y1, x, y, *rgb = map(int, a)
    for attempt in range(5):
        patch = grabber.grab(bbox=(x - 2, y - 2, x + 3, y + 3), xdisplay=":93")
        if screen.matches(patch, tuple(rgb) if rgb else None):
            break
        if attempt == LAST_ATTEMPT:
            snap("miss")
            raise SystemExit("missed paint: " + line)
        if os.environ["BIND_MODE"] == "author":
            strip(a[:4])
        else:
            box(a[:4])
        do("mousemove", "550", "820")
        time.sleep(2.0)


def observe(op, a, line, grabber, screen):
    """Execute a wait, capture or evidence check."""
    if op == "wait":
        time.sleep(float(a[0]))
    elif op == "snap":
        snap(a[0])
    elif op == "expect":
        name, *title = a
        snap(name)
        if (" ".join(title)) not in (folder / (name + ".txt")).read_text():
            raise SystemExit("wrong window at " + name)
    elif op == "dialog":
        open_dialog(a)
    elif op in ("await_rgb", "await_pixel"):
        await_colour(op, a, line, grabber, screen)
    elif op == "rectangle":
        draw_rectangle(a, grabber, screen)
    elif op == "sealed":
        screen.sealed(grabber.grab(xdisplay=":93"))


def pointer(op, a):
    """Send one validated click, drag or tool selection."""
    if op == "click":
        do("mousemove", *a, "sleep", "0.12", "click", "1")
    elif op == "prop":
        # Props pane: place decorative model, not an interactive object.
        x, y = a
        do(
            "mousemove",
            x,
            y,
            "sleep",
            ".45",
            "keydown",
            "Shift_L",
            "sleep",
            ".3",
            "click",
            "1",
            "sleep",
            ".35",
            "keyup",
            "Shift_L",
        )
    elif op == "move":
        do("mousemove", *a)
    elif op == "look":
        # Read-only motion with rectangle tool armed, no button events.
        x, y = map(int, a)
        do(
            "mousemove",
            str(x - 8),
            str(y),
            "sleep",
            ".5",
            "keydown",
            "Control_L",
            "sleep",
            ".5",
            "mousemove",
            str(x),
            str(y),
            "sleep",
            "1.0",
            "keyup",
            "Control_L",
            "sleep",
            "1.5",
        )
    elif op == "hover":
        hover(a)
    elif op == "wheel":
        do("click", "--repeat", a[0], "--delay", "85", a[1])
    elif op == "seam":
        do(
            "mousemove",
            *a[:2],
            "keydown",
            "Control_L",
            "sleep",
            "1.3",
            "mousedown",
            "1",
            "sleep",
            "1.3",
            "mousemove",
            *a[2:],
            "sleep",
            "1.6",
            "mouseup",
            "1",
            "sleep",
            ".9",
            "keyup",
            "Control_L",
        )
    elif op == "box":
        box(a)


def main():
    """PID 1 reaps every namespace child on alarm, thermal abort or normal exit."""
    start = time.monotonic()
    lines, width, height = verified_recipe()
    grabber = import_module("PIL.ImageGrab")
    screen = import_module("tools.maps.screen")

    server = start_display(width, height)
    editor = sp.Popen(["/proton/proton", "run", "./Public_PGTerrainEditor64.exe"])
    for line in lines:
        if server.poll() is not None or editor.poll() is not None:
            raise SystemExit("private display or editor stopped before recipe end")
        op, *a = line.strip().split()
        print(round(time.monotonic() - start, 2), line.strip(), flush=True)
        if op == "tall":
            continue
        if op == "end":
            print("closing private session", editor.poll(), flush=True)
            return
        if op in ("wait", "snap", "expect", "dialog", "await_rgb", "await_pixel", "rectangle", "sealed"):
            observe(op, a, line, grabber, screen)
        elif op in ("click", "prop", "move", "look", "hover", "wheel", "seam", "box"):
            pointer(op, a)
        elif op in ("paint", "inset"):
            paint(a, line, grabber, screen)
        elif op == "type":
            do("type", "--delay", "25", "--", " ".join(a))
        elif op == "key":
            do("key", *a)
        else:
            raise ValueError(op)
        time.sleep(0.18)


if __name__ == "__main__":
    main()
