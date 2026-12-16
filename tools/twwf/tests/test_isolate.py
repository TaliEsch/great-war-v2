"""Inert editor controls: no service, desktop, Wine, process launch or game files."""
from copy import deepcopy
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch

from tools.twwf import drive, isolate, mapio


class Recipes(unittest.TestCase):
    def test_all(self):
        for name,row in mapio.MODEL['recipes'].items():
            with self.subTest(name=name):
                if row['mode']!='inspection':
                    job = mapio.recipe(name)
                    drive.validate(job.steps,job.mode)
                if row.get('visual') or row['mode']=='inspection':
                    view = mapio.recipe(name,'visual')
                    self.assertTrue(view.readonly)
                    drive.validate(view.steps,view.mode)
        self.assertTrue(mapio.recipe('bourlon/init').linked)
        self.assertEqual(mapio.recipe('tools/editor/grid.steps'),mapio.recipe('quentin/grid'))
        self.assertIn('dialog 307 999 Save As',mapio.recipe('bourlon/height').steps)

    def test_unreviewed(self):
        for name in ('../height','tools/waist_finish/scout.steps','belleau/far','bourlon/objects','quentin/forest'):
            with self.assertRaises(ValueError):
                mapio.recipe(name)
        for name,v in [('belleau/extend','sealed'),('quentin/dress','visual'),('bourlon/init','sealed')]:
            with self.assertRaises(ValueError):
                mapio.recipe(name,v)
        with patch.object(Path,'read_bytes',return_value=b'end\n'), self.assertRaisesRegex(ValueError,'drift'):
            mapio.recipe('bourlon/height')
        for line in ['snap ../leak','python system','move -1 2','prop 589 200','hover 812 1540',
                     'await_rgb 1 2 3 4 5 56','key --window','click 4 5 click 3','end',
                     'box 1 2 3','seam 1305 776 1450 875','rectangle 560 1421 1573 1458','sealed']:
            with self.subTest(line=line), self.assertRaises(ValueError):
                drive.validate('tall\n'+line+'\nend\n','field')

    def test_config(self):
        for k,v in [('display',[1600,1050,1599]),('palette',[[1,2,3]]*8),('camera',[True,1,.03]),
                    ('world',[33520,27320]),('movement',[101,369,413,755]),('rectangle',[0,0,1,1])]:
            with self.assertRaises(ValueError):
                mapio.configuration(dict(mapio.MODEL,**{k:v}))
        bad = deepcopy(mapio.MODEL)
        bad['recipes']['bourlon/height']['mode']='write'
        with self.assertRaises(ValueError):
            mapio.configuration(bad)

    def test_companions_and_overwrites(self):
        job = mapio.recipe('bourlon/height')
        names = [mapio.STEM+'.ted']+[mapio.STEM+'_SHARED.'+e for e in ('sob','gpd','cpd')]
        mapio.selections(job,names)
        for bad in (names[1:],names[:-1],names+[names[0].lower()]):
            with self.assertRaises(ValueError):
                mapio.selections(job,bad)
        with self.assertRaises(ValueError):
            mapio.selections(mapio.recipe('quentin/create'),['v2_qc_portal.TED'])


