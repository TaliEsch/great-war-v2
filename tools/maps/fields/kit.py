"""Seal a re-verified single field for an internal test, not distribution."""

import re
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

from tools.maps.mapio import require
from tools.twwf.package import archive_check, checksums, digest, git
from tools.twwf.package import payload as mod_payload

from .deploy import WAIST
from .tile import CARDS, briefing

FIELD_FILES = 18


# Keyed by stage name: (stem, deployment-only flag, SHA256SUMS digest).
# A stage that can be built is NOT automatically a kit.
APPROVED: dict[str, tuple[str, bool, str]] = {
    "belleau-setup": (WAIST, True, "53b17d32d4c9ed3f9f21c11071d7edb981d6e98c9bd71eb623b289db5cae4d57"),
}
GUIDE = "docs/WOOD-TRIAL.md"


def guide(template, stem, sparse):
    require(stem in CARDS and type(sparse) is bool, "unknown field variant")
    place, label, _ = CARDS[stem]["caption"]
    title, desc = briefing(stem, sparse=sparse)
    if sparse:
        scope = (
            "**Setup only.** Any green woodland patches are paint, not a test of concealment or "
            "vehicle restrictions. Do not use this control for a woodland balance verdict."
        )
    else:
        scope = (
            "Test woodland behaviour separately. At each marked stand, compare entry by infantry "
            "and vehicles. Check sight from outside, inside, across a clear gap and into a second stand. "
            "Paint alone is not evidence of concealment or a blocked route."
        )
        scope += CARDS[stem]["scope"]
    return template.format(
        place=place,
        tile="Setup only / No forest cover" if sparse else label,
        title=title,
        description=desc,
        scope=scope,
        checks=CARDS[stem]["checks"],
    )


def authorize(name, record, checks):
    require(re.fullmatch("[a-z][a-z0-9-]*", name) and name in APPROVED, "no reviewed field kit")
    stem, sparse, pin = APPROVED[name]
    require(stem == record.stem and sparse is record.sparse and digest(checks) == pin, "field kit drift")


@dataclass(frozen=True, slots=True)
class ArchiveTarget:
    out: Path
    rev: str
    validate: Callable


def seal(name, record, files, checks, *args, **kwargs):
    target = ArchiveTarget(*args, **kwargs)
    authorize(name, record, checks)
    payload = mod_payload(files)
    require(len(payload) == FIELD_FILES and checksums(payload) == checks, "not the exact field")
    template = git("show", target.rev + ":" + GUIDE).decode("utf-8")
    payload["INSTALL.md"] = guide(template, record.stem, record.sparse).encode("utf-8")
    payload["REVISION.txt"] = (target.rev + "\n").encode("ascii")
    payload["SHA256SUMS"] = checksums(payload)
    basename = f"V2-{name}-private-{target.rev[:12]}.zip"
    archive_check(payload, target.out, basename, target.validate)
    return basename
