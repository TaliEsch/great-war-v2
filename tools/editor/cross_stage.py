"""Private Bellicourt skirmish smoke root. No archive, installation or game launch."""
import argparse
import csv
from copy import deepcopy
import io
import json
from math import dist
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

from cross_bundle import inventory, PRIVATE, TITLE, OUTPUT, digest, require
from bundle import patch, screen
from smoke_card import artwork
from verify import ROOT, WORK
from fort_grid import endpoints, dimensions, PHASES, BASE, SRC

sys.path.insert(0, str(ROOT/'tools'))
from package import snapshot, git, selector, archive_check

LUA = 'Data/luaversions/current/lua/'
CONTROL = 'V2_BELLICOURT_00_ALLIED_CTRL'
NAMES = ('V2 | Bellicourt: Three approaches',
         'Skirmish. Allies start west with the station. Central Powers hold the village and the southern crossing. '
         'Only one road spans the cut. Watch your reserves when a point changes hands. The optional layout requests two basic trenches per route.')


# Ordered N / village / S, with a separate return bend in each central sector.
# The west station strip is narrow and the east command is recessed. Never
# reflect the coordinates blindly: different banks have different boundaries.
EXTRA = {
    'SOUTH': [(0,-9580,8420), (1,-5740,3620), (1,-8140,-5180), (2,-6700,-9180), (2,-9580,-9180)],
    'NORTH': [(0,8660,8420), (1,7700,5220), (1,8180,-5180), (2,6740,-9180), (2,9620,-9180)],
}
PLOTS = [(-4860,-5250), (6000,5300), (-7650,7810)]


def layouts(view, depth=False):
    size = dimensions()[BASE]
    obj = ET.parse(SRC/'xml/Objects/Prototype_Test/Trench_Firing_Basic.xml').find('ObjectTypeClass')
    assert obj.findtext(".//Entry[Key='TacticalPrice']/Value/OverrideValue") == '2'
    assert obj.findtext('StructureConstructionComponent/InitialPrice') == '2'
    assert obj.findtext('StructureConstructionComponent/DeductInitialPriceOnPlacement') == 'true'
    def image(name, bounds):
        with Image.open(view/(name+'.png')) as im:
            return np.asarray(im.convert('RGB').crop(bounds))
    regions = image('regions', (104,521,410,898))
    movement = image('movement', (101,369,413,754))
    west, east = (18,92,40), (0,121,121)
    for key, x, advance, colors, variants in [
            ('SOUTH', -4780, 1, [(181,230,29),west,west], [(1,329.05499267578),(2,30.945068359375)]),
            ('NORTH', 4820, -1, [east,east,(94,72,0)], [(5,210.98901367188),(4,149.0110168457)])]:
        rows = ['return {']
        pairs = [(i,x,y) for i,y in enumerate((8420,-1180,-9180))]
        if depth:
            pairs += EXTRA[key]
        command = (-8620,-380) if key=='SOUTH' else (8180,420)
        centres, runs = [], []
        for lane, x, y in pairs:
            color = colors[lane]
            points = []
            tip = (x+480*advance,y)
            for sign, (number,angle) in zip((-1,1),variants,strict=True):
                centre = (x,y+sign*800)
                assert min(dist(centre,p) for p in PLOTS)>1250, centre
                assert all(dist(centre,c)>1500 for c in centres), centre
                centres.append(centre)
                assert (x%960,centre[1]%1600) in PHASES
                tail = (x-480*advance,y+sign*1600)
                assert set(endpoints(centre,angle,size,'grid')) == {tip,tail}
                # Manual pp.72-75: midpoint eligibility vs whole protected run.
                # The exposed end on the eastern deck is near a colour seam.
                for k in range(9):
                    xy = (tip[0]-advance*120*k,y+sign*200*k)
                    assert abs(xy[0])<11390 and abs(xy[1])<14490 and dist(command,xy)>2800, xy
                    assert all(dist(xy,p)>800 for p in runs), xy
                    points.append(xy)
                    assert (patch(movement,*xy,2)==(0,255,0)).all(), xy
                    assert (patch(regions,*xy,0 if k==8 else 2)==color).all(), xy
                rows.append('    {ObjectType="%s_0%d", Position={X=%d, Y=%d}, Facing=%s},' %
                            (BASE,number,*centre,angle))
            # Keep a physical break between adjacent pairs, not between joined halves.
            runs.extend(points)
        assert len(centres)==(16 if depth else 6)
        data = ('\n'.join(rows)+'\n}\n').encode('ascii')
        for suffix in ('','_PLAYER'):
            yield LUA+'TrenchTemplates/'+TITLE+'_TMP_'+key+'_000'+suffix+'.lua', data


