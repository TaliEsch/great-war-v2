"""Descriptive counts; never pool successes or infer a best response to a hidden rival."""
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path

from tools.sim.data import require
from tools.relief.model import choose
from .screen import PAIRS, TASKS


def explains(seat, pair, winner):
    target = choose(pair)[winner]
    away = 'S' if seat == 'central' else 'VB'
    first = next((p for p in away if p not in pair), away[0])
    rules = {target, winner, 'keep' if target in pair else 'switch'}
    if target == first:
        rules.add('away-first')
    return rules


def details(group):
    win = group['winners']['alt']
    comparisons = list(group['deltas'].values())
    beats_save = win != '?' and group['deltas'][win+'-save']['alt']['preferred'] == win
    reverse = set()
    for d in comparisons:
        if d['second'] == 'save' or win == '?' or d['alt']['preferred'] != win:
            continue
        other = d['second'] if d['first'] == win else d['first']
        if d['control']['preferred'] == d['both']['preferred'] == other:
            reverse.add(other)
    return win, beats_save, reverse


def audit(paths):
    base = {}
    rules = {}
    for path in paths:
        data = json.loads(Path(path).read_text())
        r = data['result']
        require(sha256(json.dumps(r, sort_keys=True).encode()).hexdigest() == data['sha256'], 'digest')
        require(r['tapes'] == 500 and len(r['cases']) == 8, 'unexpected run')
        print(r['seed'], r['variant'], round(data['seconds'], 3), data['sha256'][:16])
        actual = [c for c in r['cases'] if c['allied'] == 'S']
        for label, cells in [('all', [c['groups']['all'] for c in actual]),
                             ('clean', [c['groups']['clean_'+p] for c in actual for p in PAIRS]),
                             ('noB', [c['no_bridge'][p] for c in actual for p in PAIRS])]:
            print(label, {j: dict(Counter(g['winners'][j] for g in cells)) for j in TASKS},
                  'beat-save', sum(details(g)[1] for g in cells),
                  'reverse', sum(bool(details(g)[2]) for g in cells))
        for c in actual:
            for pair in PAIRS:
                key = c['human'], c['rival'], pair
                detail = details(c['groups']['clean_'+pair])
                if r['variant'] == 'base':
                    base.setdefault(key, {})[r['seed']] = detail
                    if detail[0] != '?':
                        hits = explains(key[0], pair, detail[0])
                        rules[key[0]] = rules.get(key[0], hits) & hits
    print('rules consistent with every supported base winner (empty evidence omitted)', rules)
    for key, blocks in sorted(base.items()):
        print(*key, ' '.join(f'{seed}:{w}{"+" if save else ""}' for seed, (w, save, _) in blocks.items()))
    if base and all(len(v) == 3 for v in base.values()):
        for seat in ('allied', 'central'):
            for pair in PAIRS:
                rows = [v for rival in 'SB' for v in base[seat, rival, pair].values()]
                ranks = {w for w, _, _ in rows}
                if '?' not in ranks and len(ranks) == 1 and all(b for _, b, _ in rows):
                    print('replicated', seat, pair, ranks, 'reversal vs', set.intersection(*(r for _, _, r in rows)))
