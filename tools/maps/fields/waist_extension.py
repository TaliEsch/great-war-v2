"""W19 independent editor evidence. No installation, no inferred traversal."""

from tools.maps.screen import scale

from . import waist_evidence
from .intake import ROOT, WAIST, collect, fetch
from .survey import panes, surveyed
from .waist_evidence import BASE, BEFORE, LABELS, ORIGINAL, classes

__all__ = ["BASE", "BEFORE", "DIRECTORY", "LABELS", "ORIGINAL", "RECEIPT", "VIEWS", "classes", "compare", "scale"]

DIRECTORY = "V2_WAIST_00-a4vm79tt"
RECEIPT = (6108, "a6edee85ee021964e6a95c5a037db0e205084971e354d119d525e4ec7f07dac1")
VIEWS = {
    "grid": (1470040, "7561e6233b8dd5fd0ad3889f03cf8ba0fe14afdb4a68683513d7ce8f2b51fdaf"),
    "movement": (268964, "cfa251dd2d914145a64fbbc23377c47b3055b413a3695f4fde833213d1c9c9a4"),
    "regions": (245146, "36dd4ce207a89b05026a915591ae2e8921443a8b2a4828ff01ec7d198e1a19e8"),
    "ground": (270369, "e9455ebdb2be84635b8e3bc66ed08de8e9ea947a6dc878a9b915f7c8f3fcbdf0"),
    "vehicle": (269740, "91ad9d3df10d3b3e6792af668a085a01cc4e86e559cb2292afaff6733760131f"),
    "height": waist_evidence.HEIGHT,
}


def compare(files, raw):
    return waist_evidence.compare(files, raw, panes=panes, surveyed=surveyed)


if __name__ == "__main__":
    base = ROOT / "work" / DIRECTORY
    print(
        compare(
            collect(WAIST, base, base / "receipt.json", *RECEIPT),
            {k: fetch(base, base / (k + ".png"), *v) for k, v in VIEWS.items()},
        )
    )
