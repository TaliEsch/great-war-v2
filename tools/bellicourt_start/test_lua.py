"""Only pass authenticated in-memory source to an offline LuaJIT 5.1 VM."""

import re
import unittest

from tools.lua.runtime import luajit
from tools.twwf.tests import registered

from . import check


class Setup(unittest.TestCase):
    def test_setup(self):
        self.replay(False)

    def test_delivery(self):
        self.replay(True)

    def replay(self, delivery):
        check.private_root()
        args = [check.read(check.HERE / "bind.lua")]
        manifest = check.read(check.HERE / "lua.sha256")
        if delivery:
            manifest += check.read(check.HERE / "rpc.sha256")
            args.extend([b"delivery", check.read(check.HERE / "delivery.lua")])
        for row in manifest.decode().splitlines():
            digest, name = row.split()
            self.assertRegex(name, r"^(pg)?lua/(AI|Design|Utils|Libs/AI)/(data/)?\w+\.lua$")
            data = check.read(check.PRIVATE / "ModTools/src/lua" / name)
            self.assertEqual(check.stage.digest(data), digest, name)
            args.extend([name.encode(), data])
        # Independent role oracle: no map files used by the harness.
        roles = check.field.ROLES[check.field.CTRL]
        for idx in (5, 3, 7, 14, 17):
            name, x, y = roles[idx]
            if idx in (5, 3):
                name = next(cmd for role, _, cmd in check.SEATS.values() if role == idx)
            self.assertTrue(re.fullmatch("[A-Z0-9_]+", name))
            args.extend([name.encode(), str(x).encode(), str(y).encode()])
        lib = luajit()
        state = lib.luaL_newstate()
        self.assertTrue(state)
        try:
            lib.luaL_openlibs(state)
            if lib.luaL_loadstring(state, check.read(check.HERE / "fixture.lua")):
                self.fail(lib.lua_tolstring(state, -1, None))
            self.assertTrue(lib.lua_checkstack(state, len(args) + 1))
            for arg in args:
                self.assertNotIn(b"\0", arg)
                lib.lua_pushstring(state, arg)
            if lib.lua_pcall(state, len(args), 1, 0):
                self.fail(lib.lua_tolstring(state, -1, None))
            self.assertEqual(lib.lua_tolstring(state, -1, None), b"complete")
        finally:
            lib.lua_close(state)


load_tests = registered(Setup)
