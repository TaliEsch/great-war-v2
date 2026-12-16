"""W14 design sweeps, applied to editor-read Movement changes only."""
import numpy as np
from PIL import Image
from bundle import KIT, Z, require
from tools.bourlon.field import layout, TITLE as OLD, box
from tools.bourlon.paint import road_mask


def raster(mask):
    require(mask.shape==(385,312) and mask.dtype==bool,'wrong movement overview')
    return np.asarray(Image.fromarray(mask).resize((683,838),Image.Resampling.NEAREST))


def check(mask):
    wood=raster(mask)
    design=KIT['plan']
    require(layout(dict(design,prefix=OLD),Z,wood).keys()==KIT['points'].keys(),'roster')
    require(not (wood & road_mask()).any(),'road seam')
    seams=[(-2720,-320,-2200,800),(-200,-4400,200,4400),(-5640,-3600,-4760,3200),
           (4200,-3600,5080,3200),(1880,-480,2840,680)]
    for rect in seams+design['village']:
        (a,b),(c,d)=box(rect)
        require(not wood[b:d+1,a:c+1].any(),'blocked '+str(rect))
    print('new movement on design grid:',int(wood.sum()))
    return wood
