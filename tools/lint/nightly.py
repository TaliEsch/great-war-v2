"""One serial, resumable queue for the report-only user timer (Linux)."""

import json
import os
import signal
import stat
import subprocess
import sys
import time
from contextlib import suppress
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from pathlib import Path
from tempfile import NamedTemporaryFile, TemporaryDirectory

from tools.twwf import thermal

LIMIT = 2 * 60 * 60
HOUR = 3
HOT = 85_000
LOCKS = ("game.lock", "editor-slot-1.lock", "editor-slot-2.lock")
GAME = r"[r]eaper SteamLaunch AppId=2109370|[C]lient(Launcher)?G64\.exe|[I]nstanceServerG64\.exe"
DAY = timedelta(days=1)


def held(root, table):
    """Observe flock device/inode records, never acquire even a shared lock."""
    watched = set()
    for name in LOCKS:
        try:
            info = (root / name).lstat()
        except FileNotFoundError:
            continue
        if not stat.S_ISREG(info.st_mode):
            return True
        watched.add((os.major(info.st_dev), os.minor(info.st_dev), info.st_ino))
    for line in table.read_text().splitlines():
        major, minor, inode = line.split()[-3].split(":")
        if (int(major, 16), int(minor, 16), int(inode)) in watched:
            return True
    return False


def game_active():
    return subprocess.run(["pgrep", "-f", GAME], stdout=subprocess.DEVNULL, timeout=2, check=False).returncode != 1


def blocked(root, table=Path("/proc/locks"), sensors=Path("/sys/class/hwmon")):
    """Return an empty reason only when every admission check clears."""
    try:
        root.stat()
        with suppress(FileNotFoundError):
            (root / ".game-run-active").lstat()
            return "game marker"
        if held(root, table) or game_active():
            return "game/editor"
        reading = int(thermal.sensor(sensors).read_text())
        if thermal.allowed(reading) and reading < HOT:
            return ""
        return "Tctl unsafe"
    except (OSError, ValueError, IndexError, subprocess.TimeoutExpired):
        return "monitor unavailable"


def save(path, data):
    """Atomically replace one report or cursor in a private directory."""
    with NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as stream:
        json.dump(data, stream, indent=2)
        stream.write("\n")
    Path(stream.name).replace(path)


def due(now):
    return now.date() if now.hour >= HOUR else now.date() - DAY


class Queue:
    """The cursor points to the oldest unfinished report, even across reboots."""

    def __init__(self, folder, now):
        self.folder = folder
        self.cursor = folder / "cursor.json"
        if not self.cursor.exists():
            save(self.cursor, {"next": str(due(now)), "base": None})
        state = json.loads(self.cursor.read_text())
        self.next_day = date.fromisoformat(state["next"])
        self.base = state["base"]
        self.last = self.next_day - DAY
        self.enqueue(now)

    def path(self, day):
        return self.folder / f"{day}.json"

    def enqueue(self, now):
        while self.last < due(now) or self.path(self.last + DAY).exists():
            self.last += DAY
            path = self.path(self.last)
            if not path.exists():
                save(path, {"night": str(self.last), "status": "queued", "active": 0})

    def finish(self, report):
        save(self.path(self.next_day), report)
        if report["status"] in ("complete", "no changes"):
            self.base = report["revision"]
        self.next_day += DAY
        save(self.cursor, {"next": str(self.next_day), "base": self.base})


@dataclass
class Job:
    queue: Queue
    report: dict
    scratch: Path
    repo: Path
    process: subprocess.Popen | None = None
    started: float | None = None

    def signal_group(self, signum):
        # The session leader stays unreaped until cleanup, pinning the group id.
        with suppress(ProcessLookupError):
            os.killpg(self.process.pid, signum)

    def pause(self):
        if self.started is not None:
            self.signal_group(signal.SIGSTOP)
            self.report["active"] += time.monotonic() - self.started
            self.started = None

    def resume(self):
        self.started = time.monotonic()
        if self.process is None:
            command = [
                sys.executable,
                "-B",
                "-E",
                "-s",
                "-m",
                "tools.lint.mutation",
                str(self.repo),
                str(self.scratch),
                self.queue.base or "",
            ]
            self.process = subprocess.Popen(command, start_new_session=True)
        else:
            self.signal_group(signal.SIGCONT)

    def close(self):
        if self.process is not None:
            self.signal_group(signal.SIGKILL)
            self.process.wait(timeout=5)

    def used(self):
        return self.report["active"] + (time.monotonic() - self.started if self.started is not None else 0)

    def checkpoint(self, status, reserve=0):
        data = dict(self.report, status=status, active=self.used(), reserve=reserve)
        save(self.queue.path(self.queue.next_day), data)

    def done(self):
        if self.process is None:
            return False
        return os.waitid(os.P_PID, self.process.pid, os.WEXITED | os.WNOHANG | os.WNOWAIT) is not None

    def monitor(self):
        """Use local dates for queueing but only monotonic deltas for the cap."""
        # Reserve one interval ahead on disk so a crash cannot reset the cap.
        checkpoint = self.used()
        waiting = None
        while True:
            if self.done():
                return "exited"
            if self.used() >= LIMIT:
                return "timeout"
            self.queue.enqueue(datetime.now())
            reason = blocked(self.repo.parent)
            if reason:
                self.pause()
                if waiting != reason:
                    self.checkpoint(f"waiting: {reason}")
                    waiting = reason
                time.sleep(2)
                continue
            left = LIMIT - self.used()
            if left <= 0:
                return "timeout"
            if self.started is None or self.used() >= checkpoint:
                checkpoint = self.used() + 5
                self.checkpoint("running", min(6, left))
            if self.started is None:
                self.resume()
                waiting = None
            time.sleep(min(0.5, left))

    def run(self):
        """Trust completion only after worker exit; retain progress on timeout."""
        try:
            outcome = self.monitor()
            self.report["active"] = min(LIMIT, self.used())
            self.started = None
        finally:
            self.close()
        progress = self.scratch / "progress.json"
        if progress.exists():
            self.report.update(json.loads(progress.read_text()))
        if outcome == "timeout" or self.report["status"] == "timeout":
            self.report["status"] = "timeout"
        elif self.process.returncode or self.report["status"] not in ("complete", "no changes"):
            self.report["status"] = "error"
            self.report.setdefault("error", f"worker exit {self.process.returncode}")


def drain(queue, repo):
    """Drain oldest first, including dates that arrive while busy."""
    while queue.next_day <= queue.last:
        report = json.loads(queue.path(queue.next_day).read_text())
        # A crash after writing a final report but before moving the cursor is idempotent.
        if report["status"] not in ("complete", "no changes", "error", "timeout"):
            report["active"] += report.pop("reserve", 0)
            report["base"] = queue.base
            try:
                with TemporaryDirectory() as scratch:
                    Job(queue, report, Path(scratch), repo).run()
            except (OSError, ValueError) as exc:
                report.update(status="error", error=str(exc)[:300])
        queue.finish(report)
        queue.enqueue(datetime.now())


def terminate(_signum, _frame):
    # Unwind Job.run and TemporaryDirectory even if the worker is stopped.
    raise SystemExit(143)


def main(folder, repo):
    signal.signal(signal.SIGTERM, terminate)
    drain(Queue(folder, datetime.now()), repo)


if __name__ == "__main__":
    main(Path(os.environ["STATE_DIRECTORY"]), Path(sys.argv[1]))
