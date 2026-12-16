"""Keep the control list and terrain pinned independently of decoration."""
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import scenery


class Scenery(unittest.TestCase):
    def test_separate_inputs(self):
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder).resolve()
            items = []
            for ext in ['tga', 'ted', 'sob', 'gpd', 'cpd']:
                f = p/('field.'+ext)
                blob = ext.encode()
                f.write_bytes(blob)
                items.append(dict(source=str(f), bytes=len(blob), sha256=scenery.digest(blob)))
            def inputs():
                return [item.copy() for item in items]
            with patch.object(scenery, 'PRIVATE', p), patch.object(scenery, 'inventory', inputs):
                old_mask = os.umask(0o077)
                try:
                    scenery.prepare()
                finally:
                    os.umask(old_mask)
                copy = p/'visual'
                self.assertFalse((copy/'field.tga').exists())
                with self.assertRaisesRegex(ValueError, 'no new scenery'):
                    scenery.visual_files()
                (copy/'field.ted').write_bytes(b'scenery')
                refs = scenery.visual_files()
                self.assertEqual(refs[0], items[0])
                self.assertEqual(refs[1]['sha256'], scenery.digest(b'scenery'))
                self.assertEqual((p/'field.ted').read_bytes(), b'ted')
                (copy/'field.cpd').write_bytes(b'bad')
                with self.assertRaisesRegex(ValueError, 'movement'):
                    scenery.visual_files()
                (copy/'field.cpd').unlink()
                (copy/'field.cpd').hardlink_to(p/'field.cpd')
                with self.assertRaisesRegex(ValueError, 'field.cpd'):
                    scenery.visual_files()
