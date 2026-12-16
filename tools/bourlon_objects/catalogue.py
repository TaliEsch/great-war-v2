"""Scope the shipped dictionary separately from the editor's Objects list."""
from collections import Counter
import json
import re
from xml.etree import ElementTree as ET

from gate import WORK, check, digest, local

XML = WORK/'xml'
# Broad, deliberately includes false matches like street and wooden.
WORDS = re.compile(r'tree|wood|forest|orchard|grove|copse|thicket|shrub|bush|hedge|foliage|'
                   r'pine|oak|poplar|birch|beech|elm|willow|spruce|maple|vegetation|arbor|cluster', re.I)


def inventory():
    local(XML,True)
    index = XML/'GameObjectFiles.xml'
    local(index)
    files = {str(p.relative_to(XML)).lower():p for p in XML.rglob('*.xml')}
    entries = [node.text.strip().replace('\\','/').lower() for node in ET.parse(index).findall('File')]
    missing = sorted(set(entries)-files.keys())
    check(not missing,'missing: '+str(missing))
    hashes = {index.name:digest(index)}
    hits = []
    counts = Counter()
    for key in sorted(set(entries)):
        p = files[key]
        local(p)
        name = str(p.relative_to(XML))
        hashes[name] = digest(p)
        root = ET.parse(p)
        for obj in root.iter('ObjectTypeClass'):
            attrs = {k.lower():v for k,v in obj.attrib.items()}
            typ = attrs['name']
            kind = attrs.get('classification','unspecified')
            counts[kind] += 1
            # Inspect also the asset references, but never treat them as a list of types.
            assets = {n.text.strip() for n in obj.iter() if n.text and
                      (n.tag=='AssetName' or n.text.strip().lower().endswith('.alo'))}
            if any(WORDS.search(s) for s in (typ,attrs.get('variant',''),*assets)):
                hits.append(dict(file=name,name=typ,kind=kind,variant=attrs.get('variant'),
                                 components=[n.tag for n in obj],assets=sorted(assets)))
    return dict(hashes=hashes,references=len(entries),counts=counts,hits=hits)


if __name__=='__main__':
    results = inventory()
    hits = results['hits']
    print(results['references'],len(results['hashes'])-1,sum(results['counts'].values()),len(hits))
    print(Counter(x['kind'] for x in hits))
    for row in hits:
        if row['kind']!='Decoration':
            print(row['kind'],row['name'])
    with (WORK/'dictionary.json').open('x') as f:
        json.dump(results,f,indent=2)
