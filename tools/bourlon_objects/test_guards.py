"""Inert tests; no X, service control or editor."""
import os
import runpy
import shutil
import tempfile
import unittest
from pathlib import Path

from gate import ROOT, WORK, checkpoint, local, overlay
from isolate import CUSTOM, HOST, inputs, sandbox
from preflight import readonly


class Guards(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory(dir=WORK)
        self.addCleanup(t.cleanup)
        self.tmp = Path(t.name)

    def test_locked(self):
        with self.assertRaises(SystemExit):
            HOST['locked']()

    def test_overlay(self):
        self.assertEqual(len(overlay('sparse').splitlines()),7)
        with self.assertRaises(SystemExit):
            inputs('../height')
        self.assertIn('dialog 307 999 Save As',inputs('height')[1])
        a = sandbox(self.tmp,'sparse',self.tmp)
        self.assertIn('--unshare-all',a)
        self.assertLess(a.index('/game'),a.index('/game/Data'))
        mounts=[]
        for path in ('/game/Data','/'+str(CUSTOM)):
            self.assertEqual(a[a.index(path)-2],'--ro-bind')
            mounts.append('1 0 1 / '+path+' ro,relatime')
        self.assertTrue(readonly(mounts))
        self.assertFalse(readonly([mounts[0],mounts[1].replace(' ro,',' rw,')]))

    def test_manifest(self):
        d = self.tmp/'field'
        shutil.copytree(WORK/'checkpoint',d)
        self.assertEqual(len(checkpoint(d)),7)
        p = d/'extra'
        p.touch()
        with self.assertRaises(SystemExit):
            checkpoint(d)
        p.unlink()
        p = d/'vehicle.png'
        p.write_bytes(bytes(p.stat().st_size))
        with self.assertRaises(SystemExit):
            checkpoint(d)

    def test_links(self):
        p = self.tmp/'file'
        p.touch(mode=0o644)
        p.chmod(0o644)
        with self.assertRaises(SystemExit):
            local(p)
        p.chmod(0o600)
        q = self.tmp/'alias'
        q.symlink_to(p)
        with self.assertRaises(SystemExit):
            local(q)
        q.unlink()
        os.link(p,q)
        with self.assertRaises(SystemExit):
            local(p)

    def test_thermal(self):
        watch = runpy.run_path(str(ROOT/'tools/editor/watch.py'))
        p = self.tmp/'temp'
        for value in ('62000','0','bad'):
            p.write_text(value)
            with self.assertRaises(RuntimeError):
                watch['read'](p,62000)
        p.write_text('85000')
        stops=[]
        for _ in range(2):
            with self.assertRaises(RuntimeError):
                watch['monitor'](p,pause=lambda _: None,stop=stops.append)
            p.unlink(missing_ok=True)
        self.assertEqual(stops,[75,75])

    def test_catalogue(self):
        variant,steps = inputs('objects')
        self.assertEqual(variant,'catalogue')
        self.assertTrue(steps.startswith('tall\n'+inputs('height')[1].split('click 1327')[0]))
        pane = steps.split('click 1236 62\n')[1]
        self.assertEqual([l for l in pane.splitlines() if l.startswith('click')],['click 155 121'])
        for line in pane.splitlines():
            self.assertRegex(line,r'^(wait \d+|snap \w+|type [A-Z0-9_]+|key Home shift\+End|click 155 121|end)$')
