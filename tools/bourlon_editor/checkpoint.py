"""Private W16 sparse checkpoint. Does not create or rename any native export."""
import json
from hashlib import sha256
from bundle import (WORK, MAPS, TITLE, CTRL, screen, bands, regions, alignment, require,
                    check_objects, relief, Image, np, preview, earth)
from panels import read


def main():
    out = WORK/'checkpoint'
    out.mkdir(mode=0o700)
    relief(screen('opened','reopen'))
    alignment(screen('align','grid')/'grid.png')
    regions(screen('homes3','homes')/'north.png')
    sparse = np.asarray(read(screen('brush','stand')/'sparse.png','movement'))
    bands(sparse)
    require(np.array_equal(sparse, np.asarray(read(screen('trial','trial')/'sparse.png','movement'))),
            'changed sparse movement')
    check_objects(CTRL)
    check_objects('SHARED','SPARSE')
    art = preview(earth(),np.zeros((838,683),bool))
    image = out/(TITLE+'.tga')
    art.save(image)
    require(art.size == (1024,1024) and np.array_equal(np.asarray(art),np.asarray(Image.open(image))),
            'preview mismatch')
    files = []
    def record(path, folder):
        require(path.resolve() == path and path.stat().st_size, str(path))
        files.append(dict(source=str(path),target='Data/Art/'+folder+'/'+path.name,
                          bytes=path.stat().st_size,sha256=sha256(path.read_bytes()).hexdigest()))
    record(MAPS/(TITLE+'.ted'),'Maps')
    for layer in (CTRL,'SPARSE'):
        for ext in ('sob','cpd','gpd'):
            record(MAPS/f'{TITLE}_{layer}.{ext}','Maps/'+('ServerObjects' if ext=='sob' else 'Passability'))
    record(image,'Textures/SRGB')
    (out/'sparse.json').write_text(json.dumps(dict(status='DO NOT INSTALL: sparse predecessor, no SHARED',
                                                 files=files),indent=2)+'\n')


if __name__ == '__main__':
    main()