class Launch(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.work = Path(tmp.name).resolve()
        for name in ('proton','x','home','prefix','prefix/pfx','inputs','game','game/Data','field','run'):
            (self.work/name).mkdir(mode=0o700)
        self.run_dir = self.work/'run'

    def test_cool(self):
        sensor = Mock()
        sensor.read_text.side_effect = [73999,74000,60000,61000,60000]
        isolate.cooldown(sensor,5,Mock())
        for t in [0,85000,74000]:
            sensor.read_text.side_effect = [t,61000]
            with self.assertRaises(SystemExit):
                isolate.cooldown(sensor,2,Mock())

    def test_lock(self):
        with patch.object(isolate,'held',return_value=None), self.assertRaises(SystemExit):
            isolate.main('inert','bourlon/init')

    def args(self, name):
        with (patch.object(isolate,'binaries'), patch.object(isolate,'data'),
              patch.object(mapio,'waist_field'), patch.object(mapio,'selections')):
            return isolate.sandbox(self.work,self.run_dir,mapio.recipe(name),self.work)

    def test_bind(self):
        args = self.args('belleau/scout')
        self.assertIn('--unshare-all',args)
        self.assertIn('--clearenv',args)
        self.assertIn('--die-with-parent',args)
        self.assertEqual(args[-1],'tools.twwf.thermal')
        mounts = []
        for dst in ['/game/Data','/'+mapio.DOCS]:
            self.assertEqual(args[args.index(dst)-2],'--ro-bind')
            mounts.append('1 0 1 / '+dst+' ro,relatime')
        self.assertTrue(drive.readonly(mounts,True))
        self.assertFalse(drive.readonly([mounts[0],mounts[1].replace(' ro,',' rw,')],True))
        self.assertLess(args.index('/game'),args.index('/game/Data'))
        (self.work/'prefix/pfx').rmdir()
        (self.work/'prefix/pfx').symlink_to(self.work)
        with self.assertRaises(SystemExit):
            self.args('belleau/scout')
        with self.assertRaises(ValueError):
            mapio.private(self.work/'prefix/pfx')

    def test_edit_is_disjoint(self):
        f = self.work/'field/example.sob'
        f.write_text('baseline')
        f.chmod(0o600)
        args = self.args('belleau/extend')
        self.assertNotIn(str(self.work/'field'),args)
        dest = self.run_dir/'copy'
        i = args.index('/'+mapio.DOCS)
        self.assertEqual(args[i-2:i],['--bind',str(dest)])
        (dest/f.name).write_text('edit')
        self.assertEqual(f.read_text(),'baseline')
        with self.assertRaises(FileExistsError):
            self.args('belleau/extend')

    def test_links(self):
        root = self.work/'game/Data'
        for name in isolate.NAMES:
            (root/name).write_bytes(b'x')
        isolate.data(root,linked=False)
        p = root/'MAPS.MEG'
        os.link(p,self.work/'prefix/pfx/alias')
        with self.assertRaises(SystemExit):
            isolate.data(root,linked=False)
        with self.assertRaises(SystemExit):
            isolate.independent(self.work/'prefix',runtime=True)
        p.unlink()
        p.symlink_to(self.work)
        with self.assertRaises(SystemExit):
            isolate.data(root,linked=False)

    def test_manifest(self):
        base = self.work/'field'
        p = base/'view.png'
        p.write_bytes(b'raw')
        p.chmod(0o600)
        m = base/'manifest.json'
        m.write_text(json.dumps([dict(target=p.name,bytes=3,sha256=mapio.digest(p))]))
        m.chmod(0o600)
        def verify():
            return mapio.manifest(base,m.stat().st_size,mapio.digest(m),{p.name},exact=True)
        self.assertEqual(len(verify()),1)
        extra = base/'extra'
        extra.touch()
        with self.assertRaises(ValueError):
            verify()
        extra.unlink()
        p.write_bytes(b'bad')
        with self.assertRaises(ValueError):
            verify()
        p.write_bytes(b'raw')
        os.link(p,self.work/'alias')
        with self.assertRaises(ValueError):
            verify()

    def test_sparse(self):
        drop = self.work/'drop'
        drop.mkdir(mode=0o700)
        rows = []
        for name in mapio.targets(mapio.STEM)|{'grid.png','regions.png','movement.png','vehicle.png'}:
            p = drop/name
            for parent in reversed(p.parents):
                if parent.is_relative_to(drop):
                    parent.mkdir(mode=0o700,exist_ok=True)
            p.write_bytes(name.encode())
            p.chmod(0o600)
            rows.append(dict(target=name,bytes=len(name),sha256=mapio.digest(p)))
        m = drop/'manifest.json'
        m.write_text(json.dumps(rows,separators=(',',':')).ljust(1988))
        m.chmod(0o600)
        with patch.multiple(mapio,DROP=drop,PIN=mapio.digest(m)):
            before = mapio.sparse(self.work,create=True)
            self.assertEqual(len(before.splitlines()),7)
            self.assertEqual(before,mapio.sparse(self.work))
            dest = self.work/'sparse'/(mapio.STEM+'.ted')
            self.assertFalse(dest.samefile(drop/'Data/Art/Maps'/dest.name))
            dest.write_bytes(b'bad')
            with self.assertRaises(ValueError):
                mapio.sparse(self.work)
        (self.work/'link').symlink_to(drop)
        with self.assertRaises(ValueError):
            mapio.copy(m,self.work/'link/copy',root=self.work)
        self.assertFalse((drop/'copy').exists())

    def test_init(self):
        with self.assertRaises(SystemExit):
            self.args('belleau/init')
        (self.work/'prefix/pfx').rmdir()
        with patch.object(mapio,'sparse',return_value='verified') as verify:
            args = self.args('bourlon/init')
            verify.assert_called_once_with(self.work)
            self.assertNotIn('/'+mapio.DOCS,args)
            self.assertEqual(args[args.index('/game/Data')-2],'--ro-bind')

    def test_runtime_links(self):
        runtime = self.work/'prefix'
        (runtime/'z:').symlink_to('/')
        (runtime/'c:').symlink_to('pfx')
        isolate.independent(runtime,runtime=True)
        for target in ('/home/user','/home/Documents/../../etc','../../owner'):
            path = runtime/'alias'
            path.symlink_to(target)
            with self.assertRaises(SystemExit):
                isolate.independent(runtime,runtime=True)
            path.unlink()
