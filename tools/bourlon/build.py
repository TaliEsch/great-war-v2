"""Rebuild all private evidence from this checkout. No access to runtime data."""
from hashlib import sha256
from pathlib import Path
import platform
import sys

import numpy as np
import PIL
from PIL import Image

from .field import D, ROOT, SPEC, TITLE, LOW, HIGH, layout, masks, relief, require, pixel, height
from .paint import earth, guide, preview, road_mask
from .screen import run, directory, write, CASES
from .challenge import challenge


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def terrain(z):
    wood,_,town = masks('lane')
    points = layout(D,z,wood|town)
    require(not (town & road_mask()).any(), 'road through village block')
    require(not (wood & road_mask()).any(), 'road through stand')
    for a,b,c,d in ((-2720,-320,-2200,800),(-200,-4400,200,4400),
                    (-5640,-3600,-4760,3200),(4200,-3600,5080,3200)):
        l,t = pixel((a,d))
        r,u = pixel((c,b))
        require(not (wood|town)[t:u+1,l:r+1].any(), 'blocked seam')
    dz = (HIGH-LOW)/255
    y,x = np.diff(z.astype(int),axis=0),np.diff(z.astype(int),axis=1)
    slope = float(np.hypot(x[:-1,:],y[:,:-1]).max()*dz/40)
    require(LOW+int(z.min())*dz > 0 and slope < .18, 'relief')
    anchors = [(-7600,7800),(4640,-2880),(-5200,-2720),(0,0),(4640,2640)]
    stats = dict(levels=[int(z.min()),int(z.max())],max_gradient=slope,
                 anchors=[dict(xy=p,pixel=pixel(p),gray=int(z[pixel(p)[1],pixel(p)[0]]),
                               z=height(z,p)) for p in anchors])
    return points,stats


def build(out):
    z = relief()
    points,stats = terrain(z)
    ground = earth()
    images = {'_height.png':(Image.fromarray(z).convert('RGB'),'W5 relief','Height / Load Ht Map'),
              '_ground.tga':(ground,'W12 fields, yards and roads','Color / import vertex colour'),
              '_guide.tga':(guide(ground,points),'W12 lane proposal','reference only; not final colour'),
              '.tga':(preview(z,ground),'W12 relief shade and illustrative stands',
                      'Data/Art/Textures/SRGB/'+TITLE+'.tga after registration only')}
    sources = {}
    for suffix,(im,origin,dest) in images.items():
        path = out/(TITLE+suffix)
        im.save(path)
        with Image.open(path) as disk:
            require(disk.size == im.size and disk.mode == im.mode and disk.tobytes() == im.tobytes(),
                    'image round trip')
        sources[path.name] = dict(origin=origin,destination=dest,sha256=digest(path),mode=im.mode,
                                  dimensions=im.size,bytes=path.stat().st_size)
    for folder,fn in [('screen',lambda p: run(p,D['gaps'],CASES)),('challenge',challenge)]:
        (out/folder).mkdir(mode=0o700)
        fn(out/folder)
    inputs = [SPEC, ROOT/'maps/cambrai/bourlon.py',ROOT/'tools/maps/topology.py',
              *(Path(__file__).with_name(name+'.py') for name in
                ('build','field','paint','screen','challenge'))]
    write(out/'manifest.json',dict(version=2,variant='lane',plan=D,points=points,relief=stats,
          sources=sources,graph='screen/lane-plain.json',scope='partial; no engine survey',
          frame='top left, east right, north up. Preview scales entire raster to square.',
          inputs={str(f.relative_to(ROOT)):digest(f) for f in inputs},
          versions=[platform.python_version(),np.__version__,PIL.__version__]))
    sums = ''.join(f'{digest(p)}  {p.relative_to(out)}\n' for p in sorted(out.rglob('*')) if p.is_file())
    (out/'SHA256SUMS').write_text(sums)
    print(out,len(sums.splitlines()),digest(out/'SHA256SUMS'))


if __name__ == '__main__':
    build(directory(sys.argv[1]))
