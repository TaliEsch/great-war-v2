"""Run only our observer under LuaJIT 5.1 with a closed set of stub APIs."""

import ctypes as c
from pathlib import Path
import unittest

HERE = Path(__file__).parent


class Observer(unittest.TestCase):
    def test_probe(self):
        lib = c.CDLL("libluajit-5.1.so.2")
        vm = c.c_void_p
        for name, result, *args in [
            ("luaL_newstate", vm),
            ("luaL_openlibs", None, vm),
            ("luaL_loadstring", c.c_int, vm, c.c_char_p),
            ("lua_pushstring", None, vm, c.c_char_p),
            ("lua_pcall", c.c_int, vm, c.c_int, c.c_int, c.c_int),
            ("lua_tolstring", c.c_char_p, vm, c.c_int, vm),
            ("lua_close", None, vm),
        ]:
            f = getattr(lib, name)
            f.restype, f.argtypes = result, args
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
