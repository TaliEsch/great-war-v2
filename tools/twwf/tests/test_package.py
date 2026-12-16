import unittest
from tools.twwf.package import compare, compose, FIELDS, CSV, META, rows, stage
from pathlib import Path
import tempfile
from xml.etree import ElementTree as ET


def sample(names):
    return {META:b'<GreatWarMods><ModInfo><VersionLow>4</VersionLow><Description/></ModInfo></GreatWarMods>',
            'TheGreatWar_Mod.jpg': b'solo',
            CSV:('ID,English\r\n'+''.join(f'T_{n},{n}\r\n' for n in names)).encode('utf-16'),
            FIELDS:('<Instances>'+''.join(f'<Instance Name="{n}"/>' for n in names)+'</Instances>').encode(),
            **{k:k.encode() for k in names}}


class MergeTest(unittest.TestCase):
    def test_preserve_cards(self):
        first, second, all_three = sample('AB'), sample('C'), sample('ABC')
        compare(all_three, first, second)
        for row in [{CSV:sample('CAB')[CSV]}, {FIELDS:sample('CBA')[FIELDS]}, {'B':b'D'}, {'extra':b''}]:
            with self.assertRaises(ValueError):
                compare(all_three | row, first, second)

    def test_new_manager_and_unchanged_cards(self):
        a, b = sample('A'), sample('B')
        files = compose(a, b, b'combined', 'Both', '6')
        self.assertEqual((a,b), (sample('A'),sample('B')))
        self.assertEqual(files['TheGreatWar_Mod.jpg'], b'combined')
        meta = ET.fromstring(files[META]).find('ModInfo')
        self.assertEqual((meta.findtext('Description'),meta.findtext('VersionLow')), ('Both','6'))
        self.assertEqual(rows(files), rows(sample('AB')))
        self.assertEqual([entry.get('Name') for entry in ET.fromstring(files[FIELDS])], ['A','B'])

    def test_never_overlay(self):
        a, b = sample('A'), sample('B')
        for conflict in [a, {CSV:a[CSV]}, {FIELDS:a[FIELDS]}, {'A':b'changed'}, {'a':b'alias'},
                         {CSV:'Other,Heading\r\nT_B,B\r\n'.encode('utf-16')}]:
            with self.assertRaises(ValueError):
                compose(a, b | conflict, b'combined', 'Both', '6')

    def test_fresh_tree_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)/'V2'
            with self.assertRaises(ValueError):
                stage(root, {'../outside':b'no'})
            self.assertFalse((root.parent/'outside').exists())
            stage(root, sample('A'))
            with self.assertRaises(FileExistsError):
                stage(root, sample('B'))
