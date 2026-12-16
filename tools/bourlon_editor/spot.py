"""Status-strip montage for reading hover coordinates in the private editor."""
from pathlib import Path
import sys
from PIL import Image,ImageDraw

folder=Path('private/work/runs')/sys.argv[1]
shots=[line.split()[1] for line in (folder/'steps').read_text().splitlines() if line.startswith('snap ')]
im=Image.new('RGB',(780,len(shots)*28))
d=ImageDraw.Draw(im)
for i,key in enumerate(shots):
    with Image.open(folder/(key+'.png')) as a:
        d.text((3,i*28+4),key,'white')
        im.paste(a.crop((950,a.height-28,1600,a.height)),(120,i*28))
im.save(folder/'strip.png')
