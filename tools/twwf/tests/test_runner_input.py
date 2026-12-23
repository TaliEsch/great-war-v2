"""Hermetic runner commands. No session inheritance, real process probes or input."""

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

RUNNER = Path(__file__).resolve().parents[2] / "runner"
GAME = "steam_app_2109370"
OTHER = "private-canary"
TREE = f'  0x10 "The Great War: {OTHER}": ("client" "{GAME}") 1280x720+0+0'
TOOLS = ("gdbus", "xprop", "xwininfo", "pgrep", "xdotool", "ydotool", "claude-screenshot", "ffmpeg")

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
        if str(bin_dir / exe) not in allowed:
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

if name == 'gdbus':
    assert args[-2:] == ['org.gnome.Shell', 'OverviewActive'] or args[-1] == '<false>'
    if args[-1] == '<false>':
        assert args[-4].endswith('.Set')
        print(answer('close', '()'))
    else:
        assert args[-3].endswith('.Get')
        print(answer('overview', '(<false>,)'))
elif name == 'xprop':
    if args == ['-root', '_NET_ACTIVE_WINDOW']:
        print('_NET_ACTIVE_WINDOW(WINDOW): window id #', answer('active', '0x10'))
    else:
        assert args[0] == '-id' and args[2:] == ['WM_CLASS']
        print(answer('identity', 'WM_CLASS(STRING) = "client", "steam_app_2109370"'))
elif name == 'xwininfo':
    assert args == ['-root', '-tree']
    print(state['tree'])
elif name == 'pgrep':
    assert args == ['--ns', str(os.getppid()), '--nslist', 'net', '-u', str(os.getuid()), '-f', r'[C]lientG64\.exe ']
    pid = answer('clients', None)
    if not pid:
        sys.exit(1)
    print(pid)
elif name in ('ffmpeg', 'claude-screenshot'):
    path = Path(args[-1])
    assert path.parent.parent == base / 'play-evidence/P1'
    assert not path.exists() and os.umask(0o077) == 0o077
    if name == 'ffmpeg':
        assert args[0:5] == ['-nostdin', '-loglevel', 'error', '-n', '-i']
        assert args[6:-1] == ['-vf', 'scale=1280:720:flags=area'] and Path(args[5]).is_file()
        size = state.get('size', [1280, 720])
    else:
        size = [1920, 1080]
    if state.get('linked') == name:
        path.symlink_to(base / 'state')
    else:
        path.write_bytes(b'\x89PNG\r\n\x1a\n\0\0\0\rIHDR' + struct.pack('>II', *size))
elif name == 'ydotool':
    assert os.environ['YDOTOOL_SOCKET'] == f'/run/user/{os.getuid()}/.ydotool_socket'
