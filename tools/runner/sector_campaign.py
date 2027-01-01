"""Render Copy 1's campaign guard in memory. No deployment or selectable loader mode."""

import re

from tools.engine.speccheck import CLIENT_HELD_GROUND_PIN_ORDER, STEP4_PIN_ORDER
from tools.runner.bridge_guard import splice
from tools.runner.guard_files import digest, require

SESSION = "1cb251d51a43e6056391b766918ab272a0702526b05f1d1dff5a86a481e8c349"
EXTENSION = "f0945a003ea47e48a75fdf1f479add8cabace91bd3391605bb43f743b2a21de6"
FIXTURE = "a3de7ade3277a06d381d187b56579e721d7a350f3ef357b70d9b451a82f57852"
ORDER = CLIENT_HELD_GROUND_PIN_ORDER
CLIENT = ORDER[len(STEP4_PIN_ORDER) :]
LABELS = ("client_host_spec", "client_bridge_spec", "held_ground", "held_ground_spec")


def session(original):
    """Expect one open observation per file, including the four client files."""
    require(digest(original) == SESSION)
    end = r"entry=[01]\ marker=[01]$"
    fields = r"\ ".join(f"{name}=[01]" for name in LABELS)
    return splice(original.decode(), [(end, rf"entry=[01]\ {fields}\ marker=[01]$")]).encode()


def extension(original):
    """Use one inventory for staging, observing and withdrawing, even after evidence loss."""
    require(digest(original) == EXTENSION)
    client = ", ".join(map(repr, CLIENT))
    labels = ", ".join(map(repr, LABELS))
    changes = [
        ('f"{MODULES}/carryover.spec", ENTRY)', f'f"{{MODULES}}/carryover.spec", ENTRY, {client})'),
        ('"entry", "marker"', f'"entry", {labels}, "marker"'),
        (r"\\step{step}-4294967295.log", r"\\client-step{step}-4294967295.log"),
    ]
    return splice(original.decode(), changes).encode()


def fixture(original):
    """Hash exactly the ordered payload the guard reads, not an arbitrary twelve lines."""
    require(digest(original) == FIXTURE)
    pattern = "".join(r"[0-9a-f]{64}  " + re.escape(path) + r"\n" for path in ORDER)
    return splice(original.decode(), [(r"([0-9a-f]{64}  [\w./-]+\n){8}", pattern)]).encode()
