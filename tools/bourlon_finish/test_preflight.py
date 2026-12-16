import unittest
from pathlib import Path
from isolate import inputs, locked, validate

class Gate(unittest.TestCase):
    def test_lock(self):
        with self.assertRaises(SystemExit):
            locked()

    def test_stage(self):
        files = {'v2_bourlon_01.ted'}
        for target in ['V2_BOURLON_01', 'V2_TEST', 'V2_BOURLON_01_BASE.sob']:
            with self.assertRaises(SystemExit):
                validate(files, 'type '+target)
        validate(files, 'type V2_BOURLON_01.ted')

    def test_private(self):
        root = Path(__file__).resolve().parent/'private'
        inputs(root, root/'work')

    def test_drift(self):
        import tempfile
        import shutil
        from gate import checkpoint, overlay, data
        work = Path(__file__).resolve().parent/'private/work'
        overlay(work/'sparse',work)
        data(work/'game/Data')
        with tempfile.TemporaryDirectory(dir=work) as tmp:
            root = Path(tmp)/'duplicate'
            shutil.copytree(work/'checkpoint', root)
            checkpoint(root)
            for kind in ('extra','wide','symlink','link','different','short'):
                with self.subTest(kind=kind):
                    file = root/'Data/Art/Maps/V2_BOURLON_01.ted'
                    extra = root/'extra'
                    orig = file.read_bytes()
                    if kind=='extra': extra.touch()
                    if kind=='wide': file.chmod(0o644)
                    if kind=='symlink': extra.symlink_to(file)
                    if kind=='link': extra.hardlink_to(file)
                    if kind=='different': file.write_bytes(orig[::-1])
                    if kind=='short': file.write_bytes(orig[:-1])
                    with self.assertRaises(SystemExit):
                        checkpoint(root)
                    extra.unlink(missing_ok=True)
                    file.chmod(0o600)
                    file.write_bytes(orig)
