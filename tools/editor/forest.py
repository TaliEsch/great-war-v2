"""Proof stand only. Write no editor format; copy reviewed files to a fresh directory."""
import os
from pathlib import Path

from crossing import create, PRIVATE, digest, require
from scenery import visual_files


TED = '25c42fef6fd4ea89d084f85a733f6c5b7b553300a5b9bfea32de8af59ca5959f'


def scratch(write=False):
    folder = PRIVATE/'forest'
    require(folder.resolve() == folder and not PRIVATE.stat().st_mode & 0o077, 'unsafe private path')
    entries = visual_files()
    if write:
        folder.mkdir(mode=0o700)
    require(folder.is_dir() and not folder.stat().st_mode & 0o077, 'need private forest overlay')
    for item in entries:
        src = Path(item['source'])
        if src.suffix == '.tga':
            continue
        expected = TED if src.suffix == '.ted' else item['sha256']
        require(item['sha256'] == expected, 'wrong terrain')
        target = folder/src.name
        if write:
            create(target, src.read_bytes())
        require(target.resolve() == target and target.is_file() and target.stat().st_nlink == 1
                and digest(target.read_bytes()) == expected, 'unreviewed source '+src.name)
    return folder


def overview(run, name):
    from PIL import Image
    import numpy as np
    with Image.open(run/(name+'.png')) as frame:
        require(frame.size == (1600,1600), 'expected private tall view')
        return np.asarray(frame.convert('RGB').crop((101,369,413,754)))


def paired(base, painted, rgb, boxes):
    """The editor snaps to whole cells. Allow the rims to vary by one pixel."""
    import numpy as np
    require(base.shape == painted.shape and len(boxes) == 2, 'unexpected control')
    changed = (base!=painted).any(axis=2)
    require((painted[changed]==rgb).all(), 'unexpected changed colour')
    permitted = np.zeros_like(changed)
    for left,top,right,bottom in boxes:  # half-open, overview-local XY
        require(0 < left < right < changed.shape[1] and 0 < top < bottom < changed.shape[0], 'off overview')
        require(right-left >= 6 and bottom-top >= 6, 'small patch')
        rim = permitted[top-1:bottom+1,left-1:right+1]
        require(not rim.any(), 'overlapping patches')
        rim[:] = True
        require(changed[top+1:bottom-1,left+1:right-1].all(), 'incomplete paint')
    require(not changed[~permitted].any(), 'edited outside patches')
    return changed

def border(movement, brush, margin):
    """Require a full exclusion rim, not just containment at the centre."""
    import numpy as np
    require(movement.shape == brush.shape and movement.ndim == 2 and
            movement.dtype == brush.dtype == np.dtype(bool), 'expected two masks')
    require(margin > 0 and brush.any(), 'empty test')
    h, w = movement.shape
    expanded = np.pad(movement, margin, constant_values=False)
    for y in range(2*margin+1):
        for x in range(2*margin+1):
            require(expanded[y:y+h,x:x+w][brush].all(), 'not enough outer movement')



if __name__ == '__main__':
    import argparse
    os.umask(0o077)
    args = argparse.ArgumentParser()
    args.add_argument('--prepare', action='store_true')
    print(scratch(args.parse_args().prepare))
