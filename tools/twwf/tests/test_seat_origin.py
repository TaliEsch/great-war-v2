"""Job provenance, using a private synthetic command index and service process tree."""

import sqlite3
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from tools.runner import seat_origin as origin
from tools.twwf.tests import registered


class Attribution(unittest.TestCase):
    def setUp(self):
        home = tempfile.TemporaryDirectory()
        self.addCleanup(home.cleanup)
        self.root = Path(home.name)
        self.db = self.root / "index"
        self.conn = sqlite3.connect(self.db)
        self.addCleanup(self.conn.close)
        self.conn.executescript("""
        create table session_message(session_id,id,type);
        create table session_part(session_id,message_id,type,ordinal,time_created,data);
        insert into session_message values('ses_A','msg_test','assistant');
        insert into session_part values('ses_A','msg_test','tool',1,20000,
         '{"name":"shell","state":{"input":{"command":"dispatch"},"status":"running"}}');
        """)

    def test_exact_active_invocation_only(self):
        self.assertEqual(origin.origin(self.db, "ses_A", "dispatch", 21000), ("msg_test:1", 20000))
        for wrong in [
            ("ses_B", "dispatch", 21000),
            ("ses_A", "dispatch ", 21000),
            ("ses_A", "dispatch", 19999),
            ("ses_A", "dispatch", 50001),
        ]:
            with self.assertRaises(ValueError):
                origin.origin(self.db, *wrong)
        for sql in [
            "update session_message set type='user'",
            "update session_message set session_id='ses_B'",
            "update session_part set data=replace(data,'running','completed')",
            "insert into session_part select * from session_part",
        ]:
            self.conn.execute("create temp table if not exists original as select * from session_part")
            self.conn.execute("update session_message set type='assistant', session_id='ses_A'")
            self.conn.execute("delete from session_part")
            self.conn.execute("insert into session_part select * from original")
            self.conn.execute(sql)
            self.conn.commit()
            with self.assertRaises(ValueError):
                origin.origin(self.db, "ses_A", "dispatch", 21000)

    def test_issuer_must_remain_assigned_through_query(self):
        db = self.root / ".local/share/opencode/opencode.db"
        db.parent.mkdir(parents=True)
        self.db.rename(db)
        with (
            patch.object(origin.os, "environ", {"OPENCODE_SESSION_ID": "ses_A"}),
            patch.object(origin.time, "time_ns", return_value=21_000_000_000),
            patch.object(origin, "agent", return_value="ses_A") as assigned,
        ):
            self.assertEqual(origin.authenticate(self.root, "prep1", "dispatch"), ("ses_A", "msg_test:1", 20000))
            assigned.side_effect = ["ses_A", "ses_B"]
            with self.assertRaises(ValueError):
                origin.authenticate(self.root, "prep1", "dispatch")

    def test_exact_session_parent_and_output_file(self):
        node = self.root / "21"
        (node / "fd").mkdir(parents=True)
        (node / "exe").symlink_to("/usr/bin/bash")
        script = self.root / "game-session"
        output = self.root / "runner.log"
        for file, fd in ((script, "255"), (output, "1")):
            file.touch()
            (node / "fd" / fd).symlink_to(file)
        job = SimpleNamespace(seat="1", root=self.root, evidence=self.root)
        with (
            patch.object(origin.os, "getppid", return_value=21),
            patch.object(origin, "service", return_value=(18, "/tester")),
            patch.object(origin, "ancestry", return_value=(21, 401, "/tester")),
        ):
            self.assertEqual(origin.launcher(job, self.root), [21, 401, "/tester"])
            (node / "fd/1").unlink()
            (node / "fd/1").symlink_to(script)
            with self.assertRaises(ValueError):
                origin.launcher(job, self.root)
            (node / "fd/255").unlink()
            (node / "fd/255").symlink_to(output)
            with self.assertRaises(ValueError):
                origin.launcher(job, self.root)

    def test_exact_ancestry(self):
        group = "/user.slice/tester1-live.service"
        for pid in (10, 11, 12):
            d = self.root / str(pid)
            d.mkdir()
            (d / "stat").write_text(f"{pid} (operator) ) S {pid - 1} " + "0 " * 17 + "234\n")
            (d / "cgroup").write_text("0::" + group + "\n")
        self.assertEqual(origin.ancestry(self.root, 12, 10, group), (10, 234, group))
        (self.root / "11/cgroup").write_text("0::/user.slice/tester2-live.service\n")
        with self.assertRaises(ValueError):
            origin.ancestry(self.root, 12, 10, group)


load_tests = registered(Attribution)
