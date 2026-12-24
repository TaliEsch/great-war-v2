"""Exercise the private session using real flock and only inert child commands."""

import fcntl
import hashlib
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

from tools.twwf.tests import registered

SOURCE = Path(__file__).resolve().parents[2] / "runner"
ENTRY = "real-game-run"


class Session(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.home = Path(scratch.name)
        self.root = self.home / "Tali/AI/GreatWar"
        self.root.mkdir(parents=True)
        (self.home / "setup").mkdir()
        self.zip = self.root / "V2-TEST-attacker-1-deadbeef1234.zip"
        self.zip.write_bytes(b"fake")
        (self.root / ".game-zip-sha256").write_text(hashlib.sha256(b"fake").hexdigest() + "\n")
        evidence = self.root / "play-evidence"
        evidence.mkdir(mode=0o700)
        self.run_dir = evidence / "P64b"
        self.run_dir.mkdir(mode=0o700)
        self.phase = self.run_dir / "phase.log"
        self.phase.touch(mode=0o600)
        self.log = self.run_dir / "runner.log"
        self.log.touch(mode=0o600)
        self.events = self.root / "events"
        self.events.touch()
        self.fake(
            "game-ready",
            """echo ready >>events
n=$(grep -c ready events)
[[ $# == 2 && $1 == --track ]] || exit 1
if (( n <= 3 )); then
    if (( n == 1 )); then [[ $2 == clear ]] || exit 1; else [[ $2 == 100 ]] || exit 1; fi
    echo "Tctl 0.000000100 92625"
    echo 100
else
    if (( n == 4 )); then [[ $2 == 100 ]] || exit 1; else [[ $2 == clear ]] || exit 1; fi
    if [[ $n == "${STOP_AT:-0}" ]]; then echo 'Tctl 3.0 95000'; exit 1; fi
    echo 'Tctl 3.0 70000'
    echo clear
fi
[[ $n != "${STOP_AT:-0}" ]]""",
        )
        self.fake(
            "game-logs",
            """[[ $1 == "$PWD/play-evidence/P64b" && $2 =~ ^[0-9]{19}$ ]] || exit 2
echo log-capture; [[ ${FAIL:-} != logs ]]""",
        )
        self.fake(
            "game-isolate",
            """[[ $1 == launch && $2 == "$PWD" ]] || exit 2
echo launch >>events
(umask 077 && printf ':2 gamescope-0 5555\\n' > "$PWD/.game-session-screen.tmp")
mv -f "$PWD/.game-session-screen.tmp" "$PWD/.game-session-screen"
touch "$PWD/isolated-ns"
ns_ino=$(stat -L -c %i "$PWD/isolated-ns")
sleep 30 &
anchor=$!
st=$(awk '{ sub(/.*\\) /, ""); print $20 }' "/proc/$anchor/stat")
(umask 077 && printf '%s %s %s\\n' "$anchor" "$st" "$ns_ino" > "$PWD/.game-session-net.tmp")
mv -f "$PWD/.game-session-net.tmp" "$PWD/.game-session-net"
trap 'kill -TERM "$anchor" 2>/dev/null || :; wait "$anchor" 2>/dev/null || :; exit 0' TERM
wait "$anchor" 2>/dev/null || :
sleep 30 &
wait "$!" 2>/dev/null || :""",
        )
        self.fake("game-markers", ":")
        self.fake("real-game-mod", 'echo "$1" >>events; [[ $1 != "${FAIL:-}" ]]')
        self.fake(
            "game-fixture",
            '[[ $1 != capture || ${TWWF_KEEP_MANUAL:-} == 1 ]] || exit 2; echo "$1" >>events; [[ $1 != "${FAIL:-}" ]]',
        )
        self.fake(
            self.home / "setup/twwf-userdata-guard.sh",
            """echo "$1" >>events
if [[ $1 == register ]]; then [[ $# == 2 && $2 == DF-1916-05-19-32 ]] || exit 2; fi
for key in K X B L Q NOLOCK; do
  var=TWWF_GUARD_$key
  [[ ! -v $var ]] || exit 3
done
if [[ $1 == snapshot ]]; then touch "$TWWF_GUARD_S.ok"; fi
[[ $1 != "${FAIL:-}" ]]""",
        )
        # Preflight probes host net (session-pid); live/drain probes Copy 1's
        # actual owned anchor PID from .game-session-net. Any other scope leaks.
        scope = """expected_ns=$(cat session-pid)
if [[ -f .game-session-net ]]; then read -r expected_ns _ < .game-session-net; fi
if [[ $1 != --ns || $2 != "$expected_ns" || $3 != --nslist ||
        $4 != net || $5 != -u || $6 != "$UID" || $7 != -f || $# != 8 ]]; then
  if [[ ${0##*/} == pkill ]]; then touch other-killed; else echo 442; fi
  exit 0
fi
"""
        self.fake(
            "pgrep",
            scope
            + """if [[ $(grep -c ready events) -ge 4 || -f cancelled ]]; then
  case ${DRAIN:-} in
    error) exit 2;;
    stuck) exit 0;;
    lingering) [[ -f gone ]] && exit 1; exit 0;;
  esac
fi
if [[ $(grep -c ready events) == 3 && ! -f seen ]]; then
  touch seen
  case ${REQUEST:-} in
    stop) echo '11:39:42.105 248971.31 STOP unchanged notice' >>play-evidence/P64b/phase.log
          echo 'no more actions' >>play-evidence/P64b/phase.log; touch cancelled;;
    truncate) : >play-evidence/P64b/phase.log;;
    swap) mv play-evidence/P64b/phase.log old; touch play-evidence/P64b/phase.log;;
    disconnect) rm play-evidence/P64b/phase.log;;
    lose_net) rm -f .game-session-net;;
    hijack_net) cp sibling-net .game-session-net && chmod 600 .game-session-net;;
  esac
  exit 0
fi
exit 1""",
        )
        self.fake(
            "pkill",
            "sig=$1; shift\n" + scope + 'echo "$sig" >>events; if [[ $sig == -KILL ]]; then touch gone; fi',
        )
        self.prepare((SOURCE / "game-session").read_text())

    def prepare(self, session):
        for name, template in [(ENTRY, (SOURCE / ENTRY).read_text()), ("game-session", session)]:
            script = template.replace("PATH=/usr/bin:/bin", 'PATH="$PWD:/usr/bin:/bin"')
            script = (
                script.replace("/proc/$np/ns/net", "$D/isolated-ns")
                .replace(" < 65 ", " < 1 ")
                .replace(" >= 65 ", " >= 1 ")
                .replace(" - stop < 180 ", " - stop < 5 ")
                .replace(" < 15 ", " < 1 ")
                .replace(" >= 25 ", " >= 2 ")
                .replace(" + 25))", " + 2))")
            )
            if "/usr/games/" in script or "/home/" in script or "/usr/bin/pkill" in script:
                self.fail("unexpected live command")
            if name == "game-session":
                script = 'echo "$$" >session-pid\n' + script
            self.fake(name, script)

    def fake(self, name, body):
        path = self.root / name
        path.write_text("#!/bin/bash\n" + body + "\n")
        path.chmod(0o700)

    def play(self, *, entry=ENTRY, mode="--capture-fixture", minutes="2", **settings):
        fixture = [mode, "DF-1916-05-19-32"] if mode else []
        if minutes is not None:
            fixture.append(minutes)
        return self.invoke(fixture, entry=entry, **settings)

    def invoke(self, fixture, *, entry=ENTRY, **settings):
        with self.log.open("w") as stream:
            result = subprocess.run(
                [entry if entry.startswith("../") else self.root / entry, "--mod", self.zip, *fixture],
                cwd=self.root,
                env={"HOME": str(self.home), **settings},
                timeout=60,
                stdout=stream,
                stderr=subprocess.PIPE,
                text=True,
                check=False,
            )
        self.assertFalse((self.root / "other-killed").exists())
        result.stdout = self.log.read_text()
        events = self.events.read_text().splitlines()
        return result, [event for event in events if event != "ready"]

    def test_order(self):
        result, events = self.play()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["snapshot", "install", "launch", "capture", "register", "remove", "restore", "check"])
        self.assertIn("restoration confirmed", result.stdout)
        self.assertIn("peak Tctl (mC): 92625", result.stdout)
        self.assertFalse((self.root / ".game-session-screen").exists())
        self.assertFalse((self.root / ".game-session-net").exists())

        self.assertLess(result.stdout.index("restoration confirmed"), result.stdout.index("log-capture"))

    def test_unknown_network_blocks_before_snapshot(self):
        script = self.root / "game-session"
        script.write_text(script.read_text().replace("/proc/$$/ns/net", "./absent"))
        result, events = self.play()
        self.assertEqual(result.returncode, 3)
        self.assertIn("REFUSED: process status unavailable", result.stdout)
        self.assertEqual(events, [])

    def test_preflight_refusals_are_distinct(self):
        for probe, reason in [
            ("printf '215\\n227\\n'", "process match 215 227"),
            ("echo unexpected; exit 1", "process status unavailable"),
            ("echo unexpected; exit 2", "process status unavailable"),
            ("echo unexpected", "process status unavailable"),
            ("exit 1", "readiness"),
        ]:
            with self.subTest(reason=reason):
                self.fake("pgrep", probe)
                result, events = self.play(STOP_AT="1")
                self.assertEqual(result.returncode, 3)
                self.assertEqual(result.stdout.splitlines()[-1], "REFUSED: " + reason)
                self.assertNotIn("unexpected", result.stdout)
                self.assertEqual(events, [])
        self.zip.write_bytes(b"changed")
        result, events = self.play()
        self.assertEqual(result.returncode, 3)
        self.assertEqual(result.stdout, "REFUSED: archive pin\n")
        self.assertEqual(events, [])

    def test_host_net_anchor_refused(self):
        # If the isolated net anchor points at the host network namespace, fail closed.
        script = self.root / "game-session"
        script.write_text(script.read_text().replace("$D/isolated-ns", "/proc/$$/ns/net"))
        result, events = self.play()
        self.assertEqual(result.returncode, 75)
        self.assertIn("BLOCKED: game closure unconfirmed", result.stdout)
        self.assertNotIn("capture", events)
        self.assertNotIn("restore", events)

    def assert_blocked_unrestored(self, result, events):
        self.assertEqual(result.returncode, 75)
        self.assertIn("BLOCKED: game closure unconfirmed", result.stdout)
        self.assertNotIn("restore", events)
        self.assertNotIn("remove", events)
        self.assertTrue((self.root / ".game-run-active").is_file())

    def test_lost_net_anchor_while_active_blocks_restore(self):
        result, events = self.play(REQUEST="lose_net")
        self.assert_blocked_unrestored(result, events)

    def test_replaced_sibling_net_anchor_not_signaled(self):
        # Spawn a real disposable sibling outside game-session; replacing .game-session-net
        # with it must fail closed without ever signaling the sibling or restoring saves.
        sibling = subprocess.Popen(["sleep", "30"])
        try:
            st = Path(f"/proc/{sibling.pid}/stat").read_text().rsplit(")", 1)[1].split()[19]
            ns_file = self.root / "isolated-ns"
            ns_file.touch()
            (self.root / "sibling-net").write_text(f"{sibling.pid} {st} {ns_file.stat().st_ino}\n")
            result, events = self.play(REQUEST="hijack_net")
            self.assert_blocked_unrestored(result, events)
            self.assertIsNone(sibling.poll())
        finally:
            sibling.terminate()
            sibling.wait(timeout=5)

    def test_stale_isolation_markers_block_launch(self):
        for name in (".game-session-screen", ".game-session-net", ".game-session-steam.sock"):
            marker = self.root / name
            marker.touch(mode=0o600)
            result, events = self.play()
            self.assertEqual(result.returncode, 75)
            self.assertEqual(events, [])
            marker.unlink()

    def test_evidence_failure_cannot_skip_cleanup(self):
        result, events = self.play(FAIL="logs")
        self.assertEqual(result.returncode, 75)
        self.assertEqual(events[-3:], ["remove", "restore", "check"])
        self.assertIn("FAILED: incomplete engine log evidence", result.stdout)
        self.assertFalse((self.root / ".game-run-active").exists())

    def test_operator_stop_drains_before_cleanup(self):
        # Bash SECONDS ticks at a wall-clock boundary. Even one pgrep can use
        # up the compressed one-second grace period. Step only this fake drain.
        path = self.root / "game-session"
        before, start, tail = path.read_text().partition("drain() {\n")
        body, end, after = tail.partition("\n}")
        self.assertIn("SECONDS - stop < 1 ", body)
        self.assertEqual(body.count("sleep 1 || :"), 1)
        clocked = body.replace("SECONDS", "tick").replace("sleep 1 || :", "tick=$((tick + 1))")
        path.write_text(before + start + "    local tick=0\n" + clocked + end + after)
        result, events = self.play(REQUEST="stop", DRAIN="lingering")
        self.assertEqual(result.returncode, 75, result.stderr)
        self.assertIn("operator STOP", result.stdout)
        self.assertIn("log-capture", result.stdout)
        self.assertIn("guard: client drain confirmed", result.stdout)
        self.assertNotIn("game ended: closed", result.stdout)
        self.assertNotIn("capture", events)
        self.assertIn("-TERM", events)
        self.assertIn("-KILL", events)
        self.assertEqual(events[3:-3], ["-TERM", "-KILL"])
        self.assertEqual(events[-3:], ["remove", "restore", "check"])
        self.assertNotIn("game stopped: time limit", result.stdout)

    def test_spike_during_stop_drain(self):
        # Longer than the whole simulated drain. Escalation cannot be the grace timeout.
        path = self.root / "game-session"
        path.write_text(path.read_text().replace("SECONDS - stop < 1 ", "SECONDS - stop < 15 "))
        self.fake(
            "game-markers",
            """sleep 6 & child=$!
trap 'kill "$child"; wait "$child"; test -f gone && echo marker-closed; exit 0' TERM
wait "$child"
""",
        )
        result, events = self.play(REQUEST="stop", STOP_AT="4", DRAIN="lingering")
        self.assertIn("marker-closed", result.stdout)
        self.assertEqual(result.returncode, 75, result.stderr)
        self.assertIn("operator STOP", result.stdout)
        self.assertIn("log-capture", result.stdout)
        self.assertIn("peak Tctl (mC): 95000", result.stdout)
        self.assertIn("-KILL", events)
        self.assertEqual(events[-3:], ["remove", "restore", "check"])

    def test_stop_cannot_bypass_closure(self):
        result, events = self.play(REQUEST="stop", DRAIN="stuck")
        self.assertEqual(result.returncode, 75, result.stderr)
        self.assertIn("operator STOP", result.stdout)
        self.assertIn("BLOCKED: game closure unconfirmed", result.stdout)
        self.assertNotIn("log-capture", result.stdout)
        self.assertNotIn("restore", events)
        self.assertNotIn("remove", events)

    def recovery_case(self):
        self.run_dir = self.run_dir.rename(self.run_dir.with_name("P77c"))
        self.log = self.run_dir / "recovery.log"
        self.log.touch(mode=0o600)
        self.phase = self.run_dir / "phase.log"
        self.phase.write_text("STOP")
        self.zip = self.root / "twwf-extended/work/TEST-y_9iqa59/V2-TEST-approach-7a5117da591f.zip"
        self.zip.parent.mkdir(parents=True)
        prefix = self.home / ".steam/debian-installation/steamapps/compatdata/2109370/pfx/drive_c/users/steamuser"
        installed = prefix / "Documents/Petroglyph/TheGreatWar/Mods/V2_TEST"
        installed.mkdir(parents=True)
        file = installed / "test"
        file.write_bytes(b"fixture")
        with zipfile.ZipFile(self.zip, "w") as archive:
            archive.writestr("SHA256SUMS", f"{hashlib.sha256(file.read_bytes()).hexdigest()}  V2_TEST/test\n")
        (self.root / ".game-session-snapshot").mkdir()
        for name in [".game-run-active", ".game-session-snapshot.ok", ".real-game-mod.json"]:
            (self.root / name).touch(mode=0o600)
        (self.root / ".game-zip-sha256").write_text(hashlib.sha256(self.zip.read_bytes()).hexdigest() + "\n")
        return installed

    def test_interrupted_drain(self):
        # Even an intact retained transaction can't re-enter the retired cleanup.
        installed = self.recovery_case()
        result, events = self.play(mode="", minutes="--recover-P77c")
        self.assertEqual(result.returncode, 2, result.stderr + result.stdout)
        self.assertEqual(events, [])
        self.assertNotIn("log-capture", result.stdout)
        self.assertEqual((installed / "test").read_bytes(), b"fixture")
        self.assertTrue((self.root / ".game-run-active").exists())
        self.log = self.run_dir / "runner.log"
        self.phase.write_text("")
        result, events = self.play(mode="")
        self.assertEqual(result.returncode, 75)
        self.assertEqual(events, [])

    def test_recovery_refusals(self):
        # Neither the old option with normal output nor the old output with
        # normal arguments is a second way into the runner.
        for name, minutes in [("runner.log", "--recover-P77c"), ("recovery.log", "2")]:
            with self.subTest(log=name, minutes=minutes):
                self.log = self.run_dir / name
                self.log.touch(mode=0o600)
                result, events = self.play(mode="", minutes=minutes)
                self.assertEqual(result.returncode, 2, result.stderr + result.stdout)
                self.assertEqual(events, [])
                self.assertFalse((self.root / ".game-run-active").exists())

    def test_residual_after_remove(self):
        # Guard the normal cleanup too: a successful exit from remove alone isn't proof.
        self.fake("real-game-mod", 'echo "$1" >>events; touch .real-game-mod.json')
        result, events = self.play(STOP_AT="2")
        self.assertEqual(result.returncode, 75)
        self.assertEqual(events, ["snapshot", "install", "remove", "restore", "check"])
        self.assertIn("BLOCKED: incomplete guarded cleanup", result.stdout)
        self.assertTrue((self.root / ".real-game-mod.json").is_file())
        self.assertTrue((self.root / ".game-run-active").is_file())

    def test_lost_phase_aborts(self):
        for fault in ["truncate", "swap", "disconnect"]:
            self.phase.write_text("client started")
            self.phase.chmod(0o600)
            result, events = self.play(REQUEST=fault)
            self.assertEqual(result.returncode, 75, result.stderr)
            self.assertIn("evidence lost", result.stdout)
            self.assertEqual(events[-3:], ["remove", "restore", "check"])
            (self.root / "seen").unlink()
            self.events.write_text("")

    def test_stop_before_snapshot(self):
        self.phase.write_text("STOP")
        self.assertEqual(self.play()[0].returncode, 75)
        self.phase.unlink()
        self.phase.symlink_to(self.events)
        self.assertEqual(self.play()[0].returncode, 75)
        self.phase.unlink()
        self.phase.touch(mode=0o600)
        self.run_dir.chmod(0o755)
        self.assertEqual(self.play()[0].returncode, 75)
        self.assertFalse(self.events.read_text())

    def test_no_operator_progress(self):
        # Simulate operator silence only after the first client sample.
        path = self.root / "game-session"
        path.write_text(path.read_text().replace("last=$SECONDS", "last=$SECONDS; progress=$((SECONDS - 225))"))
        result, events = self.play()
        self.assertEqual(result.returncode, 75, result.stderr)
        self.assertIn("operator progress expired", result.stdout)
        self.assertEqual(events[-3:], ["remove", "restore", "check"])

    def test_evidence_binding(self):
        self.log = self.run_dir / "stdout.log"
        self.assertEqual(self.play()[0].returncode, 2)
        self.assertFalse(self.events.read_text())

    def test_omitted_minutes(self):
        self.phase.write_text("STOPPED is not a command")
        result, _ = self.play(mode="", minutes=None)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("session limit: 15 min", result.stdout)

    def _reject_invalid_windows(self):
        for bad in [
            "34 ",
            "35 ",
            "035",
            "36 ",
            "39 ",
            "40 ",
            "040",
            "41 ",
            "45 ",
            "49",
            "050",
            "50 ",
            "51",
            "64",
            "065",
            "65 ",
            "66",
            "79",
            "080",
            "80 ",
            "81",
        ]:
            self.assertEqual(self.play(mode="", minutes=bad)[0].returncode, 2)
        for mode in ("--capture-fixture", "--save-fixture"):
            for minutes in ("50", "65", "80"):
                self.assertEqual(self.play(mode=mode, minutes=minutes)[0].returncode, 2)
        self.assertFalse(self.events.read_text())

    def test_spent_ai_window(self):
        self.zip = self.zip.rename(self.root / "V2-TEST-ai-2bbcfb12628c.zip")
        for name in ("P124b", "P126", "P126b"):
            self.run_dir = self.run_dir.rename(self.run_dir.with_name(name))
            self.log = self.run_dir / "runner.log"
            self.assertEqual(self.play(mode="", minutes="50")[0].returncode, 2)
        self.assertFalse(self.events.read_text())

    def test_spent_quote_window(self):
        self.zip = self.zip.rename(self.root / "V2-TEST-upkeep-7a6edc3ac42a.zip")
        for name in ("P126", "P126b", "P127", "P127b", "P127c"):
            self.run_dir = self.run_dir.rename(self.run_dir.with_name(name))
            self.log = self.run_dir / "runner.log"
            for minutes in ("50", "80"):
                self.assertEqual(self.play(mode="", minutes=minutes)[0].returncode, 2)
        self.assertFalse(self.events.read_text())

    def test_spent_upkeep_window(self):
        self.zip = self.zip.rename(self.root / "V2-TEST-upkeep-51fad65d9946.zip")
        for name in ("P127c", "P129"):
            self.run_dir = self.run_dir.rename(self.run_dir.with_name(name))
            self.log = self.run_dir / "runner.log"
            for minutes in ("50", "65", "80"):
                self.assertEqual(self.play(mode="", minutes=minutes)[0].returncode, 2)
        self.assertFalse(self.events.read_text())

    def test_spent_skirmish_window(self):
        self.zip = self.zip.rename(self.root / "V2-TEST-flank-bd7bbe70a9e4.zip")
        for name in ("P129", "P130", "P130b", "P130c"):
            self.run_dir = self.run_dir.rename(self.run_dir.with_name(name))
            self.log = self.run_dir / "runner.log"
            self.assertEqual(self.play(mode="", minutes="65")[0].returncode, 2)
        self.assertFalse(self.events.read_text())

    def test_single_skirmish_window(self):
        self.assertEqual(self.play(mode="", minutes="65")[0].returncode, 2)
        self.zip = self.zip.rename(self.root / "V2-TEST-flank-1234567890ab.zip")
        self.assertEqual(self.play(mode="", minutes="65")[0].returncode, 2)
        self.zip = self.zip.rename(self.root / "V2-TEST-flank-ac3764960244.zip")
        for expired in (
            "P121",
            "P123",
            "P123b",
            "P123c",
            "P123d",
            "P123e",
            "P124",
            "P124b",
            "P124c",
            "P126",
            "P126b",
            "P126c",
            "P127",
            "P127b",
            "P127c",
            "P127d",
            "P129",
            "P129b",
            "P130",
            "P130b",
            "P130d",
        ):
            self.run_dir = self.run_dir.rename(self.run_dir.with_name(expired))
            self.log = self.run_dir / "runner.log"
            for duration in ("035", "040", "50", "65", "80"):
                self.assertEqual(self.play(mode="", minutes=duration)[0].returncode, 2)
        self.run_dir = self.run_dir.rename(self.run_dir.with_name("P130c"))
        self.log = self.run_dir / "runner.log"
        self.fake("game-logs", '[[ $1 == "$PWD/play-evidence/P130c" ]]')
        correct = self.zip
        self.zip = self.zip.rename(self.root / "V2-TEST-flank-1234567890ab.zip")
        self.assertEqual(self.play(mode="", minutes="65")[0].returncode, 2)
        self.zip = self.zip.rename(correct)
        self.assertEqual(self.play(mode="", minutes="50")[0].returncode, 2)
        self.assertEqual(self.play(mode="", minutes="80")[0].returncode, 2)
        self._reject_invalid_windows()
        self.assertEqual(self.play(mode="", minutes="65")[0].returncode, 2)
        self.assertFalse(self.events.read_text())
        for minutes in ("1", "30"):
            result, events = self.play(mode="", minutes=minutes)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn(f"session limit: {minutes} min", result.stdout)
            self.assertEqual(events, ["snapshot", "install", "launch", "remove", "restore", "check"])
            self.events.write_text("")
            (self.root / "seen").unlink()

    def test_spent_commission_window(self):
        seal = self.root / "V2-TEST-commission-3ca4df8e6484.zip"
        self.zip = self.zip.rename(seal)
        for name in ("P122", "P122e", "P122f", "P122g", "P122i", "P122h"):
            self.run_dir = self.run_dir.rename(self.run_dir.with_name(name))
            self.log = self.run_dir / "runner.log"
            self.assertEqual(self.play(mode="", minutes="50")[0].returncode, 2)
        for leaf in ("commission-3571f4bf190e", "ai-3ca4df8e6484", "ground-1234567890ab"):
            self.zip = self.zip.rename(self.root / f"V2-TEST-{leaf}.zip")
            self.assertEqual(self.play(mode="", minutes="50")[0].returncode, 2)
        self.zip = self.zip.rename(seal)
        self._reject_invalid_windows()
        self.assertEqual(self.play(mode="", minutes="50")[0].returncode, 2)
        self.assertFalse(self.events.read_text())

    def test_bounded_return(self):
        for mode in ["--capture-fixture", "--save-fixture", ""]:
            self.assertEqual(self.play(mode=mode, minutes="46")[0].returncode, 2)
        self.zip = self.zip.rename(self.root / "V2-TEST-salvage-1234567890ab.zip")
        self.assertEqual(self.play(mode="", minutes="46")[0].returncode, 2)
        self.zip = self.zip.rename(self.root / "V2-TEST-salvage-d1bebe5d19f1.zip")
        self.assertEqual(self.play(mode="", minutes="46")[0].returncode, 2)
        for name in ["ground-1234567890ab", "dig-1234567890ab"]:
            self.zip = self.zip.rename(self.root / f"V2-TEST-{name}.zip")
            for mode in ["--capture-fixture", "--save-fixture"]:
                self.assertEqual(self.play(mode=mode, minutes="46")[0].returncode, 2)
            for bad in ["", "0", "031", "044", "045", "45 ", "46", "60"]:
                self.assertEqual(self.play(mode="", minutes=bad)[0].returncode, 2)
            self.assertFalse(self.events.read_text())
            result, events = self.play(mode="", minutes="45")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("session limit: 45 min", result.stdout)
            self.assertEqual(events, ["snapshot", "install", "launch", "remove", "restore", "check"])
            self.events.write_text("")
            (self.root / "seen").unlink()

    def test_failed_admission(self):
        result, events = self.play(STOP_AT="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(events, [])

    def test_abort_at_restart(self):
        result, events = self.play(STOP_AT="4")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("peak Tctl (mC): 95000", result.stdout)
        self.assertNotIn("capture", events)
        self.assertEqual(events[-3:], ["remove", "restore", "check"])

    def test_failed_cleanup(self):
        result, events = self.play(FAIL="restore", STOP_AT="2")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("launch", events)
        self.assertNotIn("restoration confirmed", result.stdout)
        self.assertTrue((self.root / ".game-run-active").exists())

    def test_no_launch_on_failed_verification(self):
        result, events = self.play(mode="--save-fixture", FAIL="verify")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(events, ["snapshot", "install", "verify", "remove", "restore", "check"])

    def test_failed_registration_does_not_sell_a_capture(self):
        result, events = self.play(FAIL="register")
        self.assertEqual(result.returncode, 6)
        self.assertEqual(events[-5:], ["capture", "register", "remove", "restore", "check"])
        self.assertNotIn("fixture capture:", result.stdout)

    def test_failed_capture_does_not_register(self):
        result, events = self.play(FAIL="capture")
        self.assertEqual(result.returncode, 6)
        self.assertEqual(events[-4:], ["capture", "remove", "restore", "check"])

    def test_relative_kept_load(self):
        overrides = {"TWWF_GUARD_" + k: "other" for k in ("K", "X", "B", "L", "Q", "NOLOCK")}
        result, events = self.play(entry="../GreatWar/real-game-run", mode="--save-fixture", **overrides)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["snapshot", "install", "verify", "launch", "remove", "restore", "check"])

    def test_no_bypass(self):
        with (self.root / "editor-slot-1.lock").open("w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.assertNotEqual(self.play()[0].returncode, 0)
        self.assertNotEqual(self.play(entry="game-session")[0].returncode, 0)
        for name in [".step0-active", ".game-run-active", ".real-game-mod.json", ".game-session-snapshot.ok"]:
            marker = self.root / name
            marker.touch()
            self.assertEqual(self.play()[0].returncode, 75)
            marker.unlink()
        self.zip.write_bytes(b"bad pin")
        self.assertEqual(self.play()[0].returncode, 3)
        self.assertFalse(self.events.read_text())

    def test_failed_snapshot_blocks_future_run(self):
        result, events = self.play(FAIL="snapshot")
        self.assertEqual(result.returncode, 75)
        self.assertEqual(events, ["snapshot"])
        self.assertTrue((self.root / ".game-run-active").is_file())
        self.assertEqual(self.play()[1], events)

    def test_abort_while_lingering(self):
        result, events = self.play(STOP_AT="4", DRAIN="lingering")
        self.assertNotIn("-TERM", events)
        self.assertEqual(result.returncode, 75)
        self.assertIn("-KILL", events)
        self.assertEqual(events[-3:], ["remove", "restore", "check"])

    def wait_ready_for_file(self, filename):
        ready_script = self.root / "game-ready"
        ready_script.write_text(
            ready_script.read_text().replace(
                '[[ $n != "${STOP_AT:-0}" ]]',
                f"if [[ $n == 3 ]]; then for _ in $(seq 1 80); do [[ -f {filename} ]] && break; sleep 0.05; done; fi\n"
                '[[ $n != "${STOP_AT:-0}" ]]',
            )
        )

    def fake_stuck_isolate(self, child_pid_file, *, with_net=False):
        net_setup = (
            'ns = pathlib.Path("isolated-ns"); ns.touch()\n'
            'anchor = subprocess.Popen(["sleep", "30"])\n'
            'st = pathlib.Path(f"/proc/{anchor.pid}/stat").read_text().rsplit(")", 1)[1].split()[19]\n'
            if with_net
            else ""
        )
        net_publish = 'pub(".game-session-net", f"{anchor.pid} {st} {ns.stat().st_ino}\\n")\n' if with_net else ""
        self.fake(
            "game-isolate",
            f"""exec python3 -c '
import os, pathlib, signal, subprocess, time
def pub(name, text):
    tmp = name + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        os.write(fd, text.encode())
    finally:
        os.close(fd)
    os.replace(tmp, name)
os.setpgrp()
{net_setup}signal.signal(signal.SIGTERM, signal.SIG_IGN)
orphan = subprocess.Popen(["sleep", "30"])
pathlib.Path("{child_pid_file}").write_text(str(orphan.pid))
pub(".game-session-screen", ":2 gamescope-0 5555\\n")
{net_publish}time.sleep(30)
'""",
        )
        self.wait_ready_for_file(".game-session-net" if with_net else ".game-session-screen")

    def test_early_abort_after_net_published_latches_and_kills_client(self):
        # If thermal/safety abort fires after link-inner writes .game-session-net but before
        # the main loop latches pinned_np, drain() must latch it first and kill the client.
        self.wait_ready_for_file(".game-session-net")
        result, events = self.play(STOP_AT="3", DRAIN="lingering")
        self.assertEqual(result.returncode, 75)
        self.assertIn("-KILL", events)
        self.assertIn("restoration confirmed", result.stdout)
        self.assertEqual(events[-3:], ["remove", "restore", "check"])
        self.assertFalse((self.root / ".game-session-net").exists())

    def test_stuck_isolate_requiring_sigkill_retains_markers_and_kills_group(self):
        # A launcher ignoring SIGTERM in its own process group must be SIGKILLed as a group
        # and fail closed, retaining all isolation/guard markers without restoring saves.
        child_pid_file = self.root / "orphan.pid"
        self.fake_stuck_isolate(child_pid_file, with_net=False)
        result, events = self.play(STOP_AT="3")
        self.assert_blocked_unrestored(result, events)
        self.assertTrue((self.root / ".game-session-screen").is_file())
        self.assertTrue(child_pid_file.is_file())
        child_pid = int(child_pid_file.read_text())
        self.assertFalse(Path(f"/proc/{child_pid}").exists())

    def test_stuck_isolate_on_normal_exit_retains_markers_and_skips_restore(self):
        # On normal client exit, a stuck game-isolate requiring SIGKILL must latch failure
        # across cleanup()'s second teardown_isolation() call and retain all markers.
        child_pid_file = self.root / "normal-orphan.pid"
        self.fake_stuck_isolate(child_pid_file, with_net=True)
        result, events = self.play()
        self.assert_blocked_unrestored(result, events)
        self.assertTrue((self.root / ".game-session-screen").is_file())
        self.assertTrue((self.root / ".game-session-net").is_file())
        self.assertTrue(child_pid_file.is_file())
        self.assertFalse(Path(f"/proc/{int(child_pid_file.read_text())}").exists())

    def test_unconfirmed_exit(self):
        for reason in ["error", "stuck"]:
            result, events = self.play(STOP_AT="4", DRAIN=reason)
            self.assertEqual(result.returncode, 75)
            self.assertIn("BLOCKED: game closure unconfirmed", result.stdout)
            self.assertNotIn("log-capture", result.stdout)
            self.assertTrue((self.root / ".game-run-active").is_file())
            self.assertTrue((self.root / ".game-session-screen").is_file())
            self.assertTrue((self.root / ".game-session-net").is_file())
            self.assertNotIn("remove", events)
            self.assertNotIn("restore", events)
            for marker in [
                ".game-run-active",
                ".game-session-snapshot.ok",
                ".game-session-screen",
                ".game-session-net",
                "seen",
            ]:
                (self.root / marker).unlink()
            self.events.write_text("")


load_tests = registered(Session)
