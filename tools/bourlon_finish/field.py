"""W14 geometry and private paths, no access through the outer work link."""
import json
from pathlib import Path
import sys

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent/'private'
sys.path.insert(0, str(ROOT))
from tools.bourlon2.terrain import Z, TITLE, height, pixel, require
from isolate import inputs

WORK = ROOT/'work'
import os
VARIANT = os.environ["VARIANT"]
require(VARIANT in ("sparse", "wood"), "unexpected variant")
MAPS = WORK/VARIANT
for path in (ROOT, WORK):
    require(path.resolve() == path and path.stat().st_mode & 0o077 == 0, 'private clone required')
require(MAPS.resolve() == MAPS, 'nonlocal output')
inputs(ROOT, WORK)
FIELD = ROOT/'tools/bourlon2/.private/field'
KIT = json.loads((FIELD/'manifest.json').read_text())
CTRL = 'ALLIED_CTRL'
ROLES = {key: {KIT['points'][k]['role']:tuple(KIT['points'][k]['xy']) for k in ids}
         for key, ids in [(CTRL, 'SNABXY'), ('SHARED', ['m'+str(i) for i in range(10)])]}


def relief(folder):
    with Image.open(folder/'out.png') as im:
        require(im.size == (683,838) and im.mode == 'RGB', 'wrong export')
        exported = np.array(im).astype(float)
    require((exported == exported[:,:,:1]).all(), 'neutral export required')
    # Entire field above water: editor stretches from zero, not minimum land.
    z = Z.astype(float)*1110/255-570
    expected = z*255/z.max()
    delta = abs(exported[:,:,0]-expected)
    print('height MAE, max:', delta.mean(), delta.max())
    require(delta.max() <= 1.01 and delta.mean() <= 1, 'registration drift')
    for xy in [(0,0),(-7600,7800),(4640,2640),(4400,-9400)]:
        c,r = pixel(xy)
        print(xy, (c,r), int(Z[r,c]), int(exported[r,c,0]), height(Z,xy))


