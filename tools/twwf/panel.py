"""Private TEST evidence: one inspected game-only PNG → one filtered JSON line."""

import argparse
import hashlib
import json
import os
import re
import stat
import sys
import zlib

import numpy as np
from PIL import Image

from tools.maps.mapio import ROOT, private
from tools.maps.screen import crop

from .validation import SEATS, require, unique

EVIDENCE = ROOT.parent / "play-evidence"
# Channel cutoffs for the calibrated 1280x720 HUD.
PAPER, FLAG, CREST, QUOTE, SCORE = 100, 110, 150, 160, 165
FIELDS = {
    "map": ("owner19", "owner32", "gold", "campaign_supply", "will_allied", "will_central", "date"),
    "pending": ("origin", "target", "available"),
    "deployment": ("leaf", "region", "count", "age", "instance", "turn", "year", "month_raw", "local_a", "local_b"),
}
# SHA-256 prefixes of individual binary glyph masks, not strings of balances.
# Multiple forms reflect subpixel placement. Missing or touching glyphs reject the field.
WILL = {
    "a380d1cfe7876f99": "5",
    "ce2d6bf1e4aa046f": "8",
    "eba75ca91eb3540b": "0",
    "44dcbf172c9115f8": "5",
    "19262cc63f03583d": "8",
    "9b12c135596883f1": "0",
    "0e68c5bf8e1d0d2f": "7",
    "7472e0e439b0524f": "9",
    "1396e61c747e9472": "1",
    "1ca0f4c96357033b": "4",
}
BALANCE = {
    "ddd74529b7b885b2": "6",
    "2ba956f2a7118e84": ",",
    "9028a69f34bfbc11": ",",
    "424ff6c3cd4779f8": "0",
    "2ca658b526e49c73": "0",
    "50a4e4a48d0dc77f": "2",
    "11b8689f59bbc71a": "5",
    "e1bf53792dadaf20": "9",
    "3c196145734dbd87": "8",
    "c53baf95b7d22975": "5",
    "02cd9c8853b49428": "1",
    "56e829832044f97e": "9",
    "689fe13df28c496d": "7",
    "b4e8f44e009f7428": "4",
    "cb5b071948b245ec": "8",
    "d4da8434ccff6ba8": "5",
}


def fingerprint(mask):
    """Match exact thresholded shapes only; no nearest digit or confidence fallback."""
    return hashlib.sha256(mask.tobytes()).hexdigest()[:16]


def digits(mask, alphabet, pattern):
    """Read runs of ink separated by blank columns, including any thousands comma."""
    edges = np.flatnonzero(np.diff(np.pad(mask.any(axis=0), 1)))
    text = "".join(alphabet.get(fingerprint(mask[:, left:right]), "?") for left, right in edges.reshape(-1, 2))
    if re.fullmatch(pattern, text):
        return int(text.replace(",", ""))
    return None


def templates(rgb, phase):
    """Only inspect fixed HUD strips for the named phase at the calibrated resolution."""
    if rgb.shape != (720, 1280, 3):
        return {}
    if phase == "pending":
        if fingerprint(crop(rgb, (596, 490, 765, 518))[:, :, 1] > PAPER) == "eb26048a1ce4fe49":
            order = {"origin": 19, "target": 32}  # exact Verdun » Thionville heading
            if fingerprint(crop(rgb, (621, 562, 661, 579))[:, :, 1] > QUOTE) == "5e80d693083a23a9":
                order["available"] = 1500  # separate Total available Supply token
            return order
        return {}
    if phase != "map" or fingerprint(crop(rgb, (601, 1, 678, 27))[:, :, 0] > CREST) != "3d83fe8077b07bf8":
        return {}
    date = fingerprint(crop(rgb, (1170, 697, 1250, 714))[:, :, 1] > PAPER)
    # Require the name and flag together. Don't extrapolate from a map label or the route.
    owners = {}
    if fingerprint(crop(rgb, (312, 596, 404, 620)) > FLAG) == "896728173ecf8bc0":
        owners["owner19"] = "allied"
    elif fingerprint(crop(rgb, (312, 596, 427, 620)) > FLAG) == "a5f7b4dbfa4e43d1":
        owners["owner32"] = "central"
    balances = {}
    if fingerprint(crop(rgb, (20, 693, 48, 713))[:, :, 1] > PAPER) == "6bcc0633bdd7833e":
        balances["gold"] = digits(crop(rgb, (49, 693, 97, 713))[:, :, 1] < PAPER, BALANCE, "[1-9],[0-9]{3}")
    if fingerprint(crop(rgb, (105, 693, 131, 713))[:, :, 1] > PAPER) == "575c2de0ebb684af":
        balances["campaign_supply"] = digits(
            crop(rgb, (131, 693, 190, 713))[:, :, 1] < PAPER, BALANCE, "[1-9],[0-9]{3}"
        )
    return {
        **owners,
        **balances,
        "date": {"b4e49c00bf5b4453": "1916-05", "418db220fc12d54c": "1916-06"}.get(date),
        "will_allied": digits(crop(rgb, (559, 1, 602, 27))[:, :, 2] > SCORE, WILL, "[1-9][0-9]{2}"),
        "will_central": digits(crop(rgb, (678, 1, 721, 27))[:, :, 0] > SCORE, WILL, "[1-9][0-9]{2}"),
    }


