"""LuaJIT 5.1 ABI for trusted offline replay hosts, not a sandbox."""

import ctypes as c


def luajit():
    """Bind pointers before calling the VM; the default int return can truncate them."""
    lib = c.CDLL("libluajit-5.1.so.2")
    vm = c.c_void_p
    for name, result, *args in [
        ("luaL_newstate", vm),
        ("luaL_openlibs", None, vm),
        ("luaL_loadstring", c.c_int, vm, c.c_char_p),
        ("luaL_loadfile", c.c_int, vm, c.c_char_p),
        ("lua_checkstack", c.c_int, vm, c.c_int),
        ("lua_pushstring", None, vm, c.c_char_p),
        ("lua_pushboolean", None, vm, c.c_int),
        ("lua_setfield", None, vm, c.c_int, c.c_char_p),
        ("lua_getfield", None, vm, c.c_int, c.c_char_p),
        ("lua_pcall", c.c_int, vm, c.c_int, c.c_int, c.c_int),
        ("lua_tolstring", c.c_char_p, vm, c.c_int, c.POINTER(c.c_size_t)),
        ("lua_close", None, vm),
    ]:
        fn = getattr(lib, name)
        fn.restype, fn.argtypes = result, args
        if fn.restype is not result or fn.argtypes != args:
            raise RuntimeError(f"Unexpected LuaJIT signature: {name}")
    return lib
