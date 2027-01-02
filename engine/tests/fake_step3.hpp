#ifndef TGWV2_FAKE_STEP3_HPP
#define TGWV2_FAKE_STEP3_HPP

#include <windows.h>

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <utility>

#include "bridge.hpp"
#include "bridge_spec.hpp"
#include "step.hpp"
#include "tests/fake_step1.hpp"

namespace tgwv2::fake_step3 {

using bridge::kLuaGlobalsIndex;
using bridge::kLuaOk;
using bridge::kLuaRegistryIndex;
using bridge::kLuaTBoolean;
using bridge::kLuaTFunction;
using bridge::kLuaTNil;
using bridge::kLuaTNumber;
using bridge::kLuaTString;
using bridge::kLuaTTable;
using bridge::LuaCFunction;
using bridge::LuaInteger;
using bridge::LuaNumber;
using bridge::LuaState;

inline constexpr int kLuaTLightUserdata = 2;

enum class LuaNResults : int {
    kMultiRet = -1,
    kZero = 0,
    kOne = 1,
    kTwo = 2,
    kThree = 3,
    kFive = 5,
    kSix = 6,
    kMax = 0x10000,
};

struct FakeVal {
    int type = kLuaTNil;
    int bool_val = 0;
    double num_val = 0.0;
    std::array<char, 640> str{};
    std::size_t str_len = 0;
    int table_id = -1;
    int closure_id = -1;
    void* ud = nullptr;
};

struct FakeEntry {
    bool used = false;
    std::array<char, 48> key{};
    std::size_t key_len = 0;
    FakeVal val{};
};

struct FakeTable {
    int mt_id = -1;
    std::array<FakeEntry, 36> entries{};
};

struct FakeClosure {
    LuaCFunction fn = nullptr;
    int nup = 0;
    std::array<FakeVal, 4> ups{};
};

struct FakeVm;
using PushLStringHook = void (*)(FakeVm*);

struct FakeVm {
    std::array<FakeVal, 64> stack{};
    int top = 0;
    int active_closure = -1;
    int globals_tid = 0;
    int registry_tid = 1;
    int localg_tid = -1;
    int sandbox_tid = -1;
    int blacklisted_count = 0;
    int orig_setup_calls = 0;
    int pcall_depth = 0;
    int pending_pcall_err = kLuaOk;
    int pushlstring_pcall_depth = 0;
    PushLStringHook on_pushlstring = nullptr;
    std::string_view reenter_expect{};
    bool reenter_read_ok = false;
    std::array<FakeTable, 256> tables{};
    int table_count = 0;
    std::array<FakeClosure, 512> closures{};
    int closure_count = 0;
};

struct FakeLuaScript {
    std::array<std::uint64_t, 4> pad{};
    std::uint64_t lua_state_ptr = 0;
};

struct FakeManagedState {
    std::array<std::uint64_t, 4> pad{};
    std::uint64_t script_ptr = 0;
};

struct Step3World {
    FakeVm vm1{};
    FakeVm vm2{};
    FakeLuaScript script1{};
    FakeLuaScript script2{};
    FakeManagedState managed1{};
    FakeManagedState managed2{};
};

inline Step3World& world() {
    static Step3World w{};
    return w;
}

inline FakeVm* as_vm(LuaState* state) {
    return reinterpret_cast<FakeVm*>(state);
}

inline LuaState* as_lua(FakeVm* vm) {
    return reinterpret_cast<LuaState*>(vm);
}

template <typename Ptr> Ptr addr_to_ptr(std::uint64_t raw) {
    Ptr ptr = nullptr;
    std::memcpy(static_cast<void*>(&ptr), &raw, sizeof(std::uintptr_t));
    return ptr;
}

inline FakeVal make_str(std::string_view text) {
    FakeVal v{.type = kLuaTString};
    const std::size_t n = std::min(text.size(), v.str.size() - 1U);
    if (n > 0U) {
        std::memcpy(v.str.data(), text.data(), n);
    }
    v.str[n] = '\0';
    v.str_len = n;
    return v;
}

inline FakeVal make_repeated_str(std::size_t count) {
    FakeVal v{.type = kLuaTString};
    const std::size_t n = std::min(count, v.str.size() - 1U);
    for (std::size_t i = 0; i < n; ++i) {
        v.str[i] = 'Z';
    }
    v.str[n] = '\0';
    v.str_len = n;
    return v;
}

inline int resolve_abs(const FakeVm* vm, int idx) {
    if (idx > 0) {
        return idx - 1;
    }
    if (idx < 0 && idx > kLuaGlobalsIndex) {
        return vm->top + idx;
    }
    return -1;
}

inline FakeVal read_slot(const FakeVm* vm, int idx) {
    if (idx == kLuaRegistryIndex) {
        return {.type = kLuaTTable, .table_id = vm->registry_tid};
    }
    if (idx == kLuaGlobalsIndex) {
        return {.type = kLuaTTable, .table_id = vm->globals_tid};
    }
    if (idx < kLuaGlobalsIndex) {
        const int up = (kLuaGlobalsIndex - idx) - 1;
        if (vm->active_closure >= 0 && vm->active_closure < vm->closure_count && up >= 0 &&
            up < vm->closures[static_cast<std::size_t>(vm->active_closure)].nup) {
            return vm->closures[static_cast<std::size_t>(vm->active_closure)].ups[static_cast<std::size_t>(up)];
        }
        return {};
    }
    const int pos = resolve_abs(vm, idx);
    if (pos < 0 || pos >= vm->top) {
        return {};
    }
    return vm->stack[static_cast<std::size_t>(pos)];
}

inline void push_val(FakeVm* vm, const FakeVal& v) {
    if (vm->top >= 0 && std::cmp_less(vm->top, vm->stack.size())) {
        vm->stack[static_cast<std::size_t>(vm->top)] = v;
        vm->top += 1;
    }
}

inline FakeVal table_get_str(const FakeVm* vm, int tid, std::string_view key) {
    if (tid < 0 || tid >= vm->table_count) {
        return {};
    }
    const FakeTable& tbl = vm->tables[static_cast<std::size_t>(tid)];
    for (const auto& e : tbl.entries) {
        if (e.used && e.key_len == key.size() && std::memcmp(e.key.data(), key.data(), key.size()) == 0) {
            return e.val;
        }
    }
    return {};
}

inline void table_set_str(FakeVm* vm, int tid, std::string_view key, const FakeVal& val) {
    if (tid < 0 || tid >= vm->table_count || key.size() >= 48U) {
        return;
    }
    FakeTable& tbl = vm->tables[static_cast<std::size_t>(tid)];
    for (auto& e : tbl.entries) {
        if (e.used && e.key_len == key.size() && std::memcmp(e.key.data(), key.data(), key.size()) == 0) {
            e.val = val;
            return;
        }
    }
    for (auto& e : tbl.entries) {
        if (!e.used) {
            e.used = true;
            e.key_len = key.size();
            std::memcpy(e.key.data(), key.data(), key.size());
            e.key[key.size()] = '\0';
            e.val = val;
            return;
        }
    }
}

inline int new_table(FakeVm* vm) {
    if (std::cmp_greater_equal(vm->table_count, vm->tables.size())) {
        return -1;
    }
    const int id = vm->table_count;
    vm->table_count += 1;
    vm->tables[static_cast<std::size_t>(id)] = {};
    return id;
}

inline int new_closure(FakeVm* vm, LuaCFunction fn, int nup) {
    if (std::cmp_greater_equal(vm->closure_count, vm->closures.size()) || nup < 0 || nup > 4) {
        return -1;
    }
    const int id = vm->closure_count;
    vm->closure_count += 1;
    FakeClosure& c = vm->closures[static_cast<std::size_t>(id)];
    c = {.fn = fn, .nup = nup};
    for (int i = 0; i < nup; ++i) {
        c.ups[static_cast<std::size_t>(i)] = read_slot(vm, (vm->top - nup) + i + 1);
    }
    vm->top -= nup;
    return id;
}

inline int fake_raw_entry_count(const FakeVm* vm, int tid) {
    if (tid < 0 || tid >= vm->table_count) {
        return -1;
    }
    int count = 0;
    for (const auto& e : vm->tables[static_cast<std::size_t>(tid)].entries) {
        if (e.used) {
            count += 1;
        }
    }
    return count;
}

// Unique volatile tags prevent ICF merging and guarantee unique >= 12-byte prologues.
[[gnu::noinline]] inline int fake_lua_gettop(LuaState* state) {
    const volatile int tag = 1001;
    static_cast<void>(tag);
    return as_vm(state)->top;
}
[[gnu::noinline]] inline void fake_lua_settop(LuaState* state, int idx) {
    const volatile int tag = 1002;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    const int max_top = static_cast<int>(vm->stack.size());
    const int raw = idx >= 0 ? idx : (vm->top + idx + 1);
    const int next = std::clamp(raw, 0, max_top);
    while (vm->top < next) {
        vm->stack[static_cast<std::size_t>(vm->top)] = {};
        vm->top += 1;
    }
    vm->top = next;
}
[[gnu::noinline]] inline void fake_lua_pushvalue(LuaState* state, int idx) {
    const volatile int tag = 1003;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    push_val(vm, read_slot(vm, idx));
}
[[gnu::noinline]] inline void fake_lua_remove(LuaState* state, int idx) {
    const volatile int tag = 1004;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    const int pos = resolve_abs(vm, idx);
    if (pos < 0 || pos >= vm->top) {
        return;
    }
    for (int i = pos; i + 1 < vm->top; ++i) {
        const auto cur = static_cast<std::size_t>(i);
        vm->stack[cur] = vm->stack[cur + 1U];
    }
    vm->top -= 1;
}
[[gnu::noinline]] inline int fake_lua_checkstack(LuaState* state, int sz) {
    const volatile int tag = 1005;
    static_cast<void>(tag);
    return (as_vm(state)->top + sz <= static_cast<int>(as_vm(state)->stack.size())) ? 1 : 0;
}
[[gnu::noinline]] inline int fake_lua_type(LuaState* state, int idx) {
    const volatile int tag = 1006;
    static_cast<void>(tag);
    return read_slot(as_vm(state), idx).type;
}
[[gnu::noinline]] inline int fake_lua_toboolean(LuaState* state, int idx) {
    const volatile int tag = 1007;
    static_cast<void>(tag);
    const FakeVal v = read_slot(as_vm(state), idx);
    return (v.type == kLuaTNil || (v.type == kLuaTBoolean && v.bool_val == 0)) ? 0 : 1;
}
[[gnu::noinline]] inline LuaInteger fake_lua_tointeger(LuaState* state, int idx) {
    const volatile int tag = 1008;
    static_cast<void>(tag);
    return static_cast<LuaInteger>(read_slot(as_vm(state), idx).num_val);
}
[[gnu::noinline]] inline LuaNumber fake_lua_tonumber(LuaState* state, int idx) {
    const volatile int tag = 1009;
    static_cast<void>(tag);
    return read_slot(as_vm(state), idx).num_val;
}
[[gnu::noinline]] inline const char* fake_lua_tolstring(LuaState* state, int idx, std::size_t* len) {
    const volatile int tag = 1010;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    const int pos = resolve_abs(vm, idx);
    if (pos < 0 || pos >= vm->top || vm->stack[static_cast<std::size_t>(pos)].type != kLuaTString) {
        return nullptr;
    }
    const FakeVal& v = vm->stack[static_cast<std::size_t>(pos)];
    if (len != nullptr) {
        *len = v.str_len;
    }
    return v.str.data();
}
[[gnu::noinline]] inline void fake_lua_pushnil(LuaState* state) {
    const volatile int tag = 1011;
    static_cast<void>(tag);
    push_val(as_vm(state), {});
}
[[gnu::noinline]] inline void fake_lua_pushboolean(LuaState* state, int b) {
    const volatile int tag = 1012;
    static_cast<void>(tag);
    push_val(as_vm(state), {.type = kLuaTBoolean, .bool_val = b != 0 ? 1 : 0});
}
[[gnu::noinline]] inline void fake_lua_pushinteger(LuaState* state, LuaInteger n) {
    const volatile int tag = 1013;
    static_cast<void>(tag);
    push_val(as_vm(state), {.type = kLuaTNumber, .num_val = static_cast<double>(n)});
}
[[gnu::noinline]] inline void fake_lua_pushnumber(LuaState* state, LuaNumber n) {
    const volatile int tag = 1014;
    static_cast<void>(tag);
    push_val(as_vm(state), {.type = kLuaTNumber, .num_val = n});
}
[[gnu::noinline]] inline void fake_lua_pushlstring(LuaState* state, const char* s, std::size_t len) {
    const volatile int tag = 1015;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    if (vm->on_pushlstring != nullptr) {
        const PushLStringHook hook = vm->on_pushlstring;
        vm->on_pushlstring = nullptr;
        hook(vm);
        if (vm->pending_pcall_err != kLuaOk) {
            return;
        }
    }
    push_val(vm, make_str({s != nullptr ? s : "", len}));
}
[[gnu::noinline]] inline void fake_lua_pushstring(LuaState* state, const char* s) {
    const volatile int tag = 1016;
    static_cast<void>(tag);
    push_val(as_vm(state), make_str(s != nullptr ? std::string_view(s) : std::string_view{}));
}
[[gnu::noinline]] inline void fake_lua_pushcclosure(LuaState* state, LuaCFunction fn, int n) {
    const volatile int tag = 1017;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    const int cid = new_closure(vm, fn, n);
    push_val(vm, {.type = kLuaTFunction, .closure_id = cid});
}
[[gnu::noinline]] inline void fake_lua_pushlightuserdata(LuaState* state, void* p) {
    const volatile int tag = 1018;
    static_cast<void>(tag);
    push_val(as_vm(state), {.type = kLuaTLightUserdata, .ud = p});
}
[[gnu::noinline]] inline void fake_lua_createtable(LuaState* state, int /*narr*/, int /*nrec*/) {
    const volatile int tag = 1019;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    push_val(vm, {.type = kLuaTTable, .table_id = new_table(vm)});
}
[[gnu::noinline]] inline void fake_lua_getfield(LuaState* state, int idx, const char* k) {
    const volatile int tag = 1020;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    const FakeVal tbl = read_slot(vm, idx);
    push_val(vm, tbl.type == kLuaTTable ? table_get_str(vm, tbl.table_id, k) : FakeVal{});
}
[[gnu::noinline]] inline void fake_lua_setfield(LuaState* state, int idx, const char* k) {
    const volatile int tag = 1021;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    const FakeVal tbl = read_slot(vm, idx);
    const FakeVal val = read_slot(vm, -1);
    vm->top -= 1;
    if (tbl.type == kLuaTTable) {
        table_set_str(vm, tbl.table_id, k, val);
    }
}
enum class LuaArrayIndex : int {
    kZero = 0,
    kMax = 0x10000,
};

struct TableIntSlot {
    int tid = -1;
    int index = 0;
};

inline FakeVal table_get_int(const FakeVm* vm, TableIntSlot slot) {
    std::array<char, 16> key{};
    const int klen = _snprintf(key.data(), key.size(), "#%d", slot.index);
    if (klen <= 0 || !std::cmp_less(klen, key.size())) {
        return {};
    }
    return table_get_str(vm, slot.tid, {key.data(), static_cast<std::size_t>(klen)});
}

[[gnu::noinline]] inline void fake_lua_rawgeti(LuaState* state, int idx, LuaArrayIndex n) {
    const volatile int tag = 1022;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    const FakeVal tbl = read_slot(vm, idx);
    push_val(vm, tbl.type == kLuaTTable ? table_get_int(vm, {.tid = tbl.table_id, .index = static_cast<int>(n)})
                                        : FakeVal{});
}
[[gnu::noinline]] inline void fake_lua_rawseti(LuaState* state, int idx, LuaArrayIndex n) {
    const volatile int tag = 1023;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    if (vm->top <= 0) {
        return;
    }
    const FakeVal val = read_slot(vm, -1);
    const FakeVal tbl = read_slot(vm, idx);
    vm->top -= 1;
    if (tbl.type != kLuaTTable) {
        return;
    }
    std::array<char, 16> key{};
    const int klen = _snprintf(key.data(), key.size(), "#%d", static_cast<int>(n));
    if (klen > 0 && std::cmp_less(klen, key.size())) {
        table_set_str(vm, tbl.table_id, {key.data(), static_cast<std::size_t>(klen)}, val);
    }
}
[[gnu::noinline]] inline int fake_lua_getmetatable(LuaState* state, int idx) {
    const volatile int tag = 1024;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    const FakeVal v = read_slot(vm, idx);
    if (v.type != kLuaTTable || v.table_id < 0 || v.table_id >= vm->table_count) {
        return 0;
    }
    const int mt = vm->tables[static_cast<std::size_t>(v.table_id)].mt_id;
    if (mt < 0) {
        return 0;
    }
    push_val(vm, {.type = kLuaTTable, .table_id = mt});
    return 1;
}
[[gnu::noinline]] inline int fake_lua_setmetatable(LuaState* state, int idx) {
    const volatile int tag = 1025;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    const FakeVal target = read_slot(vm, idx);
    const FakeVal mt = read_slot(vm, -1);
    vm->top -= 1;
    if (target.type == kLuaTTable && target.table_id >= 0 && target.table_id < vm->table_count) {
        vm->tables[static_cast<std::size_t>(target.table_id)].mt_id = mt.type == kLuaTTable ? mt.table_id : -1;
        return 1;
    }
    return 0;
}

struct SavedPrefix {
    std::array<FakeVal, 16> vals{};
    int count = 0;
    int fn_pos = 0;
};

inline SavedPrefix save_stack_prefix(const FakeVm* vm, int fn_pos) {
    SavedPrefix saved{.count = std::min(fn_pos, 16), .fn_pos = fn_pos};
    for (int i = 0; i < saved.count; ++i) {
        saved.vals[static_cast<std::size_t>(i)] = vm->stack[static_cast<std::size_t>(i)];
    }
    return saved;
}

inline void restore_stack_prefix(FakeVm* vm, const SavedPrefix& saved) {
    for (int i = 0; i < saved.count; ++i) {
        vm->stack[static_cast<std::size_t>(i)] = saved.vals[static_cast<std::size_t>(i)];
    }
    vm->top = saved.fn_pos;
}

inline int finish_pcall_results(FakeVm* vm, const SavedPrefix& saved, int ret_n, LuaNResults nresults) {
    if (ret_n < 0) {
        const FakeVal err_val = vm->top > 0 ? vm->stack[static_cast<std::size_t>(vm->top - 1)] : make_str("err");
        restore_stack_prefix(vm, saved);
        push_val(vm, err_val);
        return 2;
    }
    std::array<FakeVal, 8> rets{};
    const int base = vm->top - ret_n;
    for (int i = 0; i < ret_n && i < 8; ++i) {
        const auto src_idx = static_cast<std::size_t>(base) + static_cast<std::size_t>(i);
        rets[static_cast<std::size_t>(i)] = vm->stack[src_idx];
    }
    restore_stack_prefix(vm, saved);
    const int want = static_cast<int>(nresults);
    for (int i = 0; i < want && i < 8; ++i) {
        push_val(vm, i < ret_n ? rets[static_cast<std::size_t>(i)] : FakeVal{});
    }
    return kLuaOk;
}

[[gnu::noinline]] inline int fake_lua_pcall(LuaState* state, int nargs, LuaNResults nresults, int /*errfunc*/) {
    const volatile int tag = 1026;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    const int fn_pos = (vm->top - nargs) - 1;
    if (fn_pos < 0 || vm->stack[static_cast<std::size_t>(fn_pos)].type != kLuaTFunction) {
        vm->top = std::max(fn_pos, 0);
        push_val(vm, make_str("not_a_function"));
        return 2;
    }
    const int cid = vm->stack[static_cast<std::size_t>(fn_pos)].closure_id;
    if (cid < 0 || cid >= vm->closure_count || vm->closures[static_cast<std::size_t>(cid)].fn == nullptr) {
        vm->top = fn_pos;
        push_val(vm, make_str("bad_closure"));
        return 2;
    }
    const SavedPrefix saved = save_stack_prefix(vm, fn_pos);
    const int saved_closure = vm->active_closure;
    for (int i = 0; i < nargs; ++i) {
        const auto src_idx = static_cast<std::size_t>(fn_pos) + 1U + static_cast<std::size_t>(i);
        vm->stack[static_cast<std::size_t>(i)] = vm->stack[src_idx];
    }
    vm->top = nargs;
    vm->active_closure = cid;
    vm->pcall_depth += 1;
    const int ret_n = vm->closures[static_cast<std::size_t>(cid)].fn(state);
    vm->pcall_depth -= 1;
    vm->active_closure = saved_closure;
    if (vm->pending_pcall_err != kLuaOk) {
        const int err_code = vm->pending_pcall_err;
        vm->pending_pcall_err = kLuaOk;
        restore_stack_prefix(vm, saved);
        push_val(vm, make_str("not enough memory"));
        return err_code;
    }
    return finish_pcall_results(vm, saved, ret_n, nresults);
}
[[gnu::noinline]] inline int fake_lua_next(LuaState* state, int /*idx*/) {
    const volatile int tag = 1027;
    static_cast<void>(tag);
    FakeVm* vm = as_vm(state);
    if (vm->top > 0) {
        vm->top -= 1;
    }
    return 0;
}
[[gnu::noinline]] inline std::size_t fake_lua_objlen(LuaState* state, int idx) {
    const volatile int tag = 1028;
    static_cast<void>(tag);
    return read_slot(as_vm(state), idx).str_len;
}

inline int fake_blacklist_fn(LuaState* state) {
    FakeVm* vm = as_vm(state);
    if (vm->top >= 1 && vm->stack[0].type == kLuaTFunction) {
        vm->blacklisted_count += 1;
    }
    return 0;
}

inline int fake_orig_setup(LuaState* state) {
    as_vm(state)->orig_setup_calls += 1;
    return 0;
}

inline int fake_pg_require(LuaState* state) {
    FakeVm* vm = as_vm(state);
    std::size_t len = 0;
    const char* name = fake_lua_tolstring(state, 1, &len);
    if (name == nullptr) {
        return 0;
    }
    const std::string_view key(name, len);
    push_val(vm, table_get_str(vm, vm->globals_tid, key));
    return 1;
}

inline int fake_ok_cb(LuaState* state) {
    FakeVm* vm = as_vm(state);
    const double n = vm->top >= 1 ? vm->stack[0].num_val : 0.0;
    push_val(vm, {.type = kLuaTNumber, .num_val = n + 1.0});
    return 1;
}

inline int fake_err_cb(LuaState* state) {
    push_val(as_vm(state), make_str("synth_err"));
    return -1;
}

inline void init_vm(FakeVm& vm) {
    vm = {};
    vm.globals_tid = new_table(&vm);
    vm.registry_tid = new_table(&vm);
    const int mod_sandbox = new_table(&vm);
    vm.sandbox_tid = new_table(&vm);
    const int mod_saveload = new_table(&vm);
    vm.localg_tid = new_table(&vm);
    table_set_str(&vm, vm.sandbox_tid, "setup_custom_globals",
                  {.type = kLuaTFunction, .closure_id = new_closure(&vm, &fake_orig_setup, 0)});
    table_set_str(&vm, mod_sandbox, "Sandbox", {.type = kLuaTTable, .table_id = vm.sandbox_tid});
    table_set_str(&vm, mod_saveload, "Blacklist_Function",
                  {.type = kLuaTFunction, .closure_id = new_closure(&vm, &fake_blacklist_fn, 0)});
    table_set_str(&vm, vm.globals_tid, "Utils.Sandbox", {.type = kLuaTTable, .table_id = mod_sandbox});
    table_set_str(&vm, vm.globals_tid, "Utils.SaveLoad.Functions", {.type = kLuaTTable, .table_id = mod_saveload});
    table_set_str(&vm, vm.globals_tid, "PG_Require",
                  {.type = kLuaTFunction, .closure_id = new_closure(&vm, &fake_pg_require, 0)});
}

inline void init_world() {
    Step3World& w = world();
    init_vm(w.vm1);
    init_vm(w.vm2);
    w.script1.lua_state_ptr = reinterpret_cast<std::uint64_t>(&w.vm1);
    w.script2.lua_state_ptr = reinterpret_cast<std::uint64_t>(&w.vm2);
    w.managed1.script_ptr = reinterpret_cast<std::uint64_t>(&w.script1);
    w.managed2.script_ptr = reinterpret_cast<std::uint64_t>(&w.script2);
}

[[gnu::noinline]] inline void run_fake_init_sandbox(const void* managed_state) {
    const auto* ms = static_cast<const FakeManagedState*>(managed_state);
    const auto* sc = addr_to_ptr<const FakeLuaScript*>(ms->script_ptr);
    auto* vm = addr_to_ptr<FakeVm*>(sc->lua_state_ptr);
    const FakeVal setup_fn = table_get_str(vm, vm->sandbox_tid, "setup_custom_globals");
    push_val(vm, setup_fn);
    push_val(vm, {.type = kLuaTTable, .table_id = vm->sandbox_tid});
    push_val(vm, {.type = kLuaTTable, .table_id = vm->localg_tid});
    static_cast<void>(fake_lua_pcall(as_lua(vm), 2, LuaNResults::kZero, 0));
}

using CallGlobalHookFn = void (*)(void* managed_state, const char* func_name, void* args);

inline CallGlobalHookFn& call_global_observer() {
    static CallGlobalHookFn fn = nullptr;
    return fn;
}

[[gnu::noinline]] inline void __fastcall fake_call_global_function(void* managed_state, const char* func_name,
                                                                   void* args) {
    std::array<volatile std::uint64_t, 2> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(managed_state);
    guard[1] = reinterpret_cast<std::uintptr_t>(func_name);
    if (managed_state == nullptr || func_name == nullptr) {
        return;
    }
    if (std::strcmp(func_name, "PG_Initialize_Sandbox") == 0) {
        run_fake_init_sandbox(managed_state);
        return;
    }
    if (const CallGlobalHookFn cb = call_global_observer(); cb != nullptr) {
        cb(managed_state, func_name, args);
    }
}

[[gnu::noinline]] inline void __cdecl fake_lua_close(LuaState* state) {
    std::array<volatile std::uint64_t, 8> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(state);
    if (state != nullptr) {
        as_vm(state)->top = 0;
    }
}

inline std::array<const void*, bridge_spec::kApiCount> api_pointers() {
    return {
        reinterpret_cast<const void*>(&fake_lua_gettop),
        reinterpret_cast<const void*>(&fake_lua_settop),
        reinterpret_cast<const void*>(&fake_lua_pushvalue),
        reinterpret_cast<const void*>(&fake_lua_remove),
        reinterpret_cast<const void*>(&fake_lua_checkstack),
        reinterpret_cast<const void*>(&fake_lua_type),
        reinterpret_cast<const void*>(&fake_lua_toboolean),
        reinterpret_cast<const void*>(&fake_lua_tointeger),
        reinterpret_cast<const void*>(&fake_lua_tonumber),
        reinterpret_cast<const void*>(&fake_lua_tolstring),
        reinterpret_cast<const void*>(&fake_lua_pushnil),
        reinterpret_cast<const void*>(&fake_lua_pushboolean),
        reinterpret_cast<const void*>(&fake_lua_pushinteger),
        reinterpret_cast<const void*>(&fake_lua_pushnumber),
        reinterpret_cast<const void*>(&fake_lua_pushlstring),
        reinterpret_cast<const void*>(&fake_lua_pushstring),
        reinterpret_cast<const void*>(&fake_lua_pushcclosure),
        reinterpret_cast<const void*>(&fake_lua_pushlightuserdata),
        reinterpret_cast<const void*>(&fake_lua_createtable),
        reinterpret_cast<const void*>(&fake_lua_getfield),
        reinterpret_cast<const void*>(&fake_lua_setfield),
        reinterpret_cast<const void*>(&fake_lua_rawgeti),
        reinterpret_cast<const void*>(&fake_lua_rawseti),
        reinterpret_cast<const void*>(&fake_lua_getmetatable),
        reinterpret_cast<const void*>(&fake_lua_setmetatable),
        reinterpret_cast<const void*>(&fake_lua_pcall),
        reinterpret_cast<const void*>(&fake_lua_next),
        reinterpret_cast<const void*>(&fake_lua_objlen),
    };
}

struct WriteBridgeSpecOpts {
    DWORD image_size_override = 0;
    unsigned long log_only = 1;
    bool corrupt_hook_prologue = false;
    bool corrupt_api_prologue = false;
};

inline int append_api_lines(std::array<char, bridge_spec::kMaxSpecBytes>& buf, int pos, bool corrupt_api) {
    const auto ptrs = api_pointers();
    for (std::size_t i = 0; i < bridge_spec::kApiCount; ++i) {
        std::array<char, 25> api_hex{};
        const bool bad = corrupt_api && i == static_cast<std::size_t>(bridge_spec::ApiId::kTonumber);
        fake_step1::encode_hex(static_cast<const unsigned char*>(ptrs[i]), 12U, bad, api_hex.data());
        const int n = _snprintf(buf.data() + pos, buf.size() - static_cast<std::size_t>(pos), "%.*s=0x%lx:%s\n",
                                static_cast<int>(bridge_spec::kApiKeys[i].size()), bridge_spec::kApiKeys[i].data(),
                                static_cast<unsigned long>(fake_step1::rva_of(ptrs[i])), api_hex.data());
        if (n <= 0 || static_cast<std::size_t>(pos) + static_cast<std::size_t>(n) >= buf.size()) {
            return -1;
        }
        pos += n;
    }
    return pos;
}

inline int format_bridge_spec(std::array<char, bridge_spec::kMaxSpecBytes>& buf, WriteBridgeSpecOpts opts,
                              DWORD img_size) {
    const auto* cg_bytes = reinterpret_cast<const unsigned char*>(&fake_call_global_function);
    const auto* lc_bytes = reinterpret_cast<const unsigned char*>(&fake_lua_close);
    const unsigned long cg_patch = fake_step1::detect_patch_len(cg_bytes);
    const unsigned long lc_patch = fake_step1::detect_patch_len(lc_bytes);
    if (cg_patch < 5UL || lc_patch < 5UL) {
        return -1;
    }
    std::array<char, 33> cg_hex{};
    std::array<char, 33> lc_hex{};
    fake_step1::encode_hex(cg_bytes, 16U, opts.corrupt_hook_prologue, cg_hex.data());
    fake_step1::encode_hex(lc_bytes, 16U, false, lc_hex.data());
    const int head = _snprintf(buf.data(), buf.size(),
                               "schema=3\nbuild=17044257\nimage_size=0x%lx\nlog_only=%lu\n"
                               "off_managed_script=0x%zx\noff_script_state=0x%zx\n"
                               "call_global_rva=0x%lx\ncall_global_patch_len=%lu\ncall_global_prologue=%s\n"
                               "lua_close_rva=0x%lx\nlua_close_patch_len=%lu\nlua_close_prologue=%s\n",
                               static_cast<unsigned long>(img_size), opts.log_only,
                               offsetof(FakeManagedState, script_ptr), offsetof(FakeLuaScript, lua_state_ptr),
                               static_cast<unsigned long>(fake_step1::rva_of(cg_bytes)), cg_patch, cg_hex.data(),
                               static_cast<unsigned long>(fake_step1::rva_of(lc_bytes)), lc_patch, lc_hex.data());
    if (head <= 0 || static_cast<std::size_t>(head) >= buf.size()) {
        return -1;
    }
    return append_api_lines(buf, head, opts.corrupt_api_prologue);
}

inline bool write_bridge_spec(const Path& out_path, WriteBridgeSpecOpts opts) {
    init_world();
    const DWORD img_size = fake_step1::current_image_size(opts.image_size_override);
    std::array<char, bridge_spec::kMaxSpecBytes> buf{};
    const int pos = format_bridge_spec(buf, opts, img_size);
    return fake_step1::write_bytes_file(out_path, buf.data(), pos);
}

inline bool wait_for_bridge_patch(unsigned char orig_cg, unsigned char orig_lc) {
    const auto* cg = reinterpret_cast<const unsigned char*>(&fake_call_global_function);
    const auto* lc = reinterpret_cast<const unsigned char*>(&fake_lua_close);
    for (int i = 0; i < 300; ++i) {
        if (cg[0] != orig_cg && lc[0] != orig_lc) {
            return true;
        }
        Sleep(10);
    }
    return false;
}

struct MemberRef {
    std::string_view global;
    std::string_view name;
};

inline FakeVal lookup_global_member(FakeVm& vm, MemberRef ref) {
    const int env_mt = vm.tables[static_cast<std::size_t>(vm.localg_tid)].mt_id;
    const FakeVal idx_tbl = table_get_str(&vm, env_mt, "__index");
    const FakeVal proxy = table_get_str(&vm, idx_tbl.table_id, ref.global);
    if (proxy.type != kLuaTTable || proxy.table_id < 0) {
        return {};
    }
    const int proxy_mt = vm.tables[static_cast<std::size_t>(proxy.table_id)].mt_id;
    const FakeVal backing = table_get_str(&vm, proxy_mt, "__index");
    return table_get_str(&vm, backing.table_id, ref.name);
}

inline FakeVal lookup_v2engine_member(FakeVm& vm, std::string_view name) {
    return lookup_global_member(vm, {.global = "V2Engine", .name = name});
}

inline int invoke_global_prim(FakeVm& vm, MemberRef ref, const FakeVal* args, int nargs, LuaNResults nres) {
    push_val(&vm, lookup_global_member(vm, ref));
    for (int i = 0; i < nargs; ++i) {
        push_val(&vm, args[i]);
    }
    return fake_lua_pcall(as_lua(&vm), nargs, nres, 0);
}

inline int invoke_prim(FakeVm& vm, std::string_view name, const FakeVal* args, int nargs, LuaNResults nres) {
    return invoke_global_prim(vm, {.global = "V2Engine", .name = name}, args, nargs, nres);
}

inline int check_readonly_and_ping(FakeVm& vm) {
    const int env_mt = vm.tables[static_cast<std::size_t>(vm.localg_tid)].mt_id;
    const FakeVal proxy = table_get_str(&vm, table_get_str(&vm, env_mt, "__index").table_id, "V2Engine");
    const int proxy_mt = vm.tables[static_cast<std::size_t>(proxy.table_id)].mt_id;
    const FakeVal mt_tag = table_get_str(&vm, proxy_mt, "__metatable");
    if (std::string_view(mt_tag.str.data(), mt_tag.str_len) != "V2Engine") {
        return 61;
    }
    push_val(&vm, table_get_str(&vm, proxy_mt, "__newindex"));
    if (fake_lua_pcall(as_lua(&vm), 0, LuaNResults::kZero, 0) != kLuaOk) {
        return 62;
    }
    const FakeVal ping_arg = make_str("ok");
    if (invoke_prim(vm, "Ping", &ping_arg, 1, LuaNResults::kOne) != kLuaOk) {
        return 63;
    }
    const FakeVal pong = read_slot(&vm, -1);
    vm.top -= 1;
    if (pong.type != kLuaTString || std::string_view(pong.str.data(), pong.str_len) != "ok") {
        return 64;
    }
    if (invoke_prim(vm, "Ping", nullptr, 0, LuaNResults::kTwo) != kLuaOk || read_slot(&vm, -2).type != kLuaTNil) {
        return 65;
    }
    vm.top -= 2;
    return 0;
}

inline bool check_log_rejects(FakeVm& vm) {
    const std::array<FakeVal, 2> bad_lvl = {make_str("TRACE"), make_str("x")};
    if (invoke_prim(vm, "Log", bad_lvl.data(), 2, LuaNResults::kTwo) != kLuaOk || read_slot(&vm, -2).type != kLuaTNil) {
        return false;
    }
    vm.top -= 2;
    const std::array<FakeVal, 2> long_msg = {make_str("INFO"), make_repeated_str(520U)};
    if (invoke_prim(vm, "Log", long_msg.data(), 2, LuaNResults::kTwo) != kLuaOk ||
        read_slot(&vm, -2).type != kLuaTNil) {
        return false;
    }
    vm.top -= 2;
    return true;
}

inline int check_info_log_invoke(FakeVm& vm, bool expect_log_only) {
    if (invoke_prim(vm, "Get_Info", nullptr, 0, LuaNResults::kOne) != kLuaOk) {
        return 71;
    }
    const FakeVal info = read_slot(&vm, -1);
    vm.top -= 1;
    if (info.type != kLuaTTable || table_get_str(&vm, info.table_id, "abi_version").num_val != 1.0 ||
        table_get_str(&vm, info.table_id, "log_only").bool_val != (expect_log_only ? 1 : 0)) {
        return 72;
    }
    if (!check_log_rejects(vm)) {
        return 76;
    }
    const std::array<FakeVal, 2> log_args = {make_str("INFO"), make_str("hello\nbridge")};
    if (invoke_prim(vm, "Log", log_args.data(), 2, LuaNResults::kOne) != kLuaOk || read_slot(&vm, -1).bool_val != 1) {
        return 73;
    }
    vm.top -= 1;
    const std::array<FakeVal, 2> ok_args = {
        FakeVal{.type = kLuaTFunction, .closure_id = new_closure(&vm, &fake_ok_cb, 0)},
        FakeVal{.type = kLuaTNumber, .num_val = 41.0},
    };
    if (invoke_prim(vm, "Safe_Invoke", ok_args.data(), 2, LuaNResults::kTwo) != kLuaOk ||
        read_slot(&vm, -2).bool_val != 1 || read_slot(&vm, -1).num_val != 42.0) {
        return 74;
    }
    vm.top -= 2;
    const FakeVal err_arg = {.type = kLuaTFunction, .closure_id = new_closure(&vm, &fake_err_cb, 0)};
    if (invoke_prim(vm, "Safe_Invoke", &err_arg, 1, LuaNResults::kTwo) != kLuaOk || read_slot(&vm, -2).bool_val != 0 ||
        std::string_view(read_slot(&vm, -1).str.data(), read_slot(&vm, -1).str_len) != "synth_err") {
        return 75;
    }
    vm.top -= 2;
    return 0;
}

inline bool check_invalid_kv_keys(FakeVm& vm) {
    const std::array<FakeVal, 2> bad_set = {make_str("bad\nkey"), make_str("v")};
    const FakeVal bad_key = make_str("bad key");
    if (invoke_prim(vm, "KV_Set", bad_set.data(), 2, LuaNResults::kTwo) != kLuaOk ||
        read_slot(&vm, -2).type != kLuaTNil) {
        return false;
    }
    vm.top -= 2;
    if (invoke_prim(vm, "KV_Get", &bad_key, 1, LuaNResults::kTwo) != kLuaOk || read_slot(&vm, -2).type != kLuaTNil) {
        return false;
    }
    vm.top -= 2;
    if (invoke_prim(vm, "KV_Del", &bad_key, 1, LuaNResults::kTwo) != kLuaOk || read_slot(&vm, -2).type != kLuaTNil) {
        return false;
    }
    vm.top -= 2;
    return true;
}

inline bool expect_kv_nil(FakeVm& vm, std::string_view key) {
    const FakeVal key_arg = make_str(key);
    if (invoke_prim(vm, "KV_Get", &key_arg, 1, LuaNResults::kOne) != kLuaOk || read_slot(&vm, -1).type != kLuaTNil) {
        return false;
    }
    vm.top -= 1;
    return true;
}

inline bool expect_kv_set_err(FakeVm& vm, std::string_view key, std::string_view val) {
    const std::array<FakeVal, 2> pair = {make_str(key), make_str(val)};
    if (invoke_prim(vm, "KV_Set", pair.data(), 2, LuaNResults::kTwo) != kLuaOk || read_slot(&vm, -2).type != kLuaTNil) {
        return false;
    }
    vm.top -= 2;
    return true;
}

inline bool check_kv_log_only(FakeVm& vm) {
    if (!check_invalid_kv_keys(vm) || !expect_kv_set_err(vm, "df.key", "val1")) {
        return false;
    }
    if (invoke_prim(vm, "KV_Clear", nullptr, 0, LuaNResults::kTwo) != kLuaOk || read_slot(&vm, -2).type != kLuaTNil) {
        return false;
    }
    vm.top -= 2;
    return expect_kv_nil(vm, "df.key");
}

inline bool expect_kv_set_ok(FakeVm& vm, std::string_view key, const FakeVal& val) {
    const std::array<FakeVal, 2> pair = {make_str(key), val};
    if (invoke_prim(vm, "KV_Set", pair.data(), 2, LuaNResults::kOne) != kLuaOk || read_slot(&vm, -1).bool_val != 1) {
        return false;
    }
    vm.top -= 1;
    return true;
}

inline bool check_kv_saturation_and_clear(FakeVm& vm) {
    for (std::size_t i = 0; i < kKvMaxEntries; ++i) {
        std::array<char, 16> name{};
        const int n = _snprintf(name.data(), name.size(), "slot.%lu", static_cast<unsigned long>(i));
        if (!expect_kv_set_ok(vm, {name.data(), static_cast<std::size_t>(n)}, make_str("v"))) {
            return false;
        }
    }
    // Overwriting an existing key succeeds; adding key kKvMaxEntries+1 fails closed.
    if (!expect_kv_set_ok(vm, "slot.0", make_str("v2")) || !expect_kv_set_err(vm, "slot.overflow", "x")) {
        return false;
    }
    if (invoke_prim(vm, "KV_Clear", nullptr, 0, LuaNResults::kOne) != kLuaOk || read_slot(&vm, -1).bool_val != 1) {
        return false;
    }
    vm.top -= 1;
    return expect_kv_nil(vm, "slot.0");
}

inline bool check_large_kv_roundtrip(FakeVm& vm) {
    const FakeVal big_val = make_repeated_str(600U);
    if (!expect_kv_set_ok(vm, "df.big", big_val)) {
        return false;
    }
    const FakeVal key_arg = make_str("df.big");
    if (invoke_prim(vm, "KV_Get", &key_arg, 1, LuaNResults::kOne) != kLuaOk) {
        return false;
    }
    const FakeVal got = read_slot(&vm, -1);
    vm.top -= 1;
    if (got.type != kLuaTString || got.str_len != 600U || std::memcmp(got.str.data(), big_val.str.data(), 600U) != 0) {
        return false;
    }
    if (invoke_prim(vm, "KV_Del", &key_arg, 1, LuaNResults::kOne) != kLuaOk || read_slot(&vm, -1).bool_val != 1) {
        return false;
    }
    vm.top -= 1;
    return true;
}

inline bool check_kv_cross_vm(Step3World& w) {
    if (!check_invalid_kv_keys(w.vm1) || !check_large_kv_roundtrip(w.vm1) || !check_kv_saturation_and_clear(w.vm1)) {
        return false;
    }
    const std::array<FakeVal, 2> set_args = {make_str("df.key"), make_str("val1")};
    const FakeVal key_arg = make_str("df.key");
    if (invoke_prim(w.vm1, "KV_Set", set_args.data(), 2, LuaNResults::kOne) != kLuaOk ||
        read_slot(&w.vm1, -1).bool_val != 1) {
        return false;
    }
    w.vm1.top -= 1;
    fake_call_global_function(&w.managed2, "PG_Initialize_Sandbox", nullptr);
    if (invoke_prim(w.vm2, "KV_Get", &key_arg, 1, LuaNResults::kOne) != kLuaOk) {
        return false;
    }
    const FakeVal got = read_slot(&w.vm2, -1);
    w.vm2.top -= 1;
    if (got.type != kLuaTString || std::string_view(got.str.data(), got.str_len) != "val1") {
        return false;
    }
    if (invoke_prim(w.vm2, "KV_Del", &key_arg, 1, LuaNResults::kOne) != kLuaOk || read_slot(&w.vm2, -1).bool_val != 1) {
        return false;
    }
    w.vm2.top -= 1;
    if (invoke_prim(w.vm1, "KV_Get", &key_arg, 1, LuaNResults::kOne) != kLuaOk ||
        read_slot(&w.vm1, -1).type != kLuaTNil) {
        return false;
    }
    w.vm1.top -= 1;
    fake_lua_close(as_lua(&w.vm2));
    return true;
}

inline bool check_missing_blacklist_fail_closed(Step3World& w) {
    // Strip Blacklist_Function on vm2 before attaching; bridge must refuse to wrap Sandbox.
    table_set_str(&w.vm2, w.vm2.globals_tid, "Utils.SaveLoad.Functions", {});
    const int before_setup = table_get_str(&w.vm2, w.vm2.sandbox_tid, "setup_custom_globals").closure_id;
    fake_call_global_function(&w.managed2, "PG_Initialize_Sandbox", nullptr);
    const int after_setup = table_get_str(&w.vm2, w.vm2.sandbox_tid, "setup_custom_globals").closure_id;
    const int mt_id = w.vm2.tables[static_cast<std::size_t>(w.vm2.localg_tid)].mt_id;
    return before_setup == after_setup && mt_id == -1;
}

inline int invoke_tgwv2(FakeVm& vm, std::string_view name, const FakeVal* args, int nargs, LuaNResults nres) {
    return invoke_global_prim(vm, {.global = "TGWV2", .name = name}, args, nargs, nres);
}

inline bool expect_tgwv2_bool(FakeVm& vm, const char* fn, const FakeVal* arg, LuaNResults nres, int want_bool) {
    if (invoke_tgwv2(vm, fn, arg, arg != nullptr ? 1 : 0, nres) != kLuaOk) {
        return false;
    }
    const int n = static_cast<int>(nres);
    const bool ok = read_slot(&vm, -n).bool_val == want_bool;
    vm.top -= n;
    return ok;
}

inline bool expect_tgwv2_str(FakeVm& vm, const char* fn, std::string_view expected, bool prefix_only) {
    if (invoke_tgwv2(vm, fn, nullptr, 0, LuaNResults::kOne) != kLuaOk) {
        return false;
    }
    const FakeVal got = read_slot(&vm, -1);
    vm.top -= 1;
    if (got.type != kLuaTString) {
        return false;
    }
    const std::string_view view(got.str.data(), got.str_len);
    return prefix_only ? view.starts_with(expected) : view == expected;
}

inline bool expect_mod_call_err(FakeVm& vm, const FakeVal* args, int nargs, std::string_view err_prefix) {
    if (invoke_tgwv2(vm, "Mod_Call", args, nargs, LuaNResults::kTwo) != kLuaOk) {
        return false;
    }
    const FakeVal first = read_slot(&vm, -2);
    const FakeVal second = read_slot(&vm, -1);
    vm.top -= 2;
    return first.type == kLuaTNil && second.type == kLuaTString &&
           std::string_view(second.str.data(), second.str_len).starts_with(err_prefix);
}

inline bool expect_mod_call_unavailable(FakeVm& vm) {
    const std::array<FakeVal, 3> args = {make_str("core_lib"), make_str("echo"), make_str("v2")};
    return expect_mod_call_err(vm, args.data(), 3, "ERR_MOD_HOOK_UNAVAILABLE");
}

inline bool check_server_mod_call(FakeVm& vm) {
    const std::array<FakeVal, 3> ok_args = {make_str("core_lib"), make_str("echo"), make_str("v2")};
    if (invoke_tgwv2(vm, "Mod_Call", ok_args.data(), 3, LuaNResults::kOne) != kLuaOk) {
        return false;
    }
    const FakeVal res = read_slot(&vm, -1);
    vm.top -= 1;
    if (res.type != kLuaTString || std::string_view(res.str.data(), res.str_len) != "core_lib:v2") {
        return false;
    }
    const std::array<FakeVal, 3> missing_args = {make_str("core_lib"), make_str("missing"), make_str("v2")};
    const std::array<FakeVal, 1> short_args = {make_str("core_lib")};
    return expect_mod_call_err(vm, missing_args.data(), 3, "ERR_MOD_HOOK_UNAVAILABLE") &&
           expect_mod_call_err(vm, short_args.data(), 1, "ERR_BAD_ARG");
}

inline bool check_tgwv2_read_and_dryrun(FakeVm& vm) {
    if (!expect_tgwv2_str(vm, "Settings_Read", "{", true) ||
        !expect_tgwv2_str(vm, "DLL_State_Read",
                          R"({"is_test_kit":true,"core_loaded":true,"core_crash_stopped":false,"discovered":[)",
                          true)) {
        return false;
    }
    const FakeVal obj = make_str(R"({"schema":1})");
    const FakeVal empty_mods = make_str(R"({"mods":[]})");
    return expect_tgwv2_bool(vm, "Settings_Write", &obj, LuaNResults::kTwo, 0) &&
           expect_tgwv2_bool(vm, "DLL_List_Write", &empty_mods, LuaNResults::kTwo, 0) &&
           expect_tgwv2_bool(vm, "Request_Restart", nullptr, LuaNResults::kOne, 0) &&
           expect_tgwv2_bool(vm, "Core_Reset_Crash_Stop", nullptr, LuaNResults::kOne, 0) &&
           expect_mod_call_unavailable(vm);
}

inline std::string_view expected_dll_state_prefix(bool core_loaded, bool core_crash_stopped) {
    if (core_loaded && core_crash_stopped) {
        return R"({"is_test_kit":true,"core_loaded":true,"core_crash_stopped":true,"discovered":[)";
    }
    if (core_loaded) {
        return R"({"is_test_kit":true,"core_loaded":true,"core_crash_stopped":false,"discovered":[)";
    }
    if (core_crash_stopped) {
        return R"({"is_test_kit":true,"core_loaded":false,"core_crash_stopped":true,"discovered":[)";
    }
    return R"({"is_test_kit":true,"core_loaded":false,"core_crash_stopped":false,"discovered":[)";
}

struct Tgwv2WriteExpect {
    bool core_loaded = true;
    bool core_crash_stopped = false;
    bool client_mode = false;
    bool reset_core_stop = false;
};

inline void reenter_settings_read_hook(FakeVm* vm) {
    vm->reenter_read_ok = expect_tgwv2_str(*vm, "Settings_Read", vm->reenter_expect, false);
}

inline void fail_pushlstring_errmem_hook(FakeVm* vm) {
    vm->pushlstring_pcall_depth = vm->pcall_depth;
    vm->pending_pcall_err = 4;
}

struct StoreReadExpect {
    std::string_view settings{};
    std::string_view state{};
};

inline bool check_store_read_reentrancy_and_oom(FakeVm& vm, StoreReadExpect expect) {
    vm.reenter_expect = expect.settings;
    vm.reenter_read_ok = false;
    vm.on_pushlstring = &reenter_settings_read_hook;
    if (!expect_tgwv2_str(vm, "Settings_Read", expect.settings, false) || !vm.reenter_read_ok) {
        return false;
    }
    vm.reenter_read_ok = false;
    vm.on_pushlstring = &reenter_settings_read_hook;
    if (!expect_tgwv2_str(vm, "DLL_State_Read", expect.state, true) || !vm.reenter_read_ok) {
        return false;
    }
    vm.pushlstring_pcall_depth = 0;
    vm.on_pushlstring = &fail_pushlstring_errmem_hook;
    if (invoke_tgwv2(vm, "Settings_Read", nullptr, 0, LuaNResults::kOne) != kLuaOk) {
        return false;
    }
    const FakeVal oom_res = read_slot(&vm, -1);
    vm.top -= 1;
    if (oom_res.type != kLuaTNil || vm.pushlstring_pcall_depth < 2) {
        return false;
    }
    return expect_tgwv2_str(vm, "Settings_Read", expect.settings, false);
}

inline bool check_tgwv2_writes(FakeVm& vm, const Tgwv2WriteExpect& expect = {}) {
    const FakeVal bad = make_str("not-json");
    constexpr std::string_view kSaved = R"({"schema":1,"ui":{"do_not_show_dll_warning":true},"mods":{}})";
    const FakeVal good = make_str(kSaved);
    const FakeVal empty_mods = make_str(R"({"mods":[]})");
    const std::string_view expected_state = expected_dll_state_prefix(expect.core_loaded, expect.core_crash_stopped);
    // Even with log_only=0, a runner tgwv2_run.marker forces is_test_kit=true and refuses Steam restart.
    const bool base_ok = expect_tgwv2_str(vm, "DLL_State_Read", expected_state, true) &&
                         expect_tgwv2_bool(vm, "Request_Restart", nullptr, LuaNResults::kOne, 0) &&
                         expect_tgwv2_bool(vm, "Settings_Write", &bad, LuaNResults::kTwo, 0) &&
                         expect_tgwv2_bool(vm, "Settings_Write", &good, LuaNResults::kOne, 1) &&
                         expect_tgwv2_str(vm, "Settings_Read", kSaved, false) &&
                         check_store_read_reentrancy_and_oom(vm, {.settings = kSaved, .state = expected_state}) &&
                         expect_tgwv2_bool(vm, "DLL_List_Write", &bad, LuaNResults::kTwo, 0) &&
                         expect_tgwv2_bool(vm, "DLL_List_Write", &empty_mods, LuaNResults::kOne, 1);
    if (!base_ok) {
        return false;
    }
    if (expect.reset_core_stop) {
        const std::string_view after_reset = expected_dll_state_prefix(false, false);
        if (!expect_tgwv2_bool(vm, "Core_Reset_Crash_Stop", nullptr, LuaNResults::kOne, 1) ||
            !expect_tgwv2_str(vm, "DLL_State_Read", after_reset, true)) {
            return false;
        }
    } else if (!expect.core_crash_stopped &&
               !expect_tgwv2_bool(vm, "Core_Reset_Crash_Stop", nullptr, LuaNResults::kOne, 1)) {
        return false;
    }
    return expect.client_mode ? expect_mod_call_unavailable(vm) : check_server_mod_call(vm);
}

inline bool check_workshop_store_if_requested(FakeVm& vm, bool expect_log_only, bool expect_workshop_store) {
    if (!expect_workshop_store) {
        return true;
    }
    // Server process MUST NEVER expose TGWV2.Graphics or TGWV2.Remains.
    if (lookup_global_member(vm, {.global = "TGWV2", .name = "Graphics"}).type != kLuaTNil ||
        lookup_global_member(vm, {.global = "TGWV2", .name = "Remains"}).type != kLuaTNil) {
        return false;
    }
    return expect_log_only ? check_tgwv2_read_and_dryrun(vm) : check_tgwv2_writes(vm);
}

inline int verify_step3_bridge(unsigned char orig_cg, unsigned char orig_lc, bool expect_log_only,
                               bool expect_workshop_store = false) {
    if (!wait_for_bridge_patch(orig_cg, orig_lc)) {
        return 51;
    }
    Sleep(20);
    Step3World& w = world();
    fake_call_global_function(&w.managed1, "PG_Frame_Update", nullptr);
    if (w.vm1.orig_setup_calls != 0) {
        return 52;
    }
    fake_call_global_function(&w.managed1, "PG_Initialize_Sandbox", nullptr);
    const int wrapped_cid = table_get_str(&w.vm1, w.vm1.sandbox_tid, "setup_custom_globals").closure_id;
    // Second PG_Initialize_Sandbox on the same VM must be idempotent (no double-wrap).
    fake_call_global_function(&w.managed1, "PG_Initialize_Sandbox", nullptr);
    if (w.vm1.orig_setup_calls != 2 ||
        table_get_str(&w.vm1, w.vm1.sandbox_tid, "setup_custom_globals").closure_id != wrapped_cid ||
        fake_raw_entry_count(&w.vm1, w.vm1.localg_tid) != 0 || w.vm1.blacklisted_count < 10) {
        return 53;
    }
    if (const int err = check_readonly_and_ping(w.vm1); err != 0) {
        return err;
    }
    if (const int err = check_info_log_invoke(w.vm1, expect_log_only); err != 0) {
        return err;
    }
    if (expect_log_only && !check_missing_blacklist_fail_closed(w)) {
        return 56;
    }
    const bool kv_ok = expect_log_only ? check_kv_log_only(w.vm1) : check_kv_cross_vm(w);
    if (!kv_ok) {
        return 55;
    }
    if (!check_workshop_store_if_requested(w.vm1, expect_log_only, expect_workshop_store)) {
        return 57;
    }
    fake_lua_close(as_lua(&w.vm1));
    return 0;
}

struct ClientBridgeExpect {
    bool log_only = false;
    bool core_loaded = false;
    bool core_crash_stopped = false;
    bool reset_core_stop = false;
};

inline int verify_client_bridge(unsigned char orig_cg, unsigned char orig_lc, const ClientBridgeExpect& expect) {
    if (!wait_for_bridge_patch(orig_cg, orig_lc)) {
        return 81;
    }
    Sleep(20);
    Step3World& w = world();
    fake_call_global_function(&w.managed1, "PG_Initialize_Sandbox", nullptr);
    const int env_mt = w.vm1.tables[static_cast<std::size_t>(w.vm1.localg_tid)].mt_id;
    const FakeVal idx_tbl = table_get_str(&w.vm1, env_mt, "__index");
    if (env_mt < 0 || idx_tbl.type != kLuaTTable) {
        return 82;
    }
    // Client bridge MUST NEVER expose V2Engine or load TGWV2_DeepFront.dll.
    if (table_get_str(&w.vm1, idx_tbl.table_id, "V2Engine").type != kLuaTNil ||
        GetModuleHandleW(L"TGWV2_DeepFront.dll") != nullptr) {
        return 83;
    }
    const FakeVal tgwv2 = table_get_str(&w.vm1, idx_tbl.table_id, "TGWV2");
    if (tgwv2.type != kLuaTTable || tgwv2.table_id < 0 || w.vm1.blacklisted_count < 6) {
        return 84;
    }
    const int proxy_mt = w.vm1.tables[static_cast<std::size_t>(tgwv2.table_id)].mt_id;
    const FakeVal mt_tag = table_get_str(&w.vm1, proxy_mt, "__metatable");
    if (std::string_view(mt_tag.str.data(), mt_tag.str_len) != "TGWV2") {
        return 85;
    }
    const Tgwv2WriteExpect write_expect{
        .core_loaded = expect.core_loaded,
        .core_crash_stopped = expect.core_crash_stopped,
        .client_mode = true,
        .reset_core_stop = expect.reset_core_stop,
    };
    const bool store_ok =
        expect.log_only ? check_tgwv2_read_and_dryrun(w.vm1) : check_tgwv2_writes(w.vm1, write_expect);
    if (!store_ok) {
        return 86;
    }
    fake_lua_close(as_lua(&w.vm1));
    return 0;
}

struct SubMethodRef {
    std::string_view sub;
    std::string_view fn;
};

inline int invoke_tgwv2_sub(FakeVm& vm, SubMethodRef ref, const FakeVal* args, int nargs, LuaNResults nres) {
    const FakeVal sub = lookup_global_member(vm, {.global = "TGWV2", .name = ref.sub});
    if (sub.type != kLuaTTable || sub.table_id < 0) {
        return 1;
    }
    const int sub_mt = vm.tables[static_cast<std::size_t>(sub.table_id)].mt_id;
    const FakeVal backing = table_get_str(&vm, sub_mt, "__index");
    if (backing.type != kLuaTTable || backing.table_id < 0) {
        return 1;
    }
    const FakeVal fn = table_get_str(&vm, backing.table_id, ref.fn);
    if (fn.type != kLuaTFunction) {
        return 1;
    }
    push_val(&vm, fn);
    for (int i = 0; i < nargs; ++i) {
        push_val(&vm, args[i]);
    }
    return fake_lua_pcall(as_lua(&vm), nargs, nres, 0);
}

inline int invoke_tgwv2_graphics(FakeVm& vm, std::string_view name, const FakeVal* args, int nargs, LuaNResults nres) {
    return invoke_tgwv2_sub(vm, {.sub = "Graphics", .fn = name}, args, nargs, nres);
}

struct GfxCapsExpect {
    bool dx12_active = false;
    bool faulted = false;
    bool crash_stopped = false;
    bool live_look_switch = false;
};

inline bool expect_gfx_caps(FakeVm& vm, const GfxCapsExpect& want) {
    if (invoke_tgwv2_graphics(vm, "Get_Capabilities", nullptr, 0, LuaNResults::kOne) != kLuaOk) {
        return false;
    }
    const FakeVal caps = read_slot(&vm, -1);
    vm.top -= 1;
    if (caps.type != kLuaTTable || caps.table_id < 0) {
        return false;
    }
    const auto bool_eq = [&](const char* key, bool expected) {
        const FakeVal v = table_get_str(&vm, caps.table_id, key);
        return v.type == kLuaTBoolean && (v.bool_val != 0) == expected;
    };
    const FakeVal looks = table_get_str(&vm, caps.table_id, "looks");
    if (looks.type != kLuaTTable || looks.table_id < 0) {
        return false;
    }
    const FakeVal l1 = table_get_int(&vm, {.tid = looks.table_id, .index = 1});
    const FakeVal l2 = table_get_int(&vm, {.tid = looks.table_id, .index = 2});
    const bool looks_ok = l1.type == kLuaTString && std::string_view(l1.str.data(), l1.str_len) == "neutral_daylight" &&
                          l2.type == kLuaTString && std::string_view(l2.str.data(), l2.str_len) == "warm";
    return looks_ok && bool_eq("dx12_active", want.dx12_active) && bool_eq("faulted", want.faulted) &&
           bool_eq("crash_stopped", want.crash_stopped) && bool_eq("live_look_switch", want.live_look_switch) &&
           bool_eq("supported", want.live_look_switch);
}

inline bool expect_gfx_look(FakeVm& vm, std::string_view expected, bool expect_nil = false) {
    if (invoke_tgwv2_graphics(vm, "Get_Colour_Look", nullptr, 0, LuaNResults::kOne) != kLuaOk) {
        return false;
    }
    const FakeVal got = read_slot(&vm, -1);
    vm.top -= 1;
    if (expect_nil) {
        return got.type == kLuaTNil;
    }
    return got.type == kLuaTString && std::string_view(got.str.data(), got.str_len) == expected;
}

inline bool expect_gfx_set(FakeVm& vm, const FakeVal* arg, int nargs, bool want_ok) {
    if (invoke_tgwv2_graphics(vm, "Set_Colour_Look", arg, nargs, LuaNResults::kOne) != kLuaOk) {
        return false;
    }
    const FakeVal got = read_slot(&vm, -1);
    vm.top -= 1;
    return got.type == kLuaTBoolean && (got.bool_val != 0) == want_ok;
}

struct StaleWriteExpect {
    std::string_view stale_json;
    std::string_view must_contain_look;
    std::string_view must_contain_other;
};

inline bool check_stale_settings_write_preserves(FakeVm& vm, const StaleWriteExpect& req) {
    const FakeVal stale = make_str(req.stale_json);
    if (!expect_tgwv2_bool(vm, "Settings_Write", &stale, LuaNResults::kOne, 1)) {
        return false;
    }
    if (invoke_tgwv2(vm, "Settings_Read", nullptr, 0, LuaNResults::kOne) != kLuaOk) {
        return false;
    }
    const FakeVal saved = read_slot(&vm, -1);
    vm.top -= 1;
    if (saved.type != kLuaTString) {
        return false;
    }
    const std::string_view sv(saved.str.data(), saved.str_len);
    return sv.find(req.must_contain_look) != std::string_view::npos &&
           sv.find(req.must_contain_other) != std::string_view::npos;
}

inline bool check_gfx_look_boot1(FakeVm& vm) {
    if (!expect_gfx_caps(vm,
                         {.dx12_active = true, .faulted = false, .crash_stopped = false, .live_look_switch = true}) ||
        !expect_gfx_look(vm, "neutral_daylight")) {
        return false;
    }
    const FakeVal bad_str = make_str("invalid");
    const FakeVal bad_num{.type = kLuaTNumber, .num_val = 42.0};
    if (!expect_gfx_set(vm, &bad_str, 1, false) || !expect_gfx_set(vm, nullptr, 0, false) ||
        !expect_gfx_set(vm, &bad_num, 1, false) || !expect_gfx_look(vm, "neutral_daylight")) {
        return false;
    }
    const FakeVal warm = make_str("warm");
    if (!expect_gfx_set(vm, &warm, 1, true) || !expect_gfx_look(vm, "warm")) {
        return false;
    }
    return check_stale_settings_write_preserves(
        vm,
        {
            .stale_json =
                R"({"schema":1,"ui":{"do_not_show_dll_warning":true,"colour_look":"neutral_daylight"},"mods":{"m":1}})",
            .must_contain_look = R"("colour_look":"warm")",
            .must_contain_other = R"("do_not_show_dll_warning":true)",
        });
}

inline bool check_gfx_look_boot2(FakeVm& vm) {
    if (!expect_gfx_caps(vm,
                         {.dx12_active = true, .faulted = false, .crash_stopped = false, .live_look_switch = true}) ||
        !expect_gfx_look(vm, "warm")) {
        return false;
    }
    const FakeVal neutral = make_str("neutral_daylight");
    if (!expect_gfx_set(vm, &neutral, 1, true) || !expect_gfx_look(vm, "neutral_daylight")) {
        return false;
    }
    return check_stale_settings_write_preserves(
        vm, {
                .stale_json = R"({"schema":1,"ui":{"colour_look":"warm"},"mods":{"m":2}})",
                .must_contain_look = R"("colour_look":"neutral_daylight")",
                .must_contain_other = R"("m":2)",
            });
}

inline bool check_gfx_look_disabled_case(FakeVm& vm, const GfxCapsExpect& caps) {
    const FakeVal neutral = make_str("neutral_daylight");
    return expect_gfx_caps(vm, caps) && expect_gfx_look(vm, "", true) && expect_gfx_set(vm, &neutral, 1, false);
}

inline bool check_gfx_look_negative_mode(FakeVm& vm, std::string_view mode) {
    if (mode == "client-gfx-look-dx11") {
        return check_gfx_look_disabled_case(vm, {.dx12_active = false});
    }
    if (mode == "client-gfx-look-faulted") {
        return check_gfx_look_disabled_case(vm, {.dx12_active = true, .faulted = true});
    }
    if (mode == "client-gfx-look-trial" || mode == "client-gfx-look-dryrun") {
        return check_gfx_look_disabled_case(vm, {.dx12_active = true});
    }
    if (mode == "client-gfx-look-crash-stopped") {
        return check_gfx_look_disabled_case(vm, {.crash_stopped = true});
    }
    if (mode == "client-gfx-look-corrupt") {
        const FakeVal warm = make_str("warm");
        return expect_gfx_caps(vm, {.dx12_active = true, .live_look_switch = true}) &&
               expect_gfx_look(vm, "neutral_daylight") && expect_gfx_set(vm, &warm, 1, false) &&
               expect_gfx_look(vm, "neutral_daylight");
    }
    return false;
}

inline bool dispatch_gfx_look_mode(FakeVm& vm, std::string_view mode) {
    if (mode == "client-gfx-look-boot1") {
        return check_gfx_look_boot1(vm);
    }
    if (mode == "client-gfx-look-boot2") {
        return check_gfx_look_boot2(vm);
    }
    if (mode == "client-gfx-look-boot3") {
        return expect_gfx_caps(vm, {.dx12_active = true, .live_look_switch = true}) &&
               expect_gfx_look(vm, "neutral_daylight");
    }
    return check_gfx_look_negative_mode(vm, mode);
}

inline int verify_client_graphics_bridge(unsigned char orig_cg, unsigned char orig_lc, std::string_view mode) {
    if (!wait_for_bridge_patch(orig_cg, orig_lc)) {
        return 91;
    }
    Sleep(20);
    Step3World& w = world();
    fake_call_global_function(&w.managed1, "PG_Initialize_Sandbox", nullptr);
    const FakeVal gfx = lookup_global_member(w.vm1, {.global = "TGWV2", .name = "Graphics"});
    if (gfx.type != kLuaTTable || gfx.table_id < 0) {
        return 92;
    }
    const int gfx_mt = w.vm1.tables[static_cast<std::size_t>(gfx.table_id)].mt_id;
    const FakeVal mt_tag = table_get_str(&w.vm1, gfx_mt, "__metatable");
    if (std::string_view(mt_tag.str.data(), mt_tag.str_len) != "TGWV2.Graphics") {
        return 93;
    }
    const bool ok = dispatch_gfx_look_mode(w.vm1, mode);
    fake_lua_close(as_lua(&w.vm1));
    return ok ? 0 : 94;
}

} // namespace tgwv2::fake_step3

#endif
