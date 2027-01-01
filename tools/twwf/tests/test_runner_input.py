"""Hermetic hidden-screen runner commands. No session inheritance, real process probes or input."""

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from tools.twwf.tests import registered

RUNNER = Path(__file__).resolve().parents[2] / "runner"
GAME = "steam_app_2109370"
OTHER = "private-canary"
TREE = f'  0x10 "The Great War: {OTHER}": ("client" "{GAME}") 1280x720+0+0'
TOOLS = ("xprop", "xwininfo", "pgrep", "systemctl", "xdotool", "gamescopectl", "ffmpeg")
HIDDEN_DISPLAY = ":2"
HIDDEN_WAYLAND = "gamescope-0"
GAMESCOPE_PID = "5555"
NET_PID = "7777"
NET_START = "123456"

# Separate interpreter with a disposable HOME and PATH. Enforce the fake command
# boundary even if a helper regresses to absolute executable names or resets PATH.
BOOT = r"""
import os, runpy, subprocess, sys, time
from pathlib import Path
root = Path.home()
bin_dir = root / 'bin'
allowed = {str(p) for p in bin_dir.iterdir() if not p.is_symlink()}
def guard(event, args):
    if event in ('subprocess.Popen', 'os.posix_spawn'):
        exe, env = os.fsdecode(args[0]), args[-1]
        if str(bin_dir / exe) not in allowed and exe not in allowed:
            if '/' not in exe and not (bin_dir / exe).exists():
                raise FileNotFoundError
            os._exit(99)
        if (env if env is not None else os.environ).get('PATH') != str(bin_dir):
            os._exit(99)
    if event in ('os.system', 'os.exec', 'os.kill'):
        os._exit(99)
sys.addaudithook(guard)
run = subprocess.run
def bounded(command, **kwargs):
    if not 0 < kwargs.get('timeout', 0) <= 15:
        os._exit(99)
    if Path(command[0]).name == os.environ.get('FAKE_TIMEOUT'):
        raise subprocess.TimeoutExpired(command, kwargs['timeout'])
    return run(command, **kwargs)
subprocess.run = bounded
orig_stat = os.stat
def fake_stat(path, *args, **kwargs):
    if isinstance(path, str) and path == f"/proc/{os.environ.get('FAKE_NET_PID', '')}/ns/net":
        target = os.environ.get('FAKE_NET_NS', '')
        if not target:
            raise FileNotFoundError(path)
        return orig_stat(target, *args, **kwargs)
    return orig_stat(path, *args, **kwargs)
os.stat = fake_stat
orig_read_text = Path.read_text
def fake_read_text(self, *args, **kwargs):
    if str(self) == f"/proc/{os.environ.get('FAKE_NET_PID', '')}/stat":
        st = os.environ.get('FAKE_NET_START', '123456')
        return f"7777 (python3) S " + "0 " * 18 + f"{st} 0\n"
    return orig_read_text(self, *args, **kwargs)
Path.read_text = fake_read_text
samples = int(sys.argv[1])
def parent_alive(pid, sig):
    global samples
    assert (pid, sig) == (123, 0)
    if not samples:
        raise ProcessLookupError
    samples -= 1
os.kill = parent_alive
time.sleep = lambda _: None
sys.argv = sys.argv[2:]
runpy.run_path(sys.argv[0], run_name='__main__')
"""

