"""Reconcile immutable inputs, editor traces, physical pixels and saved XML."""
import json
import os
from pathlib import Path
import re
import sys

from PIL import Image

from gate import PIN, ROOT, WORK, STEM, check, digest, local, overlay
from isolate import inputs

sys.path.insert(0,str(ROOT))
from tools.bourlon2.terrain import check as geometry
from tools.fields import intake, relief


def evidence(tag, recipe):
    check(re.fullmatch('[a-zA-Z0-9_-]+',tag), 'bad tag')
    run = WORK/'runs'/tag
    local(run,True)
    variant,steps = inputs(recipe)
    before = overlay(variant)
    for name in ('overlay','complete','steps','console'):
        local(run/name)
    check((run/'overlay').read_text()==variant+'\n'+before and (run/'complete').read_text()==before,
          'unconfirmed overlay')
    check((run/'steps').read_text()==steps, 'recipe mismatch')
    lines = (run/'console').read_text(errors='replace').splitlines()
    check('read-only Data and Custom_Maps, cpu0 nice19 lp1' in lines and
          'closing private session None' in lines, 'incomplete session')
    temps = [int(line.split()[2]) for line in lines if line.startswith('Tctl ')]
    check(0<min(temps) and temps[0]<62000 and max(temps)<85000, 'unsafe Tctl')
    commands = [line.split(' ',1) for line in lines if re.match(r'^\d+\.\d+ ',line)]
    check([line for t,line in commands]==steps.splitlines(), 'driver trace mismatch')
    screen = (1600,1600 if steps.startswith('tall\n') else 1050)
    for _,line in commands:
        op,*a = line.split()
        if op not in ('snap','expect'):
            continue
        image = run/(a[0]+'.png')
        tree = image.with_suffix('.txt')
        local(image)
        local(tree)
        title = ' '.join(a[1:]) if op=='expect' else f'{STEM}.ted - {STEM}_SHARED.sob'
        check('"'+title+('"' if title in ('Open','Save As') else ' Build: 0.204.822194 - DX11 - TerrainEditor"') in tree.read_text(), 'window '+a[0])
        with Image.open(image) as im:
            check(im.size==screen and im.mode=='RGB' and im.format=='PNG', 'wrong display')
            im.verify()
    return run,dict(seconds=float(commands[-1][0]), start_mC=temps[0],peak_mC=max(temps),
                    samples=len(temps), manifest=PIN, hashes={p.name:digest(p) for p in sorted(run.iterdir()) if p.is_file()})


def heights(png):
    ground,actual,pixel,errors = relief.transfer(STEM,png)
    files = {str(p.relative_to(WORK/'checkpoint')):p.read_bytes()
             for p in (WORK/'checkpoint/Data').rglob('*.sob')}
    report = intake.inspect(STEM,files)
    check(not report['review'],'role review required')
    from skirmish import parse_sob
    design,_ = geometry('saddles')
    targets = {r['role']:r['xy'] for r in design.values() if r['role']!='survey anchor only; do not place'}
    table=[]
    for name,data in sorted(files.items()):
        rows = parse_sob(Path(name),data)[1]['objects']
        check(len(rows)==(20 if name.endswith('_SHARED.sob') else 10),'object count')
        by_id = {row['id']:row for row in rows}
        for row in rows:
            x,y,z = row['xyz']
            if row['type']!='SPAWNER':
                check((x,y)==tuple(targets.pop(row['name'])), 'anchor moved '+row['name'])
                if row['parent']:
                    check(by_id[row['parent']]['xyz'][:2]==[x+75,y+75],'flag drift')
            c,r = pixel(x,y)
            check(0<=c<683 and 0<=r<838, 'off grid')
            dz = float(abs(z-ground[r,c]))
            check(dz<.02,'saved height drift '+row['name'])
            table.append(dict(id=row['id'],name=row['name'],xyz=row['xyz'],pixel=[c,r],
                              object_error=dz,export_error=float(abs(z-actual[r,c]))))
    check(not targets and len(table)==30,'incomplete placements')
    return dict(pixel_count=ground.size,byte_mae=errors[0],byte_max=errors[1],
                object_max=max(row['object_error'] for row in table),
                export_object_max=max(row['export_error'] for row in table),objects=table)


def bank(tag):
    run,record = evidence(tag,'height')
    source = run/'out.png'
    local(source)
    raw = source.read_bytes()
    record.update(heights(raw))
    record.update(run=str(run),bytes=len(raw))
    out = WORK/'height'
    out.mkdir()
    sealed = out/'out.png'
    sealed.write_bytes(raw)
    check(digest(sealed)==record['hashes']['out.png'],'copy changed')
    proof = out/'proof.json'
    proof.write_text(json.dumps(record,indent=2)+'\n')
    for p in (sealed,proof):
        local(p)
        p.chmod(0o400)
        print(p,p.stat().st_size,digest(p))
    out.chmod(0o500)
    print({k:v for k,v in record.items() if k not in ('objects','hashes')})


if __name__=='__main__':
    os.umask(0o077)
    bank(*sys.argv[1:])
