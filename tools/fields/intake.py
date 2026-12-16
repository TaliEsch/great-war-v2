"""Ordinary field intake. Authenticate files before touching a worker export.

No dispatch to an editor, no activation. Run from repo root. Never guess a
worker path or digest: the caller supplies reviewed, pinned handoff metadata.
"""
import hashlib
import json
import os
from pathlib import Path
import stat
import sys
import tempfile

from tools.bellicourt.stage import directory
from .deploy import WAIST, BOURLON

ROOT = Path(__file__).resolve().parents[2]


def targets(stem):
    if stem not in (WAIST,BOURLON):
        raise ValueError('unreviewed stem')
    return {f'Data/Art/Maps/{stem}.ted', f'Data/Art/Textures/SRGB/{stem}.tga'} | {
        f'Data/Art/Maps/{folder}/{stem}_{layer}.{ext}'
        for ext,folder in [('sob','ServerObjects'),('cpd','Passability'),('gpd','Passability')]
        for layer in ['ALLIED_CTRL','SHARED']}


def require(ok,what):
    if not ok:
        raise ValueError(what)


def fetch(root, path, size, digest):
    path = Path(path)
    require(path.is_relative_to(root) and '..' not in path.parts,'outside authorized drop')
    require(type(size)==int and 0<size<=100<<20,'size')
    with directory(path.parent) as folder:
        flags = os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK
        with os.fdopen(os.open(path.name,flags,dir_fd=folder),'rb') as f:
            s=os.fstat(f.fileno())
            require(stat.S_ISREG(s.st_mode) and s.st_uid==os.getuid() and s.st_nlink==1 and s.st_size==size,
                    'not a private single file of expected size')
            data=f.read(size+1)
    require(len(data)==size and hashlib.sha256(data).hexdigest()==digest,'content drift')
    return data


def collect(stem, root, manifest, size, digest):
    with directory(root) as folder:
        s=os.fstat(folder)
        require(s.st_uid==os.getuid() and not s.st_mode&0o077, 'need private parent')
    doc = json.loads(fetch(root, manifest, size, digest))
    pending=targets(stem)
    files={}
    for row in doc['files']:
        name=row['target']
        require(name in pending and Path(row['source']).name==Path(name).name,'unexpected field file')
        pending.remove(name)
        files[name]=fetch(root,row['source'],row['bytes'],row['sha256'])
    require(not pending,'missing field files')
    return files


# Saved editor order, not a rule about every skirmish. The two unused
# rows in Bourlon shift every swatch from German 01 through German Home.
SECTORS = {'A':'Allied_01', 'B':'Allied_02', 'C':'Allied_03',
           'X':'German_01', 'Y':'German_02', 'Z':'German_03',
           'S':'Allied_Home', 'N':'German_Home'}
ROWS = {WAIST:'ABXYSN', BOURLON:'ABCXYZSN'}


def territory_rows(stem,root):
    require(stem in ROWS, 'unknown territory list')
    expected = ROWS[stem]
    entries = root.findall('.//Chunk[@Name="TERRAIN_REGION_INSTANCE_CHUNK"]')
    labels = 'Chunk[@Name="TERRAIN_REGION_INSTANCE_NAME"]'
    bits = 'MicroChunk[@Name="TERRAIN_REGION_INSTANCE_BITINDEX_MC"]'
    require(len(entries)==len(root.findall('.//'+labels))==len(root.findall('.//'+bits))==len(expected),
            'wrong territory count')
    for i,(key,row) in enumerate(zip(expected,entries),20):
        names = row.findall(labels+'/*')
        slots = row.findall('Chunk[@Name="TERRAIN_REGION_INSTANCE_VARIABLES_CHUNK"]/'+bits+'/*')
        require(len(names)==len(slots)==1 and names[0].tag=='String' and slots[0].tag=='Int32'
                and names[0].text=='Capturable_Region_'+SECTORS[key] and slots[0].text==str(i),
                f'unexpected territory {key} at index {i}')


def inspect(stem,files):
    """Read actual editor object lists, not a generated JSON reconstruction."""
    sys.path.insert(0,str(ROOT/'tools/maps'))
    from skirmish import inspect as roles, parse_sob
    def pair(layer):
        key=f'Data/Art/Maps/ServerObjects/{stem}_{layer}.sob'
        return parse_sob(Path(key),files[key])
    shared = pair('SHARED')
    territory_rows(stem,shared[0])
    return roles(stem,pair('ALLIED_CTRL'),shared)


def receive(stem, root, manifest, size, digest):
    os.umask(0o077)
    files=collect(stem,root,manifest,size,digest)
    private=ROOT/'work'
    with directory(private) as folder:
        s=os.fstat(folder)
        require(s.st_uid==os.getuid() and not s.st_mode&0o077, 'unsafe work')
    receipt=Path(tempfile.mkdtemp(prefix=stem+'-',dir=private))
    print('Private field copy, not registered:',receipt,flush=True)
    index=[]
    for name,data in sorted(files.items()):
        dest=receipt/name
        dest.parent.mkdir(parents=True,exist_ok=True)
        with dest.open('xb') as f:
            f.write(data)
        sha=hashlib.sha256(data).hexdigest()
        require(fetch(receipt,dest,len(data),sha)==data, 'short copy')
        index.append(dict(source=str(dest),target=name,bytes=len(data),sha256=sha))
    result=inspect(stem,files)
    record=dict(input_sha256=digest,stem=stem,files=index,objects=result)
    with (receipt/'receipt.json').open('x') as out:
        json.dump(record,out,sort_keys=True,indent=2)
        out.write('\n')
    print('receipt:',hashlib.sha256((receipt/'receipt.json').read_bytes()).hexdigest())
    print(json.dumps(result,indent=2))
    require(not result['review'],'manual review required')
    return receipt


if __name__=='__main__':
    import argparse
    p=argparse.ArgumentParser(allow_abbrev=False,description=__doc__)
    p.add_argument('stem',choices=[WAIST,BOURLON])
    p.add_argument('root',type=Path)
    p.add_argument('manifest',type=Path)
    p.add_argument('size',type=int)
    p.add_argument('digest')
    receive(**vars(p.parse_args()))
