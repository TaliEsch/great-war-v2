"""W18 field and screenshot pins, not clearance for staging or activation."""

from tools.maps import mapio, screen
from tools.maps.bourlon2 import terrain

from .intake import BOURLON, ROOT, collect, fetch
from .relief import transfer
from .survey import surveyed

DIRECTORY = "V2_BOURLON_01-2ufi8sy3"
RECEIPT = (6194, "d99e3901c79812ff807a406bd7b703f6c4155f478ffe1327d50c53de21461e43")
VIEWS = {
    "grid": (1367189, "216b585e0aab1190247641b7eeb5a6e2640cfac85e3daee65b3e6add3106c966"),
    "movement": (159949, "eca0984b6423fef22729025aa6079897586ec2236fc24509a7c3e641d4cd1e0e"),
    "regions": (149329, "42374a577145a73b70bceab35ff5c6d3821a9834f3212b22b9c78703d5301b3e"),
    "vehicle": (160607, "741a8a076359788872d201ff8ff19fcf6ae60c82a3e5a618bb0bf11652eb8293"),
}


def bank(work, tag):
    """Bank a W20 height reopen only against the original Bourlon design."""
    mapio.bank(work, tag, transfer, terrain.check("saddles")[0])


def clearances(mask):
    """Reject W18 village, lane, pad and road encroachment on a measured mask."""
    wood = screen.mask_raster(mask, terrain.SIZE)
    points = terrain.clearances("saddles", wood, preserve_village=True)
    mapio.require(points.keys() == terrain.check("saddles")[0].keys(), "roster")
    return wood


def ground():
    root = ROOT / "work" / DIRECTORY
    files = collect(BOURLON, root, root / "receipt.json", *RECEIPT)
    raw = {k: fetch(root, root / (k + ".png"), *v) for k, v in VIEWS.items()}
    return surveyed(BOURLON, files, raw)


if __name__ == "__main__":
    print("Bourlon sparse: scripts, objects, samples", *(len(a) for a in ground()))
