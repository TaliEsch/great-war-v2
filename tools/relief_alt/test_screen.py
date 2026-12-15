from itertools import product
import unittest

from tools.relief.model import PLANS, VARIANTS, draw, play
from tools.relief.screen import compare as original
from tools.relief_alt.screen import TASKS, POLICIES, replay, screen, compare
from tools.relief_alt.audit import explains, details


class Screen(unittest.TestCase):
    def test_physical(self):
        for human, allied, rival, variant in product((0, 1), ('S','SB'), 'SB', VARIANTS):
            args = (human, allied, rival, draw(999), variant)
            base, ours = play(*args), replay(*args)
            for p in PLANS:
                for k, v in base['plans'][p].items():
                    self.assertEqual(v, ours['plans'][p][k])
            for p, plan in ours['plans'].items():
                for side in ('us', 'them'):
                    paid = p != 'save' or side == 'them'
                    row = plan[side]
                    self.assertEqual(row['supply'], 65 if paid else 45)
                    self.assertEqual(sum(row['active'].values())+row['broken'], 11 if paid else 9)
                self.assertEqual(plan['them']['target'], rival)

    def test_no_leak(self):
        streams, priority = draw(101)
        altered = {p: s[:12] + [(1, 1, 0)]*30 for p, s in streams.items()}
        a = replay(1, 'S', 'S', (streams, priority), 'base')
        b = replay(1, 'S', 'B', (altered, 1-priority), 'deck')
        for key in ('visible','tied','clean_pair'):
            self.assertEqual(a[key], b[key])
        for p in POLICIES:
            self.assertEqual(a['plans'][p]['us']['target'], b['plans'][p]['us']['target'])

    def test_composition(self):
        rows = [replay(1, 'S', 'B', draw(i), 'base') for i in range(80)]
        orig = original(rows)
        new = compare({p: [r['plans'][p] for r in rows] for p in POLICIES})
        for j in TASKS[:-1]:
            self.assertEqual(new['winners'][j], orig['winners'][j].replace('unclear', '?'))
            self.assertEqual(new['scope'][j], orig['scope'][j])
            for d in orig['contrasts']:
                self.assertEqual(d[j], new['deltas'][d['first']+'-'+d['second']][j])

    def test_mask_and_totals(self):
        a = screen(42, 'base', 25)
        self.assertEqual(a, screen(42, 'base', 25))
        for case in a['cases']:
            states = case['groups']
            self.assertEqual(sum(g['n'] for k, g in states.items() if not k.startswith('clean')
                                 and k != 'all'), 25)
            for pair, group in case['no_bridge'].items():
                self.assertEqual(group['n'], states['clean_'+pair]['n'])
                self.assertEqual(len(group['success']), 3)
                for job in TASKS:
                    scope = group['scope'][job]
                    self.assertEqual(sum(scope), group['n'])
                    self.assertEqual(sum(i*c for i,c in enumerate(scope)),
                                     sum(d[job] for p,d in group['success'].items() if p != 'save'))

    def test_veto(self):
        rows = {p: [dict(control=int(p == 'first'), d1=int(p == 'first'), d2=0,
                         d1_tie=False, d2_tie=False, both_tie=False, d3_tie=False,
                         alt=int(p == 'third'), alt_tie=False, both=int(p == 'first'), d3=0,
                         home_end=0, away_end=0, us={'lost': 0})]*20 for p in POLICIES}
        self.assertEqual(details(compare(rows)), ('third', True, {'first'}))
        rows['third'][0]['alt_tie'] = True
        self.assertEqual(details(compare(rows)), ('?', False, set()))
        self.assertIn('away-first', explains('central', 'VB', 'third'))
