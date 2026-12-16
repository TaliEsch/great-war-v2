"""Report exact GUI swatches and cross-sections. Not a passability decoder."""
import sys
from itertools import groupby
from PIL import Image
import numpy as np
from field import WORK


RECT = dict(movement=(101,369,413,754), regions=(104,521,410,898))


def read(path,kind):
    with Image.open(path) as im:
        return im.crop(RECT[kind]).convert('RGB')


def report(im,kind):
    w,h = im.size
    print('frame',w,h)
    top = sorted(im.getcolors(w*h),reverse=True)[:12]
    print(top)
    keys = {c:'abcdefghijkl'[i] for i,(n,c) in enumerate(top) if n>=50}
    for axis in [0,1]:
        arr = np.asarray(im)
        if axis==1:
            arr = arr.transpose(1,0,2)
        probes = ([50,92,160,188,230,285,340],[28,94,129,153,167,219,282])[axis]
        for row in probes:
            col = 0
            groups = []
            for code,run in groupby(keys.get(tuple(c),'-') for c in arr[row]):
                span = len(list(run))
                groups.append(f'{col}:{code}*{span}')
                col += span
            print('YX'[axis],row,' '.join(groups))


if __name__ == '__main__':
    kind,tag,name = sys.argv[1:]
    report(read(WORK/'runs'/tag/(name+'.png'),kind),kind)
