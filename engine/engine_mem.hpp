#ifndef TGWV2_ENGINE_MEM_HPP
#define TGWV2_ENGINE_MEM_HPP

#include <windows.h>

#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>

#include "step.hpp"

namespace tgwv2::engine_mem {

inline constexpr std::uint16_t kInvalidCompId = 0xFFFFU;
inline constexpr std::size_t kMaxRttiHops = 16U;
inline constexpr float kMaxCoordAbs = 1000000.0F;
inline constexpr unsigned kDeletePendingBit = 59U;

using NoArgVCallFn = void*(__fastcall*)(void* self);
using FindObjectByIdFn = void*(__fastcall*)(void* obj_mgr, std::uint32_t obj_id);

class SrwExclusiveGuard {
  public:
    explicit SrwExclusiveGuard(SRWLOCK& lock) : lock_(&lock) {
        AcquireSRWLockExclusive(lock_);
    }
    ~SrwExclusiveGuard() {
        ReleaseSRWLockExclusive(lock_);
    }
    SrwExclusiveGuard(const SrwExclusiveGuard&) = delete;
    SrwExclusiveGuard& operator=(const SrwExclusiveGuard&) = delete;
    SrwExclusiveGuard(SrwExclusiveGuard&&) = delete;
    SrwExclusiveGuard& operator=(SrwExclusiveGuard&&) = delete;

  private:
    SRWLOCK* lock_;
};

class SrwSharedGuard {
  public:
    explicit SrwSharedGuard(SRWLOCK& lock) : lock_(&lock) {
        AcquireSRWLockShared(lock_);
    }
    ~SrwSharedGuard() {
        ReleaseSRWLockShared(lock_);
    }
    SrwSharedGuard(const SrwSharedGuard&) = delete;
    SrwSharedGuard& operator=(const SrwSharedGuard&) = delete;
    SrwSharedGuard(SrwSharedGuard&&) = delete;
    SrwSharedGuard& operator=(SrwSharedGuard&&) = delete;

  private:
    SRWLOCK* lock_;
};

inline void* uptr_to_void(std::uintptr_t addr) {
    void* ptr = nullptr;
    std::memcpy(static_cast<void*>(&ptr), &addr, sizeof(ptr));
    return ptr;
}

template <typename T> inline bool read_pod(const void* base, std::size_t offset, T& out) {
    if (base == nullptr) {
        return false;
    }
    const auto* ptr = static_cast<const unsigned char*>(base) + offset;
    if (!readable_range(ptr, sizeof(out))) {
        return false;
    }
    std::memcpy(&out, ptr, sizeof(out));
    return true;
}

inline bool read_finite_float(const void* base, std::size_t offset, float& out) {
    return read_pod(base, offset, out) && std::isfinite(out);
}

inline bool read_uptr(const void* base, std::size_t offset, std::uintptr_t& out) {
    return read_pod(base, offset, out);
}

inline bool read_ptr(const void* base, std::size_t offset, void*& out) {
    std::uintptr_t addr = 0U;
    if (!read_uptr(base, offset, addr)) {
        return false;
    }
    out = uptr_to_void(addr);
    return true;
}

inline bool read_vslot_fn(const ObserveHost& host, const void* obj, std::size_t vslot_off, std::uintptr_t& out_fn) {
    std::uintptr_t vt = 0U;
    if (!read_uptr(obj, 0U, vt) ||
        !in_image_range(host.image_base, host.image_size, vt, vslot_off + sizeof(std::uintptr_t))) {
        return false;
    }
    std::uintptr_t fn_addr = 0U;
    if (!read_uptr(uptr_to_void(vt), vslot_off, fn_addr) ||
        !in_image_range(host.image_base, host.image_size, fn_addr, 1U) || !executable_addr(uptr_to_void(fn_addr))) {
        return false;
    }
    out_fn = fn_addr;
    return true;
}

inline void* call_noarg_vslot(const ObserveHost& host, void* obj, std::size_t vslot_off) {
    std::uintptr_t fn_addr = 0U;
    if (obj == nullptr || !read_vslot_fn(host, obj, vslot_off, fn_addr)) {
        return nullptr;
    }
    NoArgVCallFn fn = nullptr;
    std::memcpy(static_cast<void*>(&fn), &fn_addr, sizeof(fn));
    return fn(obj);
}

inline bool read_double_deref_comp_id(const ObserveHost& host, unsigned long global_rva, std::uint16_t& out) {
    const auto* slot = host.image_base + global_rva;
    std::uintptr_t ptr_val = 0U;
    if (!readable_range(slot, sizeof(ptr_val))) {
        return false;
    }
    std::memcpy(&ptr_val, slot, sizeof(ptr_val));
    const void* id_ptr = uptr_to_void(ptr_val);
    if (id_ptr == nullptr || !readable_range(id_ptr, sizeof(out))) {
        return false;
    }
    std::memcpy(&out, id_ptr, sizeof(out));
    return out != kInvalidCompId;
}

struct RttiQuery {
    std::size_t get_type_vslot_off = 0U;
    unsigned long expected_rtti_rva = 0UL;
};

struct ObjectLookup {
    std::size_t off_inst_obj_mgr = 0U;
    std::size_t off_obj_mgr_find_vslot = 0U;
    DWORD obj_id = 0UL;
};

inline bool matches_rtti(const ObserveHost& host, void* obj, RttiQuery query) {
    auto cur = reinterpret_cast<std::uintptr_t>(call_noarg_vslot(host, obj, query.get_type_vslot_off));
    const auto expected = reinterpret_cast<std::uintptr_t>(host.image_base) + query.expected_rtti_rva;
    for (std::size_t hop = 0; hop < kMaxRttiHops && cur != 0U; ++hop) {
        if (cur == expected) {
            return true;
        }
        std::uintptr_t parent = 0U;
        if (!read_uptr(uptr_to_void(cur), sizeof(std::uintptr_t), parent)) {
            return false;
        }
        cur = parent;
    }
    return false;
}

inline bool is_delete_pending(const void* obj, std::size_t off_go_flags) {
    std::uint64_t flags = 0U;
    if (!read_pod(obj, off_go_flags, flags)) {
        return true;
    }
    return ((flags >> kDeletePendingBit) & 1ULL) != 0ULL;
}

inline void* find_game_object(const ObserveHost& host, const void* inst, ObjectLookup query) {
    if (query.obj_id == 0UL || inst == nullptr) {
        return nullptr;
    }
    void* mgr = nullptr;
    if (!read_ptr(inst, query.off_inst_obj_mgr, mgr) || mgr == nullptr) {
        return nullptr;
    }
    std::uintptr_t fn_addr = 0U;
    if (!read_vslot_fn(host, mgr, query.off_obj_mgr_find_vslot, fn_addr)) {
        return nullptr;
    }
    FindObjectByIdFn find_fn = nullptr;
    std::memcpy(static_cast<void*>(&find_fn), &fn_addr, sizeof(find_fn));
    return find_fn(mgr, static_cast<std::uint32_t>(query.obj_id));
}

} // namespace tgwv2::engine_mem

#endif