def register(files, depth=False, solo=False):
    def edit(key, fn):
        root = ET.fromstring(files[key])
        fn(root)
        ET.indent(root)
        files[key] = ET.tostring(root, encoding='utf-8', xml_declaration=True)+b'\n'
    def card(root):
        assert OUTPUT == CONTROL and len(root)==2
        entry = deepcopy(root[1])
        entry.set('Name', TITLE)
        for field, value in {
            'LocationNameTextID':'TEXT_'+TITLE, 'LocationDescriptionTextID':'TEXT_'+TITLE+'_DESC',
            'LuaMapScriptName':'lua\\MapScripts\\'+TITLE+'.lua', 'MapFileName':TITLE+'.ted',
            'ServerObjectFileName':OUTPUT+'.sob', 'ArtServerObjectFileName':TITLE+'_SHARED.sob',
            'PassabilityFilePrefix':TITLE+'_SHARED', 'PreviewLoadingTextureName':TITLE+'.tga',
            'RandomLoadingTextIDs/Entry':'TEXT_'+TITLE+'_DESC', 'MapFlagPosition/X':'197',
            'MapFlagPosition/Y':'381'}.items():
            entry.find(field).text = value
        if solo:
            del root[:]
        root.append(entry)
    def meta(root):
        root.find('ModInfo/VersionLow').text = '4'
        fields = 'Bellicourt' if solo else 'Bellicourt, Belleau Wood and Cambrai'
        pieces = 16 if depth else 6
        root.find('ModInfo/Description').text = f'PRIVATE SMOKE ONLY. {fields}. Bellicourt layout: {pieces} pieces. English.'
    files['TheGreatWar_Mod.jpg'] = artwork(depth, solo)
    edit('TheGreatWar_Mod.xml',meta)
    edit('Data/XML/V2_Fields.xml',card)
    key = 'Data/Text/V2.csv'
    data = io.StringIO(newline='')
    writer = csv.writer(data,quoting=csv.QUOTE_ALL)
    rows = list(csv.reader(io.StringIO(files[key].decode('utf-16'))))
    writer.writerows(rows[:1] if solo else rows)
    labels = NAMES
    if depth:
        labels = (NAMES[0], NAMES[1].replace('two basic trenches per route.',
                  '16 basic trenches: four north, six centre, six south.'))
    for suffix,line in zip(('', '_DESC'),labels,strict=True):
        writer.writerow(['TEXT_'+TITLE+suffix,'','']+[line]*20)
    files[key] = data.getvalue().encode('utf-16')


def autumn_field(files, depth):
    from scenery import reviewed
    inventory, view = reviewed()
    updated = files.copy()
    for row in inventory:
        data = Path(row['source']).read_bytes()
        require(digest(data) == row['sha256'], 'changed survey input')
        updated[row['target']] = data
    updated.update(layouts(view, depth))
    verify_repaint(files, updated)
    key = 'TheGreatWar_Mod.xml'
    meta = ET.fromstring(updated[key])
    desc = meta.find('ModInfo/Description')
    desc.text = desc.text.replace('Bellicourt layout:', 'Autumn layout:')
    updated[key] = ET.tostring(meta, encoding='utf-8', xml_declaration=True)+b'\n'
    require('Autumn layout:' in desc.text, 'missing trial label')
    return updated


def verify_repaint(control, updated):
    require(control.keys() == updated.keys(), 'changed file list')
    changes = {key:digest(data) for key, data in updated.items() if control[key] != data}
    require(changes == {
        'Data/Art/Maps/'+TITLE+'.ted': '25c42fef6fd4ea89d084f85a733f6c5b7b553300a5b9bfea32de8af59ca5959f',
        'Data/Art/Textures/SRGB/'+TITLE+'.tga': '098dfa7938ee2b922e205f10cae954608ddc8fa45b87cbb2343165cf2f5ee448',
    }, 'not the reviewed pair of autumn files')


