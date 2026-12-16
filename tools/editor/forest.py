"""Proof stand only. Write no editor format; copy reviewed files to a fresh directory."""
import os
from pathlib import Path

from crossing import create, PRIVATE, digest, require
from scenery import visual_files


TED = '25c42fef6fd4ea89d084f85a733f6c5b7b553300a5b9bfea32de8af59ca5959f'


def scratch(write=False, label='forest'):
    require(label in ('forest','pocket'), 'unknown stand')
    folder = PRIVATE/label
    require(folder.resolve() == folder and not PRIVATE.stat().st_mode & 0o077, 'unsafe private path')
    entries = visual_files()
    if write:
        folder.mkdir(mode=0o700)
    require(folder.is_dir() and not folder.stat().st_mode & 0o077, 'need private stand overlay')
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



def region_change(old, new):
    """Require exactly one editor-produced region payload change; never interpret it."""
    tag = b'<Chunk Name="TERRAIN_REGION_BITS_DATA_64_CHUNK" Id="8032016">'
    def parts(xml):
        require(xml.count(tag) == 1, 'missing unique region data')
        head, rest = xml.split(tag)
        marker, start, raw = rest.partition(b'<Raw>')
        payload, end, tail = raw.partition(b'</Raw>')
        require(start and end and not marker.strip() and payload and b'<' not in payload, 'region field')
        return (head,marker,tail), payload
    a, before = parts(old)
    b, after = parts(new)
    require(a == b and len(before) == len(after) and before != after, 'unexpected region XML drift')


def exclusive_layer(folder, layer='FOREST'):
    """The original TED, control and shared layers must survive Save As.

    Require the renamed XML to differ only where the editor records its
    name (plus the region payload in the POCKET experiment). Treat the
    two new native passability files as opaque, not a test
    of the paint or the contexts. Those must be read back through the GUI.
    """
    from crossing import TITLE
    baseline = TITLE+'_SHARED'
    require(layer in ('FOREST', 'POCKET'), 'unexpected layer')
    saved = TITLE+'_'+layer
    originals = {TITLE+'.ted'} | {f'{TITLE}_{layer}.{ext}' for layer in
                                  ('SHARED','ALLIED_CTRL') for ext in ('sob','cpd','gpd')}
    names = {saved+'.'+ext for ext in ('sob','cpd','gpd')}
    require({p.name for p in folder.iterdir()} == originals|names, 'unexpected stand outputs')
    results = {}
    for name in sorted(names):
        path = folder/name
        require(path.resolve() == path and path.is_file() and path.stat().st_nlink == 1
                and 0 < path.stat().st_size <= 32<<20, 'unexpected export '+name)
        blob = path.read_bytes()
        if path.suffix == '.sob':
            source = (folder/(baseline+'.sob')).read_bytes()
            old = (baseline+'.sob').encode()
            require(source.count(old) == 1, 'unexpected internal name')
            reference = source.replace(old,name.encode())
            if layer == 'POCKET':
                region_change(reference, blob)
            else:
                require(blob == reference, 'unexpected shared XML drift')
        results[name] = digest(blob)
    return results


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


def movement(base, painted, boxes):
    """Two blue Movement patches on otherwise clear ground (not vehicle proof).

    The overview can blend a boundary with the background. Accept only
    green/blue interpolation there. Don't credit that fringe as blue.
    """
    import numpy as np
    require(base.shape == painted.shape and base.shape[-1] == 3, 'wrong overview')
    blue = (0,0,255)
    changed = (painted != base).any(axis=2)
    require((base[changed] == (0,255,0)).all(), 'not clear ground')
    faded = changed & (painted != blue).any(axis=2)
    rgb = painted[faded]
    require((rgb[:,0] == 0).all() and (rgb.sum(axis=1) == 255).all(), 'unexpected blend')
    full, core = painted.copy(), painted.copy()
    full[faded] = blue
    core[faded] = base[faded]
    paired(base, full, blue, boxes)  # no new mark, even blended, outside the margin
    return paired(base, core, blue, boxes)


def brush(base, painted, boxes, palette):
    """Validate two different Brush colours, preserving the full fringe.

    Palette must be read back from a reviewed control, not inferred from
    these same pixels. A changed pixel outside the two margins is a veto.
    The colour check does not replace reading Current Context Value.
    """
    import numpy as np
    require(base.shape == painted.shape and base.shape[-1] == 3, 'wrong overview')
    require(len(palette) == len(boxes) == 2 and palette[0] != palette[1], 'distinct brush expected')
    clear = np.array([0,255,0])
    changed = (painted != base).any(axis=-1)
    require((base[changed] == clear).all(), 'not clear ground')
    full, core = base.copy(), base.copy()
    blue = (0,0,255)
    for (left,top,right,bottom), rgb in zip(boxes,palette,strict=True):
        require(tuple(rgb) not in ((0,255,0),blue), 'not a brush colour')
        region = np.zeros_like(changed)
        region[top-1:bottom+1,left-1:right+1] = True
        region &= changed
        exact = region & (painted==rgb).all(axis=-1)
        rim = painted[region & ~exact].astype(float)
        # The preview blends toward green on the rectangle's outer edge.
        # Require a common interpolation for all channels, up to rounding.
        delta = np.asarray(rgb,dtype=float)-clear
        weight = ((rim-clear) @ delta)/(delta @ delta)
        require(((weight>0) & (weight<1)).all() and
                (np.abs(rim-clear-weight[:,None]*delta)<=1).all(), 'unknown brush colour')
        full[region] = blue
        core[exact] = blue
    require(((full!=base).any(axis=-1)==changed).all(), 'changed outside brush')
    paired(base, core, blue, boxes)
    return paired(base, full, blue, boxes)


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
