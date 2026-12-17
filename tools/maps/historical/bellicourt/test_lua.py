"""Run only our observer under LuaJIT 5.1 with a closed set of stub APIs."""

import unittest
from pathlib import Path

from tools.lua.runtime import luajit
from tools.twwf.tests import registered

HERE = Path(__file__).parent


class Observer(unittest.TestCase):
    def test_probe(self):
        lib = luajit()
        state = lib.luaL_newstate()
        self.assertTrue(state)
        try:
            lib.luaL_openlibs(state)
            if lib.luaL_loadstring(state, (HERE / "test_probe.lua").read_bytes()):
                self.fail(lib.lua_tolstring(state, -1, None))
            lib.lua_pushstring(state, (HERE / "V2_Bellicourt_Probe.lua").read_bytes())
            if lib.lua_pcall(state, 1, 0, 0):
                self.fail(lib.lua_tolstring(state, -1, None))
        finally:
            lib.lua_close(state)


load_tests = registered(Observer)
