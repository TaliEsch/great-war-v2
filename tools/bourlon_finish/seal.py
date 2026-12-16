"""Bind screenshots and private eight-file handoffs to actual Save As results."""
import hashlib
import os
import json
import shutil
import sys
from pathlib import Path
import numpy as np
from PIL import Image

from gate import checkpoint, digest, overlay
from bundle import (alignment, bands, check_objects, regions, screen, CTRL,
                    TITLE, WORK, MAPS, require, relief, preview, earth)
from field import VARIANT
from panels import read


def exclusive(layer):
    overlay(MAPS,WORK)
    old = TITLE+'_SPARSE.sob'
    new = TITLE+'_'+layer+'.sob'
    before = (MAPS/old).read_bytes()
    require(before.count(old.encode()) == 1 and
            before.replace(old.encode(),new.encode()) == (MAPS/new).read_bytes(),
            'shared XML drift '+layer)
    for ext in ('sob','gpd','cpd'):
        p = MAPS/(new[:-3]+ext)
        print(p.name,p.stat().st_size,digest(p),'same bytes as sparse:',
              digest(p)==digest(MAPS/(old[:-3]+ext)))


def run(tag, recipe):
    folder = screen(tag,recipe)
    require((folder/'overlay').read_text().strip() == VARIANT, 'wrong overlay')
    recorded = (folder/'digests').read_text()
    require(recorded == ''.join(digest(p)+'  '+p.name+'\n' for p in sorted(MAPS.iterdir()) if p.is_file()),
            'different inputs '+tag)
    return folder


def shots(folder, name, pane='movement'):
    path = folder/(name+'.png')
    with Image.open(path) as im:
        require(im.mode=='RGB' and im.size==(1600,1600),'not tall RGB')
    return np.asarray(read(path,pane))


def observations(h,g1,g2,s1,s2,baseline=None):
    relief(run(h,'heightcheck'))
    grids = [run(t,'grid')/'grid.png' for t in (g1,g2)]
    for path in grids:
        alignment(path)
    a,b = [run(t,'finalcheck') for t in (s1,s2)]
    # Exact RGB of the labels in the inspected ss pair. Equal overview
    # pixels alone would not detect a missed class change.
    labels = {'movement':'843bec013e73620c565b59216c47f663a4a56ce8ebb443a141589f4425ec1402',
              'vehicle':'05e2a7c5209a10a130f64b1a0f8d6ad8e253d63bcf0cde3288ff13095ea622ce'}
    folders = [a,b]
    if VARIANT == 'sparse':
        folders.append(run(baseline,'baseline'))
    for folder in folders:
        for name,expected in labels.items():
            with Image.open(folder/(name+'.png')) as im:
                require(hashlib.sha256(im.crop((100,794,206,817)).tobytes()).hexdigest()==expected,
                        'wrong movement class '+name)
        regions(folder/'regions.png')
        bands(shots(folder,'movement'))
    for name in ('movement','vehicle','regions'):
        pane = 'regions' if name=='regions' else 'movement'
        for other in folders[1:]:
            require(np.array_equal(shots(a,name,pane),shots(other,name,pane)),
                    'changed '+name+' '+other.name)
    require(np.array_equal(shots(a,'movement'),shots(a,'vehicle')), 'movement class view drift')
    return a, grids[0]


def write(out, sources, grid, shared):
    out.mkdir(mode=0o700)
    files=[]
    for path, folder in sources:
        target='Data/Art/'+folder+'/'+path.name
        dest=out/target
        dest.parent.mkdir(exist_ok=True,parents=True)
        shutil.copyfile(path,dest)
        require(digest(dest)==digest(path),'copy mismatch')
        files.append(dict(source=str(dest),target=target,bytes=dest.stat().st_size,sha256=digest(dest)))
    manifest=dict(battle='Bourlon Wood', date='1917-11-23/24', mode='skirmish', variant=VARIANT,
                  status='editor evidence only; not cleared for deployment, registration or play',
                  MapFileName=TITLE+'.ted', PreviewLoadingTextureName=TITLE+'.tga',
                  ServerObjectFileName=TITLE+'_'+CTRL+'.sob', ArtServerObjectFileName=TITLE+'_SHARED.sob',
                  PassabilityFilePrefix=TITLE+'_SHARED', files=files)
    for p in (grid,shared/'movement.png',shared/'regions.png',shared/'vehicle.png'):
        shutil.copyfile(p,out/p.name)
    path=out/'manifest.json'
    path.write_text(json.dumps(manifest,indent=2)+'\n')
    for p in [*out.rglob('*'),out]:
        p.chmod(0o500 if p.is_dir() else 0o400)
    print(path,path.stat().st_size,digest(path))


def seal(tags):
    exclusive('SHARED')
    for key in (CTRL,'SHARED'):
        check_objects(key)
    audit = WORK/(VARIANT+'-intake')
    review=json.loads((audit/'skirmish.json').read_text())
    require(not review['review'] and review['files']=={TITLE+'_'+s+'.sob':digest(MAPS/(TITLE+'_'+s+'.sob'))
                                                       for s in (CTRL,'SHARED')},'skirmish review')
    shared,grid=observations(*tags)
    if VARIANT=='sparse':
        # Fresh Save As regenerates GPD bytes; don't interpret binary
        # internals. Check size, XML, unchanged CPD and three GUI reopens.
        require((MAPS/(TITLE+'_SHARED.gpd')).stat().st_size ==
                (MAPS/(TITLE+'_SPARSE.gpd')).stat().st_size,'gpd size')
        require(digest(MAPS/(TITLE+'_SHARED.cpd'))==digest(MAPS/(TITLE+'_SPARSE.cpd')),'cpd')
        image, = [p for p in checkpoint(WORK/'checkpoint') if p.suffix=='.tga']
        mask=np.zeros((838,683),bool)
    else:
        from canopy import review_wood
        mask=review_wood(shared)
        image=audit/(TITLE+'.tga')
        preview(earth(),mask).save(image)
    with Image.open(image) as im:
        require(im.size==(1024,1024) and im.mode=='RGBA' and
                np.array_equal(np.asarray(im),np.asarray(preview(earth(),mask))),'preview mismatch')
    sources=[(MAPS/(TITLE+'.ted'),'Maps')]
    for layer in (CTRL,'SHARED'):
        for ext in ('sob','cpd','gpd'):
            sources.append((MAPS/f'{TITLE}_{layer}.{ext}','Maps/'+('ServerObjects' if ext=='sob' else 'Passability')))
    sources.append((image,'Textures/SRGB'))
    write(WORK/(VARIANT+'-transfer'),sources,grid,shared)


if __name__=='__main__':
    os.umask(0o077)
    if len(sys.argv)==2:
        exclusive(sys.argv[1])
    else:
        seal(sys.argv[1:])
