import hashlib
import json
from pathlib import Path
import tempfile
import unittest

from .intake import WAIST, BOURLON, collect, targets


def digest(data):
    return hashlib.sha256(data).hexdigest()


class Receipt(unittest.TestCase):
    def setUp(self):
        tree = tempfile.TemporaryDirectory()
        self.addCleanup(tree.cleanup)
        self.root = Path(tree.name).resolve()
        self.doc = self.root/'index.json'
        self.rows = []
        for target in sorted(targets(WAIST)):
            f = self.root/Path(target).name
            data=target.encode()
            f.write_bytes(data)
            self.rows.append(dict(source=str(f),target=target,bytes=len(data),sha256=digest(data)))

    def read(self,stem=WAIST,sha=None):
        raw=json.dumps(dict(files=self.rows)).encode()
        self.doc.write_bytes(raw)
        return collect(stem,self.root,self.doc,len(raw),sha or digest(raw))

    def test_complete(self):
        self.assertEqual(len(self.read()),8)
        with self.assertRaises(ValueError): self.read(BOURLON)
        with self.assertRaises(ValueError): self.read(sha='0'*64)
        self.rows.append(self.rows[-1])
        with self.assertRaises(ValueError): self.read()
        self.rows=self.rows[1:-1]
        with self.assertRaises(ValueError): self.read()

    def test_tamper(self):
        row=self.rows[0]
        f=Path(row['source'])
        f.write_bytes(b'0'*row['bytes'])
        with self.assertRaisesRegex(ValueError,'content drift'): self.read()
        row['source']=str(self.root/'..'/self.root.name/f.name)
        with self.assertRaisesRegex(ValueError,'outside'): self.read()

    def test_links(self):
        f=Path(self.rows[0]['source'])
        g=f.with_name('elsewhere')
        g.hardlink_to(f)
        with self.assertRaisesRegex(ValueError,'single file'): self.read()
        f.unlink()
        f.symlink_to(g)
        with self.assertRaises(OSError): self.read()
