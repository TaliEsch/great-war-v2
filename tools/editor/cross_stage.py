"""Private Bellicourt skirmish smoke root. No archive, installation or game launch."""
import csv
from copy import deepcopy
import io
import json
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
from verify import ROOT, WORK
from fort_grid import endpoints, dimensions, PHASES, BASE, SRC

sys.path.insert(0, str(ROOT/'tools'))
from package import snapshot, git, selector

LUA = 'Data/luaversions/current/lua/'
CONTROL = 'V2_BELLICOURT_00_ALLIED_CTRL'
NAMES = ('V2 | Bellicourt: Three approaches',
         'Skirmish. Allies start west with the station. Central Powers hold the village and the southern crossing. '
         'Only one road spans the cut. Watch your reserves when a point changes hands. The optional layout requests two basic trenches per route.')


def layouts(view):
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
        for y, color in zip((8420,-1180,-9180),colors,strict=True):
            tip = (x+480*advance,y)
            for sign, (number,angle) in zip((-1,1),variants,strict=True):
                centre = (x,y+sign*800)
                assert (x%960,centre[1]%1600) in PHASES
                tail = (x-480*advance,y+sign*1600)
                assert set(endpoints(centre,angle,size,'grid')) == {tip,tail}
                # Manual pp.72-75: midpoint eligibility vs whole protected run.
                # The exposed end on the eastern deck is near a colour seam.
                for k in range(9):
                    xy = (tip[0]-advance*120*k,y+sign*200*k)
                    assert (patch(movement,*xy,2)==(0,255,0)).all(), xy
                    assert (patch(regions,*xy,0 if k==8 else 2)==color).all(), xy
                rows.append('    {ObjectType="%s_0%d", Position={X=%d, Y=%d}, Facing=%s},' %
                            (BASE,number,*centre,angle))
        data = ('\n'.join(rows)+'\n}\n').encode('ascii')
        for suffix in ('','_PLAYER'):
            yield LUA+'TrenchTemplates/'+TITLE+'_TMP_'+key+'_000'+suffix+'.lua', data


def register(files):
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
        root.append(entry)
    def meta(root):
        root.find('ModInfo/VersionLow').text = '4'
        root.find('ModInfo/Description').text = 'PRIVATE SMOKE ONLY. Bellicourt, Belleau Wood and Cambrai. English.'
    edit('TheGreatWar_Mod.xml',meta)
    edit('Data/XML/V2_Fields.xml',card)
    key = 'Data/Text/V2.csv'
    data = io.StringIO(newline='')
    writer = csv.writer(data,quoting=csv.QUOTE_ALL)
    writer.writerows(csv.reader(io.StringIO(files[key].decode('utf-16'))))
    for suffix,line in zip(('', '_DESC'),NAMES,strict=True):
        writer.writerow(['TEXT_'+TITLE+suffix,'','']+[line]*20)
    files[key] = data.getvalue().encode('utf-16')


def stage():
    os.umask(0o077)
    require(__debug__ and PRIVATE.resolve()==PRIVATE and not PRIVATE.stat().st_mode & 0o077,'private root')
    require(not git('status','--porcelain','--untracked-files=all','--','tools','mod'), 'commit tools and mod first')
    rev = git('rev-parse','HEAD').decode().strip()
    files = {k[3:]:v for k,v in snapshot(rev).items() if k.startswith('V2/')}
    register(files)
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
    files.update(layouts(view))
    files[LUA+'MapScripts/'+TITLE+'.lua'] = Path(__file__).with_name(TITLE+'.lua').read_bytes()
    assert len(files)==21
    out = Path(tempfile.mkdtemp(prefix='smoke-',dir=PRIVATE))
    folder = out/'V2'
    print('private stage:',folder,flush=True)
    for name,data in files.items():
        path = folder/name
        path.parent.mkdir(parents=True,exist_ok=True)
        with path.open('xb') as f:
            f.write(data)
    selector(folder, WORK/'game', crossing=True)
    subprocess.run([sys.executable,'-B','tools/lua/check.py','--mod-root',folder,'--crossing'],cwd=ROOT,check=True)
    assert {str(p.relative_to(folder)):p.read_bytes() for p in folder.rglob('*') if p.is_file()} == files
    checks = ''.join(f'{digest(data)}  V2/{k}\n' for k,data in sorted(files.items()))
    (out/'SHA256SUMS').write_text(checks)
    (out/'SOURCE').write_text(rev+'\n')
    print('Unverified game, no install. SHA256SUMS',digest(checks.encode()))


if __name__=='__main__':
    stage()