def stage(depth=False, solo=False, archive=False, autumn=False, observe=False):
    if observe and (not solo or archive or autumn or depth):
        raise ValueError('observe requires the single six-piece control only, never archive')
    if autumn and (archive or not solo):
        raise ValueError('autumn needs --solo, no archive')
    if archive and (not solo or depth):
        raise ValueError("only the single six-piece field has an archive guide")
    os.umask(0o077)
    require(__debug__ and PRIVATE.resolve()==PRIVATE and not PRIVATE.stat().st_mode & 0o077,'private root')
    require(not git('status','--porcelain','--untracked-files=all','--','tools','mod'), 'commit tools and mod first')
    rev = git('rev-parse','HEAD').decode().strip()
    files = {k[3:]:v for k,v in snapshot(rev).items() if k.startswith('V2/')}
    register(files, depth, solo)
    if solo:
        for module in ('V2_BELLEAU','V2_CAMBRAI','V2_Field'):
            del files[LUA+'MapScripts/'+module+'.lua']
    record = (PRIVATE/'crossing.json').read_bytes()
    assert digest(record)=='9c0b8116a85cda9b810542db0915dae20c5362f57b24d0b6a40fbde4c69d3d09'
    manifest = json.loads(record)
    assert manifest['files']==inventory() and manifest['stem']==TITLE
    view = screen('swground','crossground',PRIVATE)
    assert manifest['evidence']['shared']==str(view)
    for item in manifest['files']:
        data = Path(item['source']).read_bytes()
        assert digest(data)==item['sha256']
        files[item['target']] = data
    files.update(layouts(view, depth))
    files[LUA+'MapScripts/'+TITLE+'.lua'] = Path(__file__).with_name(TITLE+'.lua').read_bytes()
    assert len(files)==(18 if solo else 21)
    prefix = ('solo-' if solo else '') + ('depth-' if depth else 'smoke-')
    if observe:
        # Keep the private probe out of the released descriptor and all other roots.
        control = ''.join(f'{digest(data)}  V2/{k}\n' for k,data in sorted(files.items()))
        require(digest(control.encode())=='8979866748a3cc6c91738f6627d0ded8236bd53992a832a845c1e56e6d133460',
                'not the reviewed 18-file field')
        files[LUA+'MapScripts/'+TITLE+'.lua'] += Path(__file__).with_name('check_start.lua').read_bytes()
        prefix = 'observe-' + prefix
    if autumn:
        files = autumn_field(files, depth)
        prefix = 'autumn-' + prefix
    out = Path(tempfile.mkdtemp(prefix=prefix,dir=PRIVATE))
    folder = out/'V2'
    print('private stage:',folder,flush=True)
    def validate(folder):
        selector(folder, WORK/'game', crossing=True, solo=solo)
        subprocess.run([sys.executable,'-B','tools/lua/check.py','--mod-root',folder,'--solo' if solo else '--crossing'],cwd=ROOT,check=True)
    if archive:
        payload = {'V2/'+name:data for name,data in files.items()}
        def sums():
            return ''.join(f'{digest(data)}  {k}\n' for k,data in sorted(payload.items())).encode('ascii')
        require(digest(sums())=='8979866748a3cc6c91738f6627d0ded8236bd53992a832a845c1e56e6d133460',
                'not the reviewed 18-file field')
        payload['INSTALL.md'] = git('show',rev+':docs/BELLICOURT.md')
        payload['REVISION.txt'] = (rev+'\n').encode('ascii')
        payload['SHA256SUMS'] = sums()
        archive_check(payload,out,f'V2-Bellicourt-private-{rev[:12]}.zip',validate)
        return
    for name,data in files.items():
        path = folder/name
        path.parent.mkdir(parents=True,exist_ok=True)
        with path.open('xb') as f:
            f.write(data)
    validate(folder)
    assert {str(p.relative_to(folder)):p.read_bytes() for p in folder.rglob('*') if p.is_file()} == files
    checks = ''.join(f'{digest(data)}  V2/{k}\n' for k,data in sorted(files.items()))
    (out/'SHA256SUMS').write_text(checks)
    (out/'SOURCE').write_text(rev+'\n')
    print('Unverified game, no install. SHA256SUMS',digest(checks.encode()))


if __name__=='__main__':
    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument('--solo', action='store_true', help='only the real field; omit both studies and bonus code')
    parser.add_argument('--depth', action='store_true', help='second, longer layout instead of first smoke control')
    parser.add_argument('--archive', action='store_true', help='internal trial with its own guide; requires --solo')
    parser.add_argument('--autumn', action='store_true', help='trial on the repainted ground; requires --solo')
    parser.add_argument('--observe', action='store_true', help='private first-deployment diagnostic only; requires --solo')
    stage(**vars(parser.parse_args()))
