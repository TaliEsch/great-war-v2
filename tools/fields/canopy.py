"""Rectangular movement and brush overview checks shared by editor and field intake."""
from .intake import require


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
