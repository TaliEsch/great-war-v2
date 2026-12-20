#ifndef TGWV2_BRIDGE_HPP
#define TGWV2_BRIDGE_HPP

#include <cstddef>
#include <cstdint>

namespace tgwv2::bridge {

struct LuaState;

inline constexpr int kLuaRegistryIndex = -10000;
inline constexpr int kLuaGlobalsIndex = -10002;
inline constexpr int kLuaTNil = 0;
inline constexpr int kLuaTBoolean = 1;
inline constexpr int kLuaTNumber = 3;
inline constexpr int kLuaTString = 4;
inline constexpr int kLuaTTable = 5;
inline constexpr int kLuaTFunction = 6;
inline constexpr int kLuaOk = 0;

using LuaCFunction = int (*)(LuaState*);
using LuaInteger = std::ptrdiff_t;
using LuaNumber = double;

constexpr int lua_upvalue_index(int index) {
    return kLuaGlobalsIndex - index;
}

struct LuaApi {
    int (*gettop)(LuaState* state) = nullptr;
    void (*settop)(LuaState* state, int idx) = nullptr;
    void (*pushvalue)(LuaState* state, int idx) = nullptr;
    void (*remove)(LuaState* state, int idx) = nullptr;
    int (*checkstack)(LuaState* state, int sz) = nullptr;
    int (*type)(LuaState* state, int idx) = nullptr;
    int (*toboolean)(LuaState* state, int idx) = nullptr;
    LuaInteger (*tointeger)(LuaState* state, int idx) = nullptr;
    LuaNumber (*tonumber)(LuaState* state, int idx) = nullptr;
    const char* (*tolstring)(LuaState* state, int idx, std::size_t* len) = nullptr;
    void (*pushnil)(LuaState* state) = nullptr;
    void (*pushboolean)(LuaState* state, int b) = nullptr;
    void (*pushinteger)(LuaState* state, LuaInteger n) = nullptr;
    void (*pushnumber)(LuaState* state, LuaNumber n) = nullptr;
    void (*pushlstring)(LuaState* state, const char* s, std::size_t len) = nullptr;
    void (*pushstring)(LuaState* state, const char* s) = nullptr;
    void (*pushcclosure)(LuaState* state, LuaCFunction fn, int n) = nullptr;
    void (*pushlightuserdata)(LuaState* state, void* p) = nullptr;
    void (*createtable)(LuaState* state, int narr, int nrec) = nullptr;
    void (*getfield)(LuaState* state, int idx, const char* k) = nullptr;
    void (*setfield)(LuaState* state, int idx, const char* k) = nullptr;
    void (*rawgeti)(LuaState* state, int idx, int n) = nullptr;
    void (*rawseti)(LuaState* state, int idx, int n) = nullptr;
    int (*getmetatable)(LuaState* state, int objindex) = nullptr;
    int (*setmetatable)(LuaState* state, int objindex) = nullptr;
    int (*pcall)(LuaState* state, int nargs, int nresults, int errfunc) = nullptr;
    int (*next)(LuaState* state, int idx) = nullptr;
    std::size_t (*objlen)(LuaState* state, int idx) = nullptr;
};

inline void lua_pop(const LuaApi& api, LuaState* state, int count) {
    api.settop(state, -count - 1);
}

} // namespace tgwv2::bridge

#endif
