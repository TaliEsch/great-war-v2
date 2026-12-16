"""Make compact local views of private editor captures, never originals for scoring."""
import argparse
import os
from PIL import Image
from source import WORK, private, check


def main():
    os.umask(0o077)
    p = argparse.ArgumentParser()
    p.add_argument('tag')
    p.add_argument('images', nargs='+')
    p.add_argument('-b', '--box', type=int, nargs=4)
    p.add_argument('-s', '--scale', type=float, default=1)
    p.add_argument('-c', '--cols', type=int, default=1)
    args = p.parse_args()
    private(WORK, True)
    frames = []
    for name in args.images:
        path = WORK/'runs'/args.tag/'evidence'/(name+'.png')
        private(path)
        check(path.is_relative_to(WORK/'runs'), 'local sessions only')
        frame = Image.open(path).convert('RGB')
        if args.box:
            frame = frame.crop(args.box)
        frames.append(frame.resize(tuple(round(n*args.scale) for n in frame.size)))
    w,h = frames[0].size
    cols = args.cols
    view = Image.new('RGB',(w*cols,h*((len(frames)+cols-1)//cols)))
    for i, frame in enumerate(frames):
        view.paste(frame, (w*(i%cols),h*(i//cols)))
    dest = WORK/'view.png'
    if dest.exists():
        private(dest)
    with open(dest,'wb',opener=lambda path, flags: os.open(path,flags|os.O_NOFOLLOW,0o600)) as out:
        view.quantize(colors=40, dither=Image.Dither.NONE).save(out,format='PNG')


if __name__ == '__main__':
    main()
