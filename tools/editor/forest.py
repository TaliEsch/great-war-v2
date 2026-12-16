"""Proof stand only. Write no editor format; copy reviewed files to a fresh directory."""
if __name__ == '__main__' and not __package__:
    from _cli import as_module
    as_module(__file__)

import os
from pathlib import Path

from tools.editor.crossing import create, PRIVATE, digest, require
from tools.editor.scenery import visual_files
from tools.twwf.screen import rim as border, brush, movement, paired


TED = '25c42fef6fd4ea89d084f85a733f6c5b7b553300a5b9bfea32de8af59ca5959f'


def scratch(write=False, label='forest'):
    require(label in ('forest','pocket'), 'unknown stand')
    folder = PRIVATE/label
    require(folder.resolve() == folder and not PRIVATE.stat().st_mode & 0o077, 'unsafe private path')
    entries = visual_files()
    if write:
        folder.mkdir(mode=0o700)
    require(folder.is_dir() and not folder.stat().st_mode & 0o077, 'need private stand overlay')
    for item in entries:
        src = Path(item['source'])
        if src.suffix == '.tga':
            continue
        expected = TED if src.suffix == '.ted' else item['sha256']
        require(item['sha256'] == expected, 'wrong terrain')
        target = folder/src.name
        if write:
            create(target, src.read_bytes())
        require(target.resolve() == target and target.is_file() and target.stat().st_nlink == 1
                and digest(target.read_bytes()) == expected, 'unreviewed source '+src.name)
    return folder



def region_change(old, new):
    """Require exactly one editor-produced region payload change; never interpret it."""
    tag = b'<Chunk Name="TERRAIN_REGION_BITS_DATA_64_CHUNK" Id="8032016">'
    def parts(xml):
        require(xml.count(tag) == 1, 'missing unique region data')
        head, rest = xml.split(tag)
        marker, start, raw = rest.partition(b'<Raw>')
        payload, end, tail = raw.partition(b'</Raw>')
        require(start and end and not marker.strip() and payload and b'<' not in payload, 'region field')
        return (head,marker,tail), payload
    a, before = parts(old)
    b, after = parts(new)
    require(a == b and len(before) == len(after) and before != after, 'unexpected region XML drift')


def exclusive_layer(folder, layer='FOREST'):
    """The original TED, control and shared layers must survive Save As.

    Require the renamed XML to differ only where the editor records its
    name (plus the region payload in the POCKET experiment). Treat the
    two new native passability files as opaque, not a test
    of the paint or the contexts. Those must be read back through the GUI.
    """
    from tools.editor.crossing import TITLE
    baseline = TITLE+'_SHARED'
    require(layer in ('FOREST', 'POCKET'), 'unexpected layer')
    saved = TITLE+'_'+layer
    originals = {TITLE+'.ted'} | {f'{TITLE}_{layer}.{ext}' for layer in
                                  ('SHARED','ALLIED_CTRL') for ext in ('sob','cpd','gpd')}
    names = {saved+'.'+ext for ext in ('sob','cpd','gpd')}
    require({p.name for p in folder.iterdir()} == originals|names, 'unexpected stand outputs')
    results = {}
    for name in sorted(names):
        path = folder/name
        require(path.resolve() == path and path.is_file() and path.stat().st_nlink == 1
                and 0 < path.stat().st_size <= 32<<20, 'unexpected export '+name)
        blob = path.read_bytes()
        if path.suffix == '.sob':
            source = (folder/(baseline+'.sob')).read_bytes()
            old = (baseline+'.sob').encode()
            require(source.count(old) == 1, 'unexpected internal name')
            reference = source.replace(old,name.encode())
            if layer == 'POCKET':
                region_change(reference, blob)
            else:
                require(blob == reference, 'unexpected shared XML drift')
        results[name] = digest(blob)
    return results


def overview(run, name):
    from PIL import Image
    import numpy as np
    with Image.open(run/(name+'.png')) as frame:
        require(frame.size == (1600,1600), 'expected private tall view')
        return np.asarray(frame.convert('RGB').crop((101,369,413,754)))


if __name__ == '__main__':
    import argparse
    os.umask(0o077)
    args = argparse.ArgumentParser()
    args.add_argument('--prepare', action='store_true')
    print(scratch(args.parse_args().prepare))
