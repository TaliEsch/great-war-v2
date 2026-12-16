import unittest
from unittest.mock import patch
from zipfile import ZipFile
from tools.twwf import package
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


class ScratchArchive(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.work = Path(tmp.name).resolve()
        setting = patch.multiple(package, WORK=self.work, ROOT=self.work)
        setting.start()
        self.addCleanup(setting.stop)
        self.files = sample('A')
        self.files[FIELDS] = (b'<Instances><Instance Name="A"><IsMultiplayerMap>false</IsMultiplayerMap>'
                              b'<MapFileName>A.ted</MapFileName></Instance></Instances>')
        self.files.update({f'Data/file{n}': b'fixture' for n in range(18-len(self.files))})
        self.members = package.payload(self.files) | {'INSTALL.md': b'test', 'REVISION.txt': b'fixture'}
        self.members['SHA256SUMS'] = package.checksums(self.members)

    def fixture(self, members, *, duplicate=False):
        """Pin even malformed archives so the decoder must reject their contents."""
        path = self.work/'fixture.zip'
        with ZipFile(path, 'w') as z:
            for name, data in members.items():
                z.writestr(name, data)
            if duplicate:
                with self.assertWarns(UserWarning):
                    z.writestr('INSTALL.md', b'duplicate')
        return path.name, package.digest(path.read_bytes())


class ArchiveTest(ScratchArchive):
    def test_stem_and_round_trip(self):
        out = self.work/'new'
        out.mkdir()
        pin = package.archive_check(self.members, out, 'a.zip',
                                    lambda root: self.assertEqual(package.readback(root), self.files))
        self.assertEqual(package.original(pin, stem='A'), self.files)
        with self.assertRaises(ValueError):
            package.original(pin, stem='B')

    def test_malformed_members(self):
        for update, duplicate in [({'SHA256SUMS':b'bad'}, False), ({'extra':b''}, False), ({}, True)]:
            pin = self.fixture(self.members | update, duplicate=duplicate)
            with self.assertRaises(ValueError):
                package.original(pin)

    def test_linked_archives(self):
        name, digest = self.fixture(self.members)
        archive = self.work/name
        (self.work/'link').symlink_to(archive)
        with self.assertRaises(ValueError):
            package.original(('link', digest))
        (self.work/'copy').hardlink_to(archive)
        with self.assertRaises(ValueError):
            package.original((name, digest))

    def test_validate_cannot_change_extraction(self):
        out = self.work/'new'
        out.mkdir()
        with self.assertRaisesRegex(ValueError, 'snapshot changed'):
            package.archive_check(self.members, out, 'a.zip', lambda root: (root/META).write_bytes(b'changed'))
        self.assertFalse((out/'a.zip').exists())

    def test_output_boundary_before_writing(self):
        out = self.work/'new'
        out.mkdir()
        for name in ('../bad.zip', 'sub/file.zip', '/absolute.zip', 'not-an-archive'):
            with self.assertRaises(ValueError):
                package.archive_check(self.members, out, name, self.fail)
        with patch.object(package, 'WORK', self.work/'elsewhere'), self.assertRaises(ValueError):
            package.archive_check(self.members, out, 'safe.zip', self.fail)
        self.assertFalse(list(out.iterdir()))


class ObserverTest(unittest.TestCase):
    def test_receipt_is_opt_in(self):
        receipt = package.memory_observer('HEAD', b'fixture', receipt=True)
        silent = package.memory_observer('HEAD', b'fixture')
        package.verify_memory(receipt, receipt=True)
        self.assertEqual(set(receipt), set(silent))
        keys = {row[0] for row in rows(receipt) if row[0].startswith('TEXT_V2_REPORT_')}
        self.assertEqual(keys, {'TEXT_V2_REPORT_'+edge for edge in ('19_20','20_19','19_32','32_19')})
        with self.assertRaises(ValueError):
            package.verify_memory(receipt)
        for key in (META,CSV,package.LUA+'V2/Config.lua'):
            with self.assertRaises(ValueError):
                package.verify_memory(receipt | {key:silent[key]}, receipt=True)

    def test_observer_only(self):
        files = package.memory_observer('HEAD', b'fixture')
        package.verify_memory(files)
        self.assertNotIn(FIELDS,files)
        self.assertEqual(len(files),16)
        self.assertIn(b'enabled=true, effects=false', files[package.LUA+'V2/Config.lua'])
        with self.assertRaises(ValueError):
            package.verify_memory(files | {package.LUA+'V2/Writer.lua':b'return PGServer'})
        for name,token in [(package.LUA+'V2/Config.lua', b'effects=false'),
                           ('Data/XML/V2_Campaigns.xml', b'append=""'),
                           ('Data/XML/V2_Approaches.xml', b'TacticalMovementSpeedDecrease'),
                           ('Data/XML/V2_Memory.xml', b'V2_Campaign.lua'),
                           ('Data/XML/ModConfig.xml', b'V2_Memory.xml')]:
            with self.assertRaises(ValueError):
                package.verify_memory(files | {name:files[name].replace(token,b'')})
