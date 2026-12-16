"""Difference bounds on matched editor cameras, excluding tool chrome."""
import argparse

from PIL import Image, ImageChops
from source import WORK, private, check


def changed(a, b, threshold):
    delta = ImageChops.difference(a.convert('RGB'), b.convert('RGB'))
    r, g, blue = delta.split()
    peak = ImageChops.lighter(ImageChops.lighter(r,g),blue)
    mask = peak.point(lambda x: 255 if x > threshold else 0)
    return mask.histogram()[255], mask.getbbox()


def frame(path, box):
    tag, image = path.split('/')
    source = WORK/'runs'/tag/'evidence'/(image+'.png')
    private(source)
    with Image.open(source) as im:
        check(im.size == (1600,1600), 'not a tall view')
        return im.crop(box)


def delta(a,b,box=(543,90,1592,1540)):
    print(a,b)
    first, second = frame(a,box), frame(b,box)
    for t in (0,12,40,80):
        count,bounds = changed(first,second,t)
        if bounds:
            bounds = tuple(v+box[i%2] for i,v in enumerate(bounds))
        print('>',t,count,bounds)


if __name__ == '__main__':
    private(WORK, True)
    p = argparse.ArgumentParser()
    p.add_argument('a')
    p.add_argument('b',nargs='+')
    p.add_argument('-b','--box',type=int,nargs=4)
    args = p.parse_args()
    for b in args.b:
        if args.box:
            delta(args.a,b,args.box)
        else:
            delta(args.a,b)