def observations(items):
    """Accept quoted HUD lines as shorthand for individual typed fields."""
    for item in items:
        words = " ".join(item.split())
        df = re.fullmatch(r"DF (\S+) R(\S+) N(\S+) Age(\S+)", words)
        hud = re.fullmatch(r"V2_TEST T(\S+) Y(\S+) M(\S+) local A/B ([^ /]+)/([^ /]+)", words)
        if df:
            yield from zip(("leaf", "region", "count", "age"), df.groups(), strict=True)
        elif hud:
            yield from zip(("turn", "year", "month_raw", "local_a", "local_b"), hud.groups(), strict=True)
        else:
            key, _, value = item.partition("=")
            yield key, value


def typed(key, value):
    """Restrict observations to game tokens; '?' is different from a reported zero."""
    if value == "?":
        return None
    if key in ("owner19", "owner32"):
        require(value in SEATS, "owner must be allied or central")
    elif key == "date":
        require(re.fullmatch(r"19[0-9]{2}-(0[1-9]|1[0-2])", value), "expected YYYY-MM")
    elif key == "instance":
        require(re.fullmatch(r"[A-Za-z0-9_]{1,80}", value), "expected raw instance token")
    elif key == "leaf":
        require(value in ("A", "B"), "expected A or B")
    else:
        require(re.fullmatch(r"[0-9]{1,7}", value), "expected unsigned digits or ?")
        return int(value)
    return value


def record(run, phase, frame, items, manual=False):
    """Bind observations to one private stem. Never scan adjacent frames or carry state."""
    require(
        re.fullmatch("P[1-9][0-9]{0,4}", run) and re.fullmatch("[A-Za-z][A-Za-z0-9_-]{0,39}", frame),
        "expected P number and game frame stem",
    )
    require(phase in FIELDS, "invalid phase")
    values = dict.fromkeys(key for fields in FIELDS.values() for key in fields)
    seen = unique(observations(items))
    require(seen.keys() <= set(FIELDS[phase]), "unknown or wrong-phase field")
    for key, value in seen.items():
        values[key] = typed(key, value)
    path = EVIDENCE / run / (frame + ".png")
    private(path.parent)
    private(path, False)
    matched = {}
    if not manual and phase != "deployment":
        with Image.open(path, formats=("PNG",)) as image:
            if image.size == (1280, 720) and not image.is_animated:
                rgba = image.convert("RGBA")
                if rgba.getextrema()[3] == (255, 255):
                    matched = templates(np.asarray(rgba)[:, :, :3], phase)
    for key, value in matched.items():
        if value is not None:
            require(key not in seen or values[key] == value, "template conflict: inspect and use --manual")
            values[key] = value
    return {
        "run": run,
        "frame": frame,
        "phase": phase,
        **values,
        "template": [k for k, v in matched.items() if v is not None],
        "typed": list(seen),
    }


def main():
    """Emit on stdout only. Direct file redirection must stay in the assigned run."""
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--TEST", required=True, metavar="P_NUMBER", help="inspected game-only frame in this run")
    parser.add_argument("--manual", action="store_true", help="skip all image decoding")
    parser.add_argument("phase", choices=FIELDS)
    parser.add_argument("frame", help="stem without .png")
    parser.add_argument("items", nargs="*", metavar="FIELD=VALUE")
    args = parser.parse_args()
    try:
        row = record(args.TEST, args.phase, args.frame, args.items, args.manual)
        out = os.fstat(sys.stdout.fileno())
        if stat.S_ISREG(out.st_mode):
            dest = EVIDENCE / args.TEST / "state.jsonl"
            private(dest, False)
            require(os.path.samestat(out, dest.stat()), "redirect only to state.jsonl in this run")
    except (OSError, ValueError, SyntaxError, zlib.error, Image.DecompressionBombError):
        parser.error("check private frame, output and fields; for unreadable/conflicting templates use --manual")
    print(json.dumps(row, separators=(",", ":")))


if __name__ == "__main__":
    main()
