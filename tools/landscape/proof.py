"""Recheck sealed visual-only imports. No inspection of the opaque terrain format."""
import hashlib
import json
import os
from pathlib import Path
import re

from PIL import Image

from source import WORK, NAME, TED, check, digest, private, verify
from isolate import approved, TERRAIN
from clearance import distances, TARGETS, ROLES, field, harvest
from bundle import alignment, movement, regions, SECTORS, CTRL, compare, pixels

HEIGHT = '916cbf420e1ae20398bebd548956cf09584acca6fe6a8fde7cfcf6da39aa5ca1'


def session(tag, recipe, candidate):
    check(re.fullmatch('[a-zA-Z0-9_-]+',tag), 'bad tag')
    run = WORK/'runs'/tag
    private(run, True)
    for name in ['steps','input','console']:
        private(run/name)
    expected = approved(Path(__file__).resolve().with_name(recipe+'.steps'))
    check((run/'steps').read_bytes() == expected, 'steps drift')
    check((run/'input').read_text() == candidate+' '+TERRAIN[candidate]+'\n','wrong input')
    text = (run/'console').read_text(errors='replace')
    sample = [int(m) for m in re.findall(r'^Tctl [\d.]+ (\d+)$', text, re.M)]
    finish = re.findall(r'^([\d.]+) end$', text, re.M)
    check(finish and 'closing private session None' in text and sample and sample[0]<74000 and
          0<min(sample)<=max(sample)<85000,'bad or incomplete run '+tag)
    print(tag, recipe, candidate, finish[-1], 's, peak', max(sample)/1000, 'C')
    folder = run/'evidence'
    private(folder, True)
    for line in expected.decode().splitlines():
        op, *args = line.split()
        if op in ('expect','snap'):
            for ext in ['.txt','.png']:
                private(folder/(args[0]+ext))
    if recipe.startswith('save-'):
        check(NAME+'.ted* -' in (folder/'after.txt').read_text() and
              NAME+'.ted -' in (folder/'saved.txt').read_text(), 'missing dirty to clean transition')
    return folder


def rgb(path, box=None):
    with Image.open(path) as image:
        view = image.convert('RGB')
        if box:
            view = view.crop(box)
        return view.tobytes()


def panes(folder):
    regions(folder/'regions.png', {CTRL:TARGETS,'SHARED':ROLES['SHARED']},
            {CTRL:[6,7,0,3,4], 'SHARED':SECTORS['SHARED']})
    movement(folder/'movement.png', field.encode(field.relief()), TARGETS)
    return {name: hashlib.sha256(rgb(folder/(name+'.png'),box)).hexdigest()
            for name,box in [('regions',(104,521,410,898)),('movement',(101,369,413,754))]}


def playback(candidate, control, ground, grid, height, art):
    evidence = {recipe:session(tag,recipe,candidate) for recipe,tag in
                [('crossground',ground),('crosscheck',grid),('crossheight',height),('artcheck',art)]}
    original = panes(session(control, 'crossground','original'))
    check(panes(evidence['crossground']) == original,'movement or region drift')
    print(original)
    alignment(evidence['crosscheck']/'grid.png', TARGETS)
    png = evidence['crossheight']/'out.png'
    private(png)
    check(digest(png)==HEIGHT,'height drift')
    compare(field.encode(field.relief()),pixels(png))
    tga = evidence['artcheck']/'again.tga'
    private(tga)
    paint = harvest.paint()
    with Image.open(tga) as colour:
        check(colour.format=='TGA' and colour.size == (683,838) and
              colour.convert('RGB').tobytes()==paint.tobytes(), 'colour drift')
    print('height',digest(png),'colour',digest(tga))
    evidence['control'] = WORK/'runs'/control/'evidence'
    return evidence


def inventory(candidate):
    verify(WORK/'original/maps')
    check(candidate != 'original' and TERRAIN[candidate] != TED, 'not an independent save')
    folder = WORK/'runs'/candidate/'maps'
    rows = verify(folder,TERRAIN[candidate])
    for row in rows:
        p = folder/Path(row['target']).name
        row.update(source=str(p), bytes=p.stat().st_size, sha256=digest(p))
    return rows


def receipt(candidate, views):
    rows = inventory(candidate)
    check(len(rows) == 8 and len(set(r['source'] for r in rows)) == 8, 'incomplete map')
    record = dict(stem=NAME, status='REVIEW ONLY: western framing, export and layer checks pending; no game or balance verification',
                  MapFileName=NAME+'.ted', PreviewLoadingTextureName=NAME+'.tga',
                  ServerObjectFileName=NAME+'_ALLIED_CTRL.sob', ArtServerObjectFileName=NAME+'_SHARED.sob',
                  PassabilityFilePrefix=NAME+'_SHARED', files=rows,
                  evidence={k:str(v) for k,v in views.items()})
    path = WORK/(candidate+'.json')
    if path.exists():
        private(path)
        check(json.loads(path.read_text()) == record, 'different handoff already present')
    else:
        with path.open('x') as stream:
            json.dump(record,stream,indent=2)
            stream.write('\n')
    print(path, digest(path))


def selected(candidate, checks):
    from clearance import safe
    from math import dist
    folder = WORK/'runs'/candidate/'maps'
    verify(folder,TERRAIN[candidate])
    points = []
    for image, (xyz, pin) in checks.items():
        check(digest(image)==pin, 'recheck XYZ and type: '+str(image))
        xy = xyz[:2]
        values = distances(folder,xy)
        print(xyz,{k:round(v,1) for k,v in values.items()})
        safe(values)
        check(all(dist(xy,p)>500 for p in points), 'overlapping visual buffers')
        points.append(xy)
    check(len(points)==4 and sum(x>0 and y>0 for x,y in points)==2 and
          sum(x<0 and y<0 for x,y in points)==2,'need two separated pairs')


# Manual transcription of the reopened Object Control panel. Pin original frames,
# not crops or OCR; re-review if a session is replaced.
CENSUS = {
    'a': ((6521,4938,257), '55f9f351539bb51e918f28efea52d1767d89989c10ca80aba02ff6c82e187216'),
    'b': ((6390,5605,253), '0f6061a11f33ed7eb5902967e41d563a2a7ddd5e13a8198f89dee81577501db7'),
    'd': ((-4559,-5925,253), '91fe205c13c9137d195563db8d64bde3f1d7f1000a1a62c0fcc60a7b882f16b0'),
    'e': ((-4268,-5422,253), 'de0261c57d318a6a7c009b8f76bc69187a4ebeaef6cb755f6e6d0e62f2c3057e'),
}


def check_save():
    writer = session('pair8','save-prime','original')
    reader = session('census8','pairs','pair8')
    selected('pair8',{reader/(name+'.png'):record for name,record in CENSUS.items()})
    print(inventory('pair8')[0])
    return dict(writer=writer,census=reader)


if __name__ == '__main__':
    os.umask(0o077)
    views = check_save()
    views.update(east=session('east8','east','pair8'), west_missed=session('west8','west','pair8'),
                 control=session('ground0','crossground','original'))
    receipt('pair8',views)
