"""Summarise W14 probes; never interpret pressure allowances as seconds."""
import json
from pathlib import Path
import sys


def show(mode):
    root=Path(__file__).resolve().parent/'private/work'
    path=root/('sparse' if mode=='control' else 'wood')
    def read(model,radius):
        return json.loads((path.with_name(path.name+'-survey')/f'{mode}-{model}-{radius}.json').read_text())
    for model in ('mesh','grid'):
        print(mode,model)
        for case,rows in read(model,'full').items():
            print('full separation',case,{g:r['bypass']['multiple'] if r['bypass'] else None for g,r in rows.items()})
        for radius in (0,1800,2200,2600):
            data=read(model,radius)
            comparisons=[]
            for g,loss in data['lost'].items():
                before=data['opening'][g]
                after=loss['race']
                trade=min(loss['trade'].values())
                comparisons.append((g,*before,*after,round(after[0]/before[0],3),trade,
                                    ''.join(c[0] for c in loss['choices'])))
            print(radius,comparisons)
            if radius==2200:
                print('paired',data['role'])
                print('attacks', [(g,v['start'],v['cost'],None if not v['bypass'] else
                      (v['bypass']['start'],v['bypass']['cost'],v['bypass']['multiple'],v['bypass']['shared']))
                      for g,v in data['attacks'].items()])
                print('post-transfer bypasses', {g:[a['bypass']['multiple'] if a['bypass'] else None
                     for a in row['attacks'].values()] for g,row in data['lost'].items()})
                print('staging',data['response'])


if __name__=='__main__':
    for key in sys.argv[1:]:
        show(key)
