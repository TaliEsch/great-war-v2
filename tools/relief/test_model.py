from itertools import product
import json
import subprocess
import sys
import unittest

from tools.relief.model import PLANS, VARIANTS, arrivals, choose, draw, play
from tools.relief.oracle import POINTS, held
from tools.relief.screen import compare, screen


class Model(unittest.TestCase):
    def test_choices(self):
        for mask in product((False, True), repeat=3):
            visible = ''.join(p for p, bit in zip(POINTS, mask) if bit)
            targets = list(choose(visible).values())
            self.assertCountEqual(targets, POINTS)
            self.assertEqual(''.join(targets[:len(visible)]), visible)

    def test_deck(self):
        for i in (0, 1):
            for orders in product(POINTS, repeat=2):
                times = arrivals(list(orders), 'deck', i)
                self.assertEqual(times[i], 130)
                self.assertEqual(times[1-i], 190 if orders == ('B', 'B') else 130)

    def test_physical_history(self):
        for variant, human, allied, rival in product(VARIANTS, (0, 1), ('S', 'SB'), 'SB'):
            r = play(human, allied, rival, draw(271828), variant)
            for plan, row in r['plans'].items():
                owners = {p: int(p not in allied) for p in POINTS}
                last = 60
                for t, p, owner in row['changes']:
                    self.assertTrue(last <= t <= 270)
                    self.assertNotEqual(owners[p], owner)
                    owners[p], last = owner, t
                self.assertEqual(held(owners, human), row['final'])
                self.assertEqual(row['us']['target'], choose(r['visible'])[plan])
                self.assertEqual(row['them']['target'], rival)
                self.assertLessEqual(row['d3'], row['both'])
                for side in ('us', 'them'):
                    ledger = row[side]
                    self.assertEqual(ledger['supply'], 65)
                    self.assertEqual(sum(ledger['active'].values()) + ledger['broken'], 11)
                    self.assertTrue(0 <= ledger['lost'] <= 11*60)
                    self.assertLess(ledger['ordered'], ledger['arrived'])

    def test_common_prefix(self):
        streams, priority = draw(314159)
        altered = {p: s[:12] + [(1, 1, 0)]*30 for p, s in streams.items()}
        before = play(0, 'S', 'B', (streams, priority))
        after = play(0, 'S', 'S', (altered, 1-priority), 'slow')
        self.assertEqual(before['visible'], after['visible'])
        for p in PLANS:
            a, b = before['plans'][p], after['plans'][p]
            self.assertEqual(a['us']['target'], b['us']['target'])
            self.assertEqual([e for e in a['changes'] if e[0] <= 120],
                             [e for e in b['changes'] if e[0] <= 120])
        with self.assertRaises(ValueError):
            play(0, 'S', 'S', ({**streams, 'V': []}, priority))

    def test_only_score_changes(self):
        for i in range(20):
            args = (1, 'SB', 'B', draw(271828+i))
            x, y = play(*args), play(*args, 'event')
            for p in PLANS:
                a, b = x['plans'][p], y['plans'][p]
                for k in ('us', 'them', 'changes', 'control', 'both_tie', 'd3_tie'):
                    self.assertEqual(a[k], b[k])
                for k in ('both', 'd3'):
                    if a[k] != b[k]:
                        self.assertTrue(a[k+'_tie'])

    def test_w4_veto_and_reversal(self):
        plans = {p: dict(control=int(p == 'first'), both=1, both_tie=False, d3=int(p == 'third'),
                         d3_tie=False, us={'lost': 0}, home_end=0, away_end=0) for p in PLANS}
        rows = [dict(plans=plans)]*20
        self.assertEqual(compare(rows[:19])['winners']['d3'], 'unclear')
        self.assertEqual(compare(rows)['contrasts'][1]['reversals'], ['control/d3'])
        plans['third']['d3_tie'] = True
        self.assertEqual(compare(rows)['winners']['d3'], 'unclear')

    def test_denominators(self):
        r = screen(trials=12)
        self.assertEqual(r, screen(trials=12))
        self.assertEqual(r['histories'], 288)
        for case in r['cases']:
            self.assertEqual(sum(case['first_count'].values()), 12)
            self.assertEqual(sum(c['n'] for c in case['visible'].values()), 12)
            self.assertEqual(sum(c['n'] for c in case['clean_visible'].values()),
                             case['clean']['n'] if case['clean'] else 0)
            for job, counts in case['all']['scope'].items():
                self.assertEqual(sum(counts), 12)
                self.assertEqual(sum(i*n for i, n in enumerate(counts)),
                                 sum(c[job] for c in case['all']['successes'].values()))

    def test_cli(self):
        for args, code in [(['traces'], 0), (['screen', '--trials', '1'], 0),
                           (['screen', '--trials', '501'], 1), (['screen', '--seed', '-1'], 1),
                           (['screen', '--speed', '1'], 2)]:
            r = subprocess.run([sys.executable, '-B', '-m', 'tools.relief', *args],
                               capture_output=True, text=True)
            self.assertEqual(r.returncode, code, r.stderr)
            if code == 0:
                self.assertEqual(json.loads(r.stdout)['schema'], 1)
            else:
                self.assertFalse(r.stdout)
