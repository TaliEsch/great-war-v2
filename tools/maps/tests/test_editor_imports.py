"""Fresh processes: no earlier test should supply the editor import path."""

import subprocess
import sys
import unittest

from tools.twwf.tests import registered


class Imports(unittest.TestCase):
    def python(self, *args):
        return subprocess.run(
            [sys.executable, "-EB", *args], check=True, capture_output=True, text=True, timeout=30
        ).stdout

    def test_script_and_module(self):
        script = self.python("tools/maps/studio/cross_stage.py", "--help")
        self.assertIn("--integration", script)
        self.assertEqual(script, self.python("-m", "tools.maps.studio.cross_stage", "--help"))

    def test_preview_selector(self):
        for package, module, cwd in [
            ("tools.package", "tools.maps.selector", "."),
            ("package", "maps.selector", "tools"),
        ]:
            with self.subTest(package=package):
                subprocess.run(
                    [
                        sys.executable,
                        "-EB",
                        "-c",
                        f"""
from unittest.mock import patch
from {package} import validate_preview, WORK
with patch('{module}.selector') as run, patch('subprocess.run') as check:
    validate_preview('fixture')
    run.assert_called_once_with('fixture', WORK / 'game')
    check.assert_called_once()
""",
                    ],
                    cwd=cwd,
                    check=True,
                    timeout=30,
                )

    def test_reject_rebased_arguments(self):
        result = subprocess.run(
            [sys.executable, "-EB", "maps/studio/cross_stage.py", "--help"],
            check=False,
            cwd="tools",
            capture_output=True,
            text=True,
            timeout=30,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("repository root", result.stderr)

    def test_imports(self):
        self.python(
            "-c",
            """
import sys
before = sys.path.copy()
from tools.maps.studio import cross_stage, deployment, cross_bundle, crossing, verify
from tools.twwf import package
from tools.maps import editor, skirmish
from tools.maps.mapformat.design import design
assert before == sys.path
assert verify.field is crossing.field is design('quentin')
assert cross_stage.inventory is cross_bundle.inventory
assert cross_stage.archive_check is package.archive_check
assert editor.parse_sob is skirmish.parse_sob is deployment.parse_sob
assert not {'field', 'verify', 'crossing', 'cross_bundle', 'editor', 'skirmish'} & sys.modules.keys()
""",
        )


load_tests = registered(Imports)
