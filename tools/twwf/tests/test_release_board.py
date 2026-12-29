"""Synthetic receipt/board agreement, including legacy duplicate orders and emergency stop."""

import tempfile
import unittest
from pathlib import Path

from tools.runner import release_board as rb
from tools.twwf.tests import registered


class OrderBoard(unittest.TestCase):
    def setUp(self):
        home = tempfile.TemporaryDirectory()
        self.addCleanup(home.cleanup)
        self.root = Path(home.name)
        self.path = self.root / "DLL-HANDOFF.md"
        self.path.write_bytes(b"# Active\n" + rb.P["EDGE"] + b"\narchived\n")
        self.path.chmod(0o664)
        self.ticket = rb.Q["lease"]("1", "P333", "a" * 64, 0, "start")
        self.line = rb.line_for(self.ticket, 120, "b" * 64, ["120", "/x.zip", "c" * 64, "", ""])
        self.board = rb.P["Board"](self.root, "1", "P333")

    def add(self, message):
        rb.Posts(self.root).append(message)
        return self.path.read_bytes()

    def test_append_exact_then_no_retraction(self):
        raw = self.add(self.line)
        rb.consume(self.board, raw, 121, self.line)
        self.assertEqual(self.path.stat().st_mode & 0o777, 0o664)
        self.assertEqual(rb.Posts(self.root).archive, b"\narchived\n")
        for content in [
            self.line.replace(b"Prep1", b"lead"),
            self.line.replace(b"Tester1", b"Tester2"),
            self.line.replace(b"b" * 64, b"c" * 64),
            self.line,
        ]:
            with self.assertRaises(ValueError):
                rb.consume(self.board, raw.replace(self.line, content), 119 if content == self.line else 121, self.line)
        for start in (119, 345):
            with self.assertRaises(ValueError):
                rb.consume(self.board, raw, start, self.line)
        second = self.add(self.line.replace(b"P333", b"P333a"))
        rb.consume(self.board, second, 121, self.line)
        with self.assertRaises(ValueError):
            rb.consume(self.board, raw, 121, self.line)
        stop = "- 1970-01-01 00:03 UTC lead → Tester1/Prep1: [NOW] STOP P333 now".encode()
        with self.assertRaisesRegex(ValueError, "operator STOP"):
            rb.consume(self.board, self.add(stop), 121, self.line)

    def test_any_issuer_or_other_seat_already_spent(self):
        raw = self.add(self.line)
        for old in [
            self.line,
            self.line.replace(b"Prep1", b"lead"),
            self.line.replace(b"Tester1", b"Tester2"),
            self.line.replace(b"[NOW] GO", b"go  "),
        ]:
            with self.subTest(old=old), self.assertRaises(ValueError):
                rb.consume(self.board, raw.replace(self.line, old + b"\n" + self.line), 121, self.line)

    def test_intervening_post_and_malformed_board(self):
        older = rb.Posts(self.root)
        self.add(self.line)
        with self.assertRaises(ValueError):
            older.append(self.line)
        self.path.write_bytes(rb.P["EDGE"] * 2)
        with self.assertRaises(ValueError):
            rb.Posts(self.root)


load_tests = registered(OrderBoard)
