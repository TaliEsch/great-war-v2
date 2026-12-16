"""Registration checks on the visible territory render, not on a decoded layer.

No input events. Starting camera assumption: steady tall overhead view. Validate
that with a silhouette and widely separated interior and boundary samples. A
match is NOT evidence of which keys were sent; check recipe provenance too.
"""
from statistics import median
from PIL import Image, ImageChops

PANEL = (104,521,410,898)
HOME = (0,121,121)
VILLAGE = (136,0,21)
CLEAR = (0,0,0)
SELECTED = (48,150,250)


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def colour(rgb):
    r,g,b = rgb
    if max(rgb) < 12:
        return CLEAR
    if r > 155 and g < 110 and 60 < b < 135:
        return VILLAGE
    if g > 155 and b > 155 and abs(g-b) <= 14 and r < 140:
        return HOME
    if g > 130 and r < 130 and g-b > 35:
        return 'west'
    if r > 170 and g > 170 and abs(r-g) < 16 and b < 165:
        return 'station'
    if r > 130 and 105 < g < 190 and b < 115:
        return 'bridge'


def same(panel, baseline):
    need(panel.size == baseline.size == (306,377), 'territory dimensions')
    need(not ImageChops.difference(panel,baseline).getbbox(), 'unexpected overview delta')


def fit(im, baseline, selected=False):
    need(im.size == (1600,1600) and im.mode == 'RGB', 'not tall RGB')
    same(im.crop(PANEL),baseline)
    if selected:
        need(im.getpixel((377,255)) == SELECTED, 'Home not selected')
    pix = im.load()
    edges = []
    for y in range(810,850):
        xs = [x for x in range(540,1590) if pix[x,y][1] > 34]
        need(xs, 'no silhouette')
        edges.append((xs[0],xs[-1]))
    left,right = [median(v) for v in zip(*edges)]
    need(all(abs(a-left)<=3 and abs(b-right)<=3 for a,b in edges), 'unstable silhouette')
    width = right+1-left
    need(910 <= width <= 1020 and abs((right+left)/2-1067)<=10, 'off camera')
    # Only use the silhouette to predict the interior, not the seam colours.
    scale = width/24880
    def xy(i,j):
        return (round(1067+scale*(i-152.5)*27320/306),
                round(828+scale*(j-188)*33520/377))
    for i,j,name in [(60,90,'station'),(145,90,'station'),(70,195,'west'),
                     (150,199,VILLAGE),(278,195,VILLAGE),(183,293,'bridge'),
                     (250,293,'bridge'),(225,120,HOME),(246,194,HOME)]:
        x,y = xy(i,j)
        need(sum(colour(pix[u,v]) == name for u in range(x-3,x+4)
                 for v in range(y-3,y+4)) >= 44, f'missing anchor {i} {j}')
    # Measure last solid Village and first solid Home at both ends and
    # interior of the proposed extension; require the intervening black gap.
    lines = []
    for i in (224,230,244,256,265):
        x, centre = xy(i,173)
        def solid(y, name):
            return all(colour(pix[u,y]) == name for u in range(x-2,x+3))
        north = [y for y in range(centre-24,centre) if solid(y,VILLAGE)]
        south = [y for y in range(centre+1,centre+25) if solid(y,HOME)]
        need(len(north)>=9 and len(south)>=9, 'unresolved ends')
        v,h = max(north),min(south)
        need(13 <= h-v <= 22 and abs((h+v)/2-centre)<=5, 'gap out of registration')
        need(all(solid(y,CLEAR) for y in range(v+2,h-1)), 'not black')
        lines.append((x,v,h))
    for values in list(zip(*lines))[1:]:
        need(max(values)-min(values) <= 2, 'uneven seam')
    return (left,right,width), lines


if __name__ == '__main__':
    from .intake import WORK, field
    field(WORK/'field',WORK/'inputs')
    with Image.open(WORK/'original/regions.png') as im:
        ref = im.convert('RGB')
    print('Handoff only; not authorisation to paint:',fit(ref,ref.crop(PANEL)))