FAKE = r"""#!/usr/bin/python3 -I
import json, os, struct, sys
from pathlib import Path
base = Path.home()
name = Path(sys.argv[0]).name
args = sys.argv[1:]
with (base / 'calls').open('a') as log:
    print(json.dumps([name, *args]), file=log)
print('private-canary', file=sys.stderr)
state = json.loads((base / 'state').read_text())

def answer(key, default):
    replies = state.get(key)
    if replies:
        value = replies.pop(0)
        (base / 'state').write_text(json.dumps(state))
        return value
    return default

if name == 'xprop':
    assert os.environ.get('DISPLAY') == state.get('expect_display', ':2')
    if args == ['-root', 'GAMESCOPE_PID']:
        print('GAMESCOPE_PID(CARDINAL) =', answer('gs_pid', '5555'))
    elif args == ['-root', 'GAMESCOPE_FOCUSED_WINDOW']:
        print('GAMESCOPE_FOCUSED_WINDOW(CARDINAL) =', answer('active', '16'))
    else:
        assert args[0] == '-id' and args[2:] == ['WM_CLASS']
        print(answer('identity', 'WM_CLASS(STRING) = "client", "steam_app_2109370"'))
elif name == 'xwininfo':
    assert os.environ.get('DISPLAY') == state.get('expect_display', ':2')
    assert args == ['-root', '-tree']
    print(state['tree'])
elif name == 'systemctl':
    assert args == ['--user', 'is-active', 'copy2-game.service']
    svc = state.get('copy2_service', 'inactive')
    if svc == 'error':
        sys.exit(1)
    print(svc)
    sys.exit(0 if svc == 'active' else 4)
elif name == 'pgrep':
    if args == ['-u', str(os.getuid()), '-f', r'gw-secon[d]|steam-link\.p[y]']:
        proc = state.get('copy2_proc', '')
        if proc == 'error':
            sys.exit(2)
        if not proc:
            sys.exit(1)
        print(proc)
    else:
        expect = ['--ns', state.get('expect_net_pid', '7777'), '--nslist', 'net', '-u', str(os.getuid())]
        assert args == [*expect, '-f', r'[C]lientG64\.exe ']
        pid = answer('clients', None)
        if not pid:
            sys.exit(1)
        print(pid)
elif name in ('ffmpeg', 'gamescopectl'):
    path = Path(args[-1])
    assert path.parent.parent == base / 'play-evidence/P1'
    assert not path.exists() and os.umask(0o077) == 0o077
    if name == 'ffmpeg':
        assert args[0:5] == ['-nostdin', '-loglevel', 'error', '-n', '-i']
        assert args[6:-1] == ['-vf', 'scale=1280:720:flags=area'] and Path(args[5]).is_file()
        size = state.get('size', [1280, 720])
        payload = b'\x89PNG\r\n\x1a\n\0\0\0\rIHDR' + struct.pack('>II', *size)
    else:
        assert args[0] == 'screenshot'
        assert os.environ.get('GAMESCOPE_WAYLAND_DISPLAY') == state.get('expect_wayland', 'gamescope-0')
        assert os.environ.get('WAYLAND_DISPLAY') == state.get('expect_wayland', 'gamescope-0')
        assert os.environ.get('DISPLAY') == state.get('expect_display', ':2')
        size = state.get('raw_size', [1280, 720])
        trailer = b'' if state.get('truncated') else b'\x00\x00\x00\x00IEND\xaeB`\x82'
        payload = b'\x89PNG\r\n\x1a\n\0\0\0\rIHDR' + struct.pack('>II', *size) + trailer
    if state.get('linked') == name:
        path.symlink_to(base / 'state')
    else:
        path.write_bytes(payload)
elif name == 'xdotool':
    assert os.environ.get('DISPLAY') == state.get('expect_display', ':2')
else:
    sys.exit(95)
if state.get('failure') in (name, args[-1]):
    sys.exit(4)
"""


class RunnerTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name).resolve()
        self.bin = self.home / "bin"
        self.bin.mkdir()
        for tool in TOOLS:
            path = self.bin / tool
            path.write_text(FAKE)
            path.chmod(0o700)
        for command in RUNNER.glob("game-*"):
            (self.home / command.name).symlink_to(command)
        (self.home / "guard_files.py").symlink_to(RUNNER / "guard_files.py")
        self.screen_file = self.home / ".game-session-screen"
        self.screen_file.write_text(f"{HIDDEN_DISPLAY} {HIDDEN_WAYLAND} {GAMESCOPE_PID}\n")
        self.screen_file.chmod(0o600)
        self.fake_ns = self.home / "isolated-ns"
        self.fake_ns.write_text("ns")
        self.net_file = self.home / ".game-session-net"
        self.net_file.write_text(f"{NET_PID} {NET_START} {self.fake_ns.stat().st_ino}\n")
        self.net_file.chmod(0o600)
        self.run_dir = self.home / "play-evidence/P1"
        self.run_dir.mkdir(parents=True, mode=0o700)
        self.run_dir.parent.chmod(0o700)
        self.out = self.run_dir / "A.png"
        self.full = self.run_dir / "A-full.png"

    def invoke(self, command, *args, status=0, samples=0, cwd=None, entry=None, **state):
        net_ns = state.pop("net_ns", None)
        net_start = state.pop("net_start", NET_START)
        state.setdefault("tree", TREE)
        (self.home / "state").write_text(json.dumps(state))
        log = self.home / "calls"
        log.write_text("")
        env = {
            "PATH": str(self.bin),
            "HOME": str(self.home),
            "DISPLAY": ":0",
            "WAYLAND_DISPLAY": "wayland-0",
            "XDG_RUNTIME_DIR": str(self.home),
            "DBUS_SESSION_BUS_ADDRESS": "disabled:",
            "FAKE_TIMEOUT": state.get("timeout", ""),
            "FAKE_NET_PID": NET_PID,
            "FAKE_NET_START": net_start,
            "FAKE_NET_NS": str(self.fake_ns if net_ns is None else net_ns),
        }
        script = entry or self.home / ("game-" + command)
        result = subprocess.run(
            [sys.executable, "-ISB", "-c", BOOT, str(samples), script, *args],
            check=False,
            cwd=cwd or self.home,
            env=env,
            capture_output=True,
            text=True,
            timeout=60,
        )
        self.calls = [json.loads(line) for line in log.read_text().splitlines()]
        self.actions = [call for call in self.calls if call[0] == "xdotool"]
        output = result.stdout + result.stderr
        self.assertNotIn("Traceback", output)
        self.assertNotIn(OTHER, output)
        self.assertEqual(result.returncode, status, output)
        return output

    def test_invalid_usage_never_probes_or_acts(self):
        for command, args, status in [
            ("focus", ["extra"], 3),
            ("front-check", ["extra"], 2),
            ("markers", [], 1),
            ("markers", ["0"], 1),
            ("markers", ["123", "extra"], 1),
            ("shot", [], 1),
            ("shot", [self.out, "extra"], 1),
            ("key", [], 2),
            ("click", [], 2),
        ]:
            with self.subTest(command=command, args=args):
                output = self.invoke(command, *args, status=status)
                self.assertNotIn("BLOCKED", output)
                self.assertFalse(self.calls)

    def test_refuses_visible_missing_malformed_or_copy2_screen(self):
        for content in [
            ":0 gamescope-0 5555\n",
            ":1 gamescope-0 5555\n",
            ":2 wayland-0 5555\n",
            ":2 gamescope-0 bad\n",
            ":2 gamescope-0\n",
        ]:
            self.screen_file.write_text(content)
            self.invoke("front-check", status=1)
            self.assertFalse(self.calls)
        self.screen_file.unlink()
        self.invoke("front-check", status=1)
        self.invoke("shot", self.out, status=1)
        self.assertFalse(self.calls)
        self.screen_file.write_text(f"{HIDDEN_DISPLAY} {HIDDEN_WAYLAND} {GAMESCOPE_PID}\n")
        self.screen_file.chmod(0o644)
        self.invoke("front-check", status=1)
        self.screen_file.chmod(0o600)
        (self.home / "setup").mkdir()
        gw2 = self.home / "setup/gw-second.env"
        # Missing gw-second.env while Copy 2 is active or status fails must fail closed.
        for state in [dict(copy2_service="active"), dict(copy2_service="error"), dict(copy2_proc="999")]:
            self.invoke("front-check", status=1, **state)
            self.assertNotIn("xprop", [c[0] for c in self.calls])
        # Partial, KEY=VALUE, and symlinked gw-second.env fail closed even when Copy 2 is stopped.
        for bad in [
            "",
            ":3\n",
            "DISPLAY=:2\nGAMESCOPE_WAYLAND_DISPLAY=gamescope-1\n",
            ":3 wayland-1\n",
        ]:
            gw2.write_text(bad)
            self.invoke("front-check", status=1)
            self.assertFalse(self.calls)
        gw2.unlink()
        gw2.symlink_to(self.screen_file)
        self.invoke("front-check", status=1)
        gw2.unlink()
        # Overlap with an active Copy 2 fails closed; stale valid env when Copy 2 is stopped is allowed.
        for overlap in [f"{HIDDEN_DISPLAY} gamescope-1\n", ":3 gamescope-0\n"]:
            gw2.write_text(overlap)
            self.invoke("front-check", status=1, copy2_service="active")
            self.assertNotIn("xprop", [c[0] for c in self.calls])
            self.invoke("front-check", status=1, copy2_proc="999")
            self.assertNotIn("xprop", [c[0] for c in self.calls])
            self.invoke("front-check", status=0, copy2_service="inactive")
        gw2.write_text(":3 gamescope-1\n")
        self.invoke("front-check", copy2_service="active")

    def test_approved_keys_only(self):
        for key, target in [("esc", "Escape"), ("enter", "Return"), ("space", "space")]:
            self.invoke("key", key)
            self.assertEqual(self.actions, [["xdotool", "key", target]])
        for args in [(), ("q",), ("esc", "space"), ("SPACE",), ("enter;exit",)]:
            self.invoke("key", *args, status=2)
            self.assertFalse(self.calls)

    def test_fixed_group_and_camera_actions_only(self):
        for action, events in [
            ("assign-one", ["ctrl+1"]),
            ("select-one", ["1"]),
            ("pan-west", ["--delay", "160", "Left"]),
            ("pan-south", ["--delay", "160", "Down"]),
            ("tree-up", ["--delay", "160", "Up"]),
        ]:
            self.invoke("key", action)
            self.assertEqual(self.actions, [["xdotool", "key", *events]])
            self.invoke("key", action, status=1, active=["16", "17"])
            self.assertFalse(self.actions)
            self.invoke("key", action, status=3, failure="xdotool")
            self.assertEqual(self.actions, [["xdotool", "key", *events]])
        for args in [
            ("1",),
            ("29:1",),
            ("ctrl+1",),
            ("select-two",),
            ("assign-one", "select-one"),
            ("105:1",),
            ("pan-west", "300"),
            ("pan-north",),
            ("tree-up", "2"),
        ]:
            self.invoke("key", *args, status=2)
            self.assertFalse(self.calls)

    def test_click_bounds_and_buttons_before_motion(self):
        for args in [
            (),
            ("1",),
            ("0", "1"),
            ("1", "0"),
            ("-1", "9"),
            ("10", "720"),
            ("1280", "1"),
            ("08", "1"),
            ("1e2", "1"),
            ("5", "4", "middle"),
            ("1", "1", "left", "right"),
            ("1", "1", ""),
            ("--hover",),
            ("--hover", "1"),
            ("--hover", "1", "1", "left"),
            ("--hover", "1", "720"),
            ("1", "1", "--hover"),
        ]:
            self.invoke("click", *args, status=2)
            self.assertFalse(self.calls)
        for x, y, button, code in [
            ("1", "1", [], "1"),
            ("2", "3", ["left"], "1"),
            ("1279", "719", ["right"], "3"),
            ("640", "360", ["zoom-in"], "4"),
            ("320", "270", ["zoom-out"], "5"),
        ]:
            self.invoke("click", x, y, *button)
            self.assertEqual(self.actions, [["xdotool", "mousemove", x, y], ["xdotool", "click", code]])

    def test_hover_does_not_order(self):
        move = [["xdotool", "mousemove", "21", "47"]]
        for state, status, actions in [
            ({}, 0, move),
            ({"active": ["0"]}, 1, []),
            ({"active": ["16", "16", "17"]}, 1, move),
            ({"failure": "xdotool"}, 3, move),
        ]:
            output = self.invoke("click", "--hover", "21", "47", status=status, **state)
            self.assertEqual(self.actions, actions)
            self.assertEqual("hovered 21 47" in output, status == 0)

    def test_ambiguous_or_changed_hidden_screen(self):
        self.invoke("front-check")
        for state in [
            dict(gs_pid=["9999"]),
            dict(gs_pid=["5555", "9999"]),
            dict(timeout="xprop"),
            dict(failure="WM_CLASS"),
            dict(active=["0"]),
            dict(active=[""]),
            dict(active=["16", "17"]),
            dict(identity=[f'WM_CLASS(STRING) = "{OTHER}", "{GAME}0"']),
            dict(identity=[f'WM_CLASS(STRING) = "{GAME}", "client"\n{OTHER}']),
        ]:
            with self.subTest(state=state):
                self.invoke("key", "space", status=1, **state)
                self.assertFalse(self.actions)
                self.invoke("click", "20", "12", status=1, **state)
                self.assertFalse(self.actions)

    def test_after_movement_never_click_on_uncertainty(self):
        for state in [
            dict(active=["16", "16", "17"]),
            dict(failure="xdotool"),
            dict(identity=[f'WM_CLASS(STRING) = "{GAME}", "client"', OTHER]),
        ]:
            failed_move = state.get("failure") == "xdotool"
            output = self.invoke("click", "1", "9", status=3 if failed_move else 1, **state)
            self.assertEqual("BLOCKED" in output, not failed_move)
            self.assertEqual(self.actions, [["xdotool", "mousemove", "1", "9"]])

    def test_input_error_is_not_a_focus_refusal(self):
        for command, args, failure, expected in [
            ("key", ["enter"], "xdotool", ["key"]),
            ("click", ["4", "2"], "1", ["mousemove", "click"]),
        ]:
            output = self.invoke(command, *args, status=3, failure=failure)
            self.assertNotIn("BLOCKED", output)
            self.assertIn("outcome unknown", output)
            self.assertEqual([action[1] for action in self.actions], expected)

    def test_missing_tools(self):
        for tool, cmd, args in [
            ("xprop", "click", ["7", "8"]),
            ("xwininfo", "focus", []),
            ("xdotool", "key", ["space"]),
        ]:
            path = self.bin / tool
            path.rename(self.home / tool)
            output = self.invoke(cmd, *args, status=3 if tool == "xdotool" else 1)
            self.assertEqual("BLOCKED" in output, tool != "xdotool")
            self.assertFalse(self.actions)
            (self.home / tool).rename(path)

    def test_recovery_never_uses_keys_or_clicks(self):
        self.invoke("focus")
        self.assertFalse(self.actions)
        self.invoke("focus", tree=TREE.replace(GAME, GAME + "0"), status=2)
        self.assertFalse(self.actions)
        self.invoke("focus", tree=TREE + "\n" + TREE.replace("0x10", "0x20"), status=1)
        self.assertFalse(self.actions)
        for state in [dict(identity=[OTHER]), dict(gs_pid=["9999"]), dict(failure="xprop")]:
            self.invoke("focus", status=1, **state)
            self.assertFalse(self.actions)
        self.invoke("focus", active=["32"], timeout="xdotool", status=1)
        self.assertFalse(self.actions)
        for state in [dict(failure="xdotool"), dict(active=["32", "32"])]:
            state.setdefault("active", ["32"])
            self.invoke("focus", status=1, **state)
            self.assertEqual(self.actions, [["xdotool", "windowactivate", "--sync", "0x10"]])

    def test_markers_resample_on_restart_and_refuse_bad_anchor(self):
        out = self.invoke(
            "markers", "123", samples=5, clients=[42, 42, 42, None, 43], active=["0", "16", "16", "16", "16"]
        )
        self.assertIn("game in front: no (game not active)", out)
        self.assertIn("game in front: yes", out)
        self.assertIn("UTC marker: game client exited (start #1)", out)
        self.assertIn("UTC marker: game client start #2", out)
        self.assertFalse(self.actions)
        # Missing isolated namespace, shared host net, wrong starttime, or corrupt anchor all refuse cleanly.
        for kwargs in [
            dict(net_ns=""),
            dict(net_ns="/proc/self/ns/net"),
            dict(net_start="999999"),
        ]:
            out = self.invoke("markers", "123", samples=1, status=1, **kwargs)
            self.assertIn("client markers unavailable", out)
            self.assertFalse(self.calls)
        self.net_file.write_bytes(b"\xff\xfe\n")
        out = self.invoke("markers", "123", samples=1, status=1)
        self.assertIn("client markers unavailable", out)
        self.assertFalse(self.calls)

    def test_marker_direct_pid_change_logs_exit_before_restart(self):
        out = self.invoke("markers", "123", samples=3, clients=[42, 43, 43])
        self.assertEqual(out.count("game client exited"), 1)
        self.assertLess(out.index("game client start #1"), out.index("game client exited (start #1)"))
        self.assertLess(out.index("game client exited (start #1)"), out.index("game client start #2"))
        self.assertEqual(out.count("game in front: yes"), 2)
        self.assertFalse(self.actions)

    def test_shot_from_sibling_worktree(self):
        worker = self.home / "worker"
        worker.mkdir()
        alias = self.home / "host-alias"
        alias.symlink_to(self.home)
        for entry, path in [
            ("../game-shot", "../play-evidence/P1/relative.png"),
            ("../game-shot", self.run_dir / "absolute.png"),
            (self.home / "game-shot", "../play-evidence/P1/mixed.png"),
            (alias / "game-shot", alias / "play-evidence/P1/ancestor.png"),
        ]:
            with self.subTest(entry=entry, path=path):
                result = self.invoke("shot", path, entry=entry, cwd=worker)
                self.assertEqual(result, str(path) + "\n")
                self.assertTrue((self.run_dir / Path(path).name).is_file())
                self.assertTrue((self.run_dir / (Path(path).stem + "-full.png")).is_file())

    def test_shot_publishes_two_private_files_once(self):
        self.assertEqual(self.invoke("shot", self.out), str(self.out) + "\n")
        self.assertEqual([c[0] for c in self.calls], ["systemctl", "pgrep", "xprop", "gamescopectl", "ffmpeg"])
        for path in [self.full, self.out]:
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        self.assertNotEqual(self.out.read_bytes(), self.full.read_bytes())
        self.invoke("shot", self.out, status=1)
        self.assertFalse(self.calls)

    def test_shot_rejects_paths_before_capture(self):
        alias = self.run_dir.with_name("alias")
        alias.symlink_to(self.run_dir)
        fixtures = self.run_dir.with_name("fixtures")
        fixtures.mkdir(mode=0o700)
        for path in [
            self.home / "out.png",
            self.run_dir / "bad.jpg",
            alias / "out.png",
            fixtures / "out.png",
            str(self.out) + "/",
            str(self.out) + "/.",
            self.run_dir / "../P1/out.png",
            self.run_dir / "bad%02d.png",
        ]:
            self.invoke("shot", path, status=1)
            self.assertFalse(self.calls)
        for path in [self.out, self.full]:
            path.symlink_to(self.home / "missing")
            self.invoke("shot", self.out, status=1)
            self.assertFalse(self.calls)
            path.unlink()
        self.run_dir.parent.chmod(0o777)
        self.invoke("shot", self.out, status=1)
        self.assertFalse(self.calls)
        self.run_dir.parent.chmod(0o700)
        self.run_dir.chmod(0o755)
        self.invoke("shot", self.out, status=1)
        self.assertFalse(self.calls)

    def test_shot_rejects_symlinked_evidence_root(self):
        root = self.run_dir.parent
        moved = root.rename(self.home / "elsewhere")
        root.symlink_to(moved)
        self.invoke("shot", self.out, status=1)
        self.assertFalse(self.calls)
        self.assertEqual(list((moved / "P1").iterdir()), [])

    def test_shot_never_publishes_failed_or_truncated_pair(self):
        for state in [
            dict(failure="ffmpeg"),
            dict(failure="gamescopectl"),
            dict(timeout="gamescopectl"),
            dict(timeout="ffmpeg"),
            dict(size=[720, 1280]),
            dict(linked="ffmpeg"),
            dict(linked="gamescopectl"),
            dict(gs_pid=["9999"]),
            dict(truncated=True),
        ]:
            self.invoke("shot", self.out, status=1, **state)
            self.assertEqual(list(self.run_dir.iterdir()), [])


load_tests = registered(RunnerTest)