elif name != 'xdotool':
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
        self.run_dir = self.home / "play-evidence/P1"
        self.run_dir.mkdir(parents=True, mode=0o700)
        self.run_dir.parent.chmod(0o700)
        self.out = self.run_dir / "A.png"
        self.full = self.run_dir / "A-full.png"

    def invoke(self, command, *args, status=0, samples=0, cwd=None, entry=None, **state):
        state.setdefault("tree", TREE)
        (self.home / "state").write_text(json.dumps(state))
        log = self.home / "calls"
        log.write_text("")
        env = {
            "PATH": str(self.bin),
            "HOME": str(self.home),
            "DISPLAY": "invalid:",
            "XDG_RUNTIME_DIR": str(self.home),
            "DBUS_SESSION_BUS_ADDRESS": "disabled:",
            "FAKE_TIMEOUT": state.get("timeout", ""),
        }
        script = entry or self.home / ("game-" + command)
        result = subprocess.run(
            [sys.executable, "-ISB", "-c", BOOT, str(samples), script, *args],
            check=False,
            cwd=cwd or self.home,
            env=env,
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.calls = [json.loads(line) for line in log.read_text().splitlines()]
        self.actions = [call for call in self.calls if call[0] in ("ydotool", "xdotool") or call[-1] == "<false>"]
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

    def test_approved_keys_only(self):
        for key, code in [("esc", 1), ("enter", 28), ("space", 57)]:
            self.invoke("key", key)
            self.assertEqual(self.actions, [["ydotool", "key", f"{code}:1", f"{code}:0"]])
        for args in [(), ("q",), ("esc", "space"), ("SPACE",), ("enter;exit",)]:
            self.invoke("key", *args, status=2)
            self.assertFalse(self.calls)

    def test_fixed_group_and_camera_actions_only(self):
        for action, events in [
            ("assign-one", ["29:1", "2:1", "2:0", "29:0"]),
            ("select-one", ["2:1", "2:0"]),
            ("pan-west", ["-d", "160", "105:1", "105:0"]),
            ("pan-south", ["-d", "160", "108:1", "108:0"]),
            ("tree-up", ["-d", "160", "103:1", "103:0"]),
        ]:
            self.invoke("key", action)
            self.assertEqual(self.actions, [["ydotool", "key", *events]])
            self.invoke("key", action, status=1, active=["0x10", "0x11"])
            self.assertFalse(self.actions)
            self.invoke("key", action, status=3, failure="ydotool")
            self.assertEqual(self.actions, [["ydotool", "key", *events]])
        for args in [
            ("1",),
            ("29:1",),
            ("ctrl+1",),
            ("select-two",),
            ("assign-one", "select-one"),
            ("105:1",),
            ("pan-west", "300"),
            ("108:1",),
            ("pan-south", "300"),
            ("pan-north",),
            ("tree-up", "2"),
            ("103:1",),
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
            ("1", "1", [], "0xC0"),
            ("2", "3", ["left"], "0xC0"),
            ("1279", "719", ["right"], "0xC1"),
        ]:
            self.invoke("click", x, y, *button)
            self.assertEqual(
                self.actions, [["ydotool", "mousemove", "-a", "-x", x, "-y", y], ["ydotool", "click", code]]
            )

    def test_hover_does_not_order(self):
        move = [["ydotool", "mousemove", "-a", "-x", "21", "-y", "47"]]
        for state, status, actions in [
            ({}, 0, move),
            ({"active": ["0x0"]}, 1, []),
            ({"active": ["0x10", "0x10", "0x11"]}, 1, move),
            ({"failure": "ydotool"}, 3, move),
        ]:
            output = self.invoke("click", "--hover", "21", "47", status=status, **state)
            self.assertEqual(self.actions, actions)
            self.assertEqual("hovered 21 47" in output, status == 0)

    def test_ambiguous_or_changed_desktop(self):
        self.invoke("front-check")
        self.invoke("front-check", status=1, overview=["(<true>,)"])
        for state in [
            dict(overview=[reply])
            for reply in ("", "false", "(<true>,)", "(<false>,)\n(<true>,)", "(<false>,)\n(<false>,)")
        ] + [
            dict(timeout="gdbus"),
            dict(failure="gdbus"),
            dict(failure="WM_CLASS"),
            dict(active=["0x0"]),
            dict(active=["0x10\n0x11"]),
            dict(active=["0x10", "0x11"]),
            dict(overview=["(<false>,)", "(<true>,)"]),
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
            dict(overview=["(<false>,)"] * 2 + ["(<true>,)"]),
            dict(active=["0x10", "0x10", "0x11"]),
            dict(failure="ydotool"),
            dict(identity=[f'WM_CLASS(STRING) = "{GAME}", "client"', OTHER]),
        ]:
            failed_move = state.get("failure") == "ydotool"
            output = self.invoke("click", "1", "9", status=3 if failed_move else 1, **state)
            self.assertEqual("BLOCKED" in output, not failed_move)
            self.assertEqual(self.actions, [["ydotool", "mousemove", "-a", "-x", "1", "-y", "9"]])

    def test_input_error_is_not_a_focus_refusal(self):
        for command, args, failure, expected in [
            ("key", ["enter"], "ydotool", ["key"]),
            ("click", ["4", "2"], "0xC0", ["mousemove", "click"]),
        ]:
            output = self.invoke(command, *args, status=3, failure=failure)
            self.assertNotIn("BLOCKED", output)
            self.assertIn("outcome unknown", output)
            self.assertEqual([action[1] for action in self.actions], expected)

    def test_missing_tools(self):
        for tool, cmd, args in [
            ("gdbus", "key", ["esc"]),
            ("xprop", "click", ["7", "8"]),
            ("xwininfo", "focus", []),
            ("ydotool", "key", ["space"]),
        ]:
            path = self.bin / tool
            path.rename(self.home / tool)
            output = self.invoke(cmd, *args, status=3 if tool == "ydotool" else 1)
            self.assertEqual("BLOCKED" in output, tool != "ydotool")
            self.assertFalse(self.actions)
            (self.home / tool).rename(path)

    def test_recovery_never_uses_keys_or_clicks(self):
        self.invoke("focus")
        self.assertFalse(self.actions)
        self.invoke("focus", tree=TREE.replace(GAME, GAME + "0"), status=2)
        self.assertFalse(self.actions)
        self.invoke("focus", tree=TREE + "\n" + TREE.replace("0x10", "0x20"), status=1)
        self.assertFalse(self.actions)
        for state in [dict(identity=[OTHER]), dict(overview=["???"]), dict(failure="xprop")]:
            self.invoke("focus", status=1, **state)
            self.assertFalse(self.actions)
        for state in [dict(failure="<false>"), dict(close=["error"]), dict(overview=["(<true>,)", "(<true>,)"])]:
            state.setdefault("overview", ["(<true>,)"])
            self.invoke("focus", status=1, **state)
            self.assertEqual([call[0] for call in self.actions], ["gdbus"])
        self.invoke("focus", active=["0x20"], timeout="xdotool", status=1)
        self.assertFalse(self.actions)
        self.invoke("focus", overview=["(<true>,)"], active=["0x0"])
        self.assertEqual([call[0] for call in self.actions], ["gdbus", "xdotool"])
        for state in [dict(failure="xdotool"), dict(active=["0x20", "0x20"])]:
            state.setdefault("active", ["0x20"])
            self.invoke("focus", status=1, **state)
            self.assertEqual(self.actions, [["xdotool", "windowactivate", "--sync", "0x10"]])

    def test_markers_resample_on_restart_and_mask_overview(self):
        out = self.invoke("markers", "123", samples=5, clients=[42, 42, 42, None, 43], overview=["(<true>,)"])
        self.assertEqual(out.count("game in front: yes"), 2)
        self.assertIn("game in front: no (Activities overview open)", out)
        self.assertIn("UTC marker: game client exited (start #1)", out)
        self.assertIn("UTC marker: game client start #2", out)
        self.assertFalse(self.actions)

    def test_markers_refuse_unknown_network_before_pgrep(self):
        marker = self.home / "game-markers"
        source = marker.read_text()
        marker.unlink()
        marker.write_text(source.replace("/proc/{pid}/ns/net", "./missing/{pid}/net"))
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
        self.assertEqual([c[0] for c in self.calls], ["claude-screenshot", "ffmpeg"])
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

    def test_shot_never_publishes_failed_pair(self):
        for state in [
            dict(failure="ffmpeg"),
            dict(failure="claude-screenshot"),
            dict(timeout="claude-screenshot"),
            dict(timeout="ffmpeg"),
            dict(size=[720, 1280]),
            dict(linked="ffmpeg"),
            dict(linked="claude-screenshot"),
        ]:
            self.invoke("shot", self.out, status=1, **state)
            self.assertEqual(list(self.run_dir.iterdir()), [])
