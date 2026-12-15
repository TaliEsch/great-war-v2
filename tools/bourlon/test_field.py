"""Small counterexamples to the handoff, not a runtime or script harness."""
from copy import deepcopy
from itertools import product
import unittest
import xml.etree.ElementTree as ET

from tools.maps.topology import validate
from .challenge import entry
from .field import D, ROOT, SEATS, pixel, layout, masks, relief
from .screen import graph, probe, verdict


def orientation(player, side_b_location):
    # Player is Side A. Side B is the other faction; test the proposed fixed S/N.
    ai = 3-player
    north = ai if side_b_location == 'NORTH' else player
    ordered = (3-north,north)
    if tuple('Faction'+str(i) for i in ordered) != tuple(D['commands'][k][1] for k in 'SN'):
        raise ValueError('reversed control')
    return ('NorthPlayer','South') if player == north else ('SouthPlayer','North')


class Field(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.z = relief()
        woods,_,town = masks('lane')
        cls.blocked = woods|town

    def test_registration(self):
        self.assertEqual([pixel(p) for p in [(-13640,16760),(13640,-16720),(-5200,2880)]],
                         [(0,0),(682,837),(211,347)])
        points = layout(D,self.z,self.blocked)
        self.assertEqual(points['Y']['role'],'CAPTURE_POINT_GERMAN_02_000')
        self.assertEqual(points['N']['role'],'MARKER_PLAYER_START_001')
        self.assertEqual(len(points),26)

    def test_invalid(self):
        for message,key,name,index,value in [
                ('grid','commands','S',2,-1880), ('seat','commands','N',0,'000'),
                ('zone','claims','Y',1,12400), ('tracking','claims','A',2,-2160),
                ('magnet','exits',7,0,'X'), ('band','exits',2,2,-14600),
                ('offset','exits',6,4,-8520), ('region role','regions','B',0,'German_02'),
                ('overlap','regions','B',1,-280)]:
            d = deepcopy(D)
            d[key][name][index] = value
            with self.subTest(key=message), self.assertRaisesRegex(ValueError,message):
                layout(d,self.z,self.blocked)
        d = deepcopy(D)
        d['exits'][1] = d['exits'][0]
        with self.assertRaisesRegex(ValueError,'spacing'):
            layout(d,self.z,self.blocked)

    def test_block(self):
        for p,message in [((-11200,-8560),'exit obstruction'),((4640,-2880),'obstruction B')]:
            x,y = pixel(p)
            blocked = self.blocked.copy()
            blocked[y,x] = True
            with self.assertRaisesRegex(ValueError,message):
                layout(D,self.z,blocked)
        wet = self.z.copy()
        wet[347,211] = 0
        with self.assertRaisesRegex(ValueError,'wet pad'):
            layout(D,wet,self.blocked)

    def test_assignment(self):
        xml = ET.parse(ROOT/'mod/Data/XML/V2_Fields.xml')
        instance = xml.find('.//Instance[@Name="V2_CAMBRAI"]')
        self.assertEqual([instance.findtext('MPSkirmish'+r+'Faction') for r in ('Attacker','Defender')],
                         [D['commands'][k][1] for k in 'SN'])
        self.assertEqual(orientation(1,'NORTH'),('SouthPlayer','North'))
        self.assertEqual(orientation(2,'SOUTH'),('NorthPlayer','South'))
        for args in [(1,'SOUTH'),(2,'NORTH')]:
            with self.assertRaisesRegex(ValueError,'reversed'):
                orientation(*args)

    def test_counts(self):
        self.assertEqual({(h,a) for h,a in product(range(3), repeat=2) if verdict(h,a)},
                         {(2,0),(2,1),(2,2),(1,1),(1,2)})

    def test_entry(self):
        # Cross the disc on the way to a different vertex; stop before its centre.
        self.assertEqual(entry({'s':{'q':10},'q':{'s':10}},
                               {'s':(0,0),'q':(10,0),'X':(6,3)},['s'],'X',5),2)

    def test_plain(self):
        g = graph(self.z,'lane')
        _,xy,starts,goals,_,_ = validate(g)
        self.assertEqual(set(goals),set('ABXY'))
        literal,paired,summary = probe(g)
        for result in (literal,paired):
            self.assertEqual(result['gate']['status'],'incomplete')
        for seat,home in SEATS.items():
            self.assertEqual(len(starts[seat]),5)
            self.assertTrue(all((xy[i][1]<0)==(seat=='allied') for i in starts[seat]+list(home)))
            self.assertFalse(summary['single'][seat]['failures'])
            self.assertEqual(sorted(summary['response'][seat][9000].values()),['both']*2+['trade']*2)
            for attack in summary['attacks'][seat].values():
                self.assertLessEqual(attack['bypass'],1.35)


if __name__ == '__main__':
    unittest.main()
