"""Bind manual inspection of search results to the duplicate and XML inventory."""
from collections import Counter
import json
import sys

from PIL import Image

from bank import evidence
from catalogue import inventory
from gate import WORK, check, digest, local


def review(tag):
    run,record = evidence(tag,'objects')
    # Fixed build and resolution. Compare result rows, excluding headers,
    # scrollbar and input; inspect the actual words in the captures by eye.
    controls = {'MARKER_PLAYER_START','P_FARM_BARN_00_DESTROYABLE'}
    queries = [line[5:] for line in (run/'steps').read_text().split('snap search\n')[1].splitlines()
               if line.startswith('type ')]
    check(len(set(queries))==12 and controls<=set(queries), 'search count')
    results = {}
    for name in ['search']+['q_'+q for q in queries]:
        tree = (run/(name+'.txt')).read_text()
        check('"Search Tree"' in tree and '533x463+534+582' in tree,'search window '+name)
        with Image.open(run/(name+'.png')) as im:
            results[name] = im.crop((551,617,1034,932)).tobytes()
    blanks = {results['q_'+q] for q in queries if q not in controls}
    check(len(blanks)==1 and len(set(results.values()))==4,'review result rows')
    dictionary = WORK/'dictionary.json'
    local(dictionary)
    scan = inventory()
    check(scan == json.loads(dictionary.read_bytes()), 'dictionary changed')
    record.update(run=str(run),dictionary=digest(dictionary),
                  matches=Counter(r['kind'] for r in scan['hits']))
    print(record['seconds'],record['start_mC'],record['peak_mC'],record['samples'])
    print(record['dictionary'],record['matches'])
    for name,sha in record['hashes'].items():
        if name.endswith('.png'):
            print(name,sha)
    path = WORK/(tag+'-screens.json')
    if path.exists():
        local(path)
        check(path.read_text()==json.dumps(record,indent=2),'review receipt drift')
    else:
        with path.open('x') as f:
            json.dump(record,f,indent=2)
    print(path,digest(path))


if __name__=='__main__':
    review(*sys.argv[1:])
