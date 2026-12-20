#ifndef TGWV2_STEP_HPP
#define TGWV2_STEP_HPP

#include <windows.h>

#include <algorithm>
#include <array>
#include <cstdint>
#include <string_view>

#include "bridge_spec.hpp"
#include "maps.hpp"
#include "spec.hpp"

namespace tgwv2 {
using Path = std::array<wchar_t, MAX_PATH>;
inline constexpr DWORD kAbi = 1;
#ifdef TGWV2_GIT_SHA
inline constexpr const char* kGit = TGWV2_GIT_SHA;
#else
// A syntax-only build without a revision can never activate.
inline constexpr const char* kGit = "";
#endif
inline constexpr std::string_view kRevision = kGit;
struct PinStatus {
    DWORD matched = 0;
    DWORD error = 0;
};
struct ModuleResult {
    DWORD loaded = 0;
    DWORD abi = 0;
    DWORD released = 0;
};
struct HookRequest {
    DWORD rva = 0;
    DWORD patch_len = 0;
    DWORD prologue_len = 0;
    const unsigned char* prologue = nullptr;
    void* detour = nullptr;
    void** trampoline_out = nullptr;
};
enum class SpecErr : std::uint8_t {
    kNone = 0,
    kSkipped = 1,
    kOpen = 2,
    kRead = 3,
    kParse = 4,
    kImageSize = 5,
};
enum class HookErr : std::uint8_t {
    kNone = 0,
    kSkipped = 1,
    kBounds = 2,
    kPrologueMismatch = 3,
    kAllocFailed = 4,
    kProtectFailed = 5,
    kCasRace = 6,
    kFindFnPrologue = 7,
    kApiPrologue = 8,
};
enum class RunMode : std::uint8_t {
    kObserve = 1,
    kSwap = 2,
    kBridge = 3,
};
constexpr const char* spec_err_name(SpecErr err) {
    switch (err) {
    case SpecErr::kNone:
        return "none";
    case SpecErr::kOpen:
        return "open";
    case SpecErr::kRead:
        return "read";
    case SpecErr::kParse:
        return "parse";
    case SpecErr::kImageSize:
        return "image_size";
    case SpecErr::kSkipped:
    default:
        return "skipped";
    }
}
constexpr const char* hook_err_name(HookErr err) {
    switch (err) {
    case HookErr::kNone:
        return "none";
    case HookErr::kBounds:
        return "bounds";
    case HookErr::kPrologueMismatch:
        return "prologue_mismatch";
    case HookErr::kAllocFailed:
        return "alloc_failed";
    case HookErr::kProtectFailed:
        return "protect_failed";
    case HookErr::kCasRace:
        return "cas_race";
    case HookErr::kFindFnPrologue:
        return "find_fn_prologue";
    case HookErr::kApiPrologue:
        return "api_prologue";
    case HookErr::kSkipped:
    default:
        return "skipped";
    }
}
struct HookInstallResult {
    DWORD ok = 0;
    void* trampoline = nullptr;
    HookErr error = HookErr::kSkipped;
};
inline constexpr std::size_t kKvMaxEntries = 16U;
inline constexpr std::size_t kKvMaxKeyBytes = 64U;
inline constexpr std::size_t kKvMaxValBytes = 16384U;
struct KvView {
    const char* data = nullptr;
    DWORD length = 0;
};
struct KvOut {
    char* data = nullptr;
    DWORD cap = 0;
    DWORD length = 0;
    bool found = false;
};
inline bool valid_kv_key(KvView key) {
    if (key.data == nullptr || key.length == 0UL || key.length > kKvMaxKeyBytes) {
        return false;
    }
    for (DWORD i = 0; i < key.length; ++i) {
        const char c = key.data[i];
        const bool alnum = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9');
        const bool punct = c == '_' || c == '.' || c == ':' || c == '-';
        if (!alnum && !punct) {
            return false;
        }
    }
    return true;
}
struct ObserveHost {
    DWORD abi = 0;
    DWORD size = 0;
    const char* revision = nullptr;
    const unsigned char* image_base = nullptr;
    DWORD image_size = 0;
    HookInstallResult (*install_hook)(const HookRequest* request) = nullptr;
    bool (*write_log)(const char* text, DWORD length) = nullptr;
    bool (*kv_set)(KvView key, KvView value) = nullptr;
    bool (*kv_get)(KvView key, KvOut* out) = nullptr;
    bool (*kv_del)(KvView key) = nullptr;
    void (*kv_clear)() = nullptr;
};
struct ObserveArgs {
    HANDLE log = INVALID_HANDLE_VALUE;
    const char* line1 = nullptr;
    DWORD line1_len = 0;
    const spec::Step1Spec* layout = nullptr;
    RunMode mode = RunMode::kObserve;
    const maps::MapTable* map_table = nullptr;
    const bridge_spec::BridgeSpec* bridge_layout = nullptr;
};
struct ObserveResult {
    DWORD module = 0;
    DWORD module_abi = 0;
    DWORD spec_ok = 0;
    SpecErr spec_err = SpecErr::kSkipped;
    DWORD hooks = 0;
    HookErr hook_err = HookErr::kSkipped;
    DWORD armed = 0;
    DWORD released = 0;
};
struct HostApi {
    DWORD abi;
    DWORD size;
    const char* revision;
    ModuleResult (*probe)();
    ObserveResult (*observe)(const ObserveArgs* args);
};
using HostQuery = const HostApi* (*)();
using ModuleQuery = DWORD (*)(DWORD, const char*);
using ModuleObserve = DWORD (*)(const ObserveHost*, const spec::Step1Spec*, HookErr*);
using ModuleSwap = DWORD (*)(const ObserveHost*, const spec::Step1Spec*, const maps::MapTable*, HookErr*);
using ModuleBridge = DWORD (*)(const ObserveHost*, const bridge_spec::BridgeSpec*, HookErr*);

inline bool module_path(HMODULE module, Path& path) {
    const DWORD size = GetModuleFileNameW(module, path.data(), MAX_PATH);
    return size > 3 && size < MAX_PATH && path[1] == L':' && path[2] == L'\\';
}
inline bool sibling(Path& path, std::wstring_view leaf) {
    const std::wstring_view current(path.data());
    const auto offset = current.rfind(L'\\') + 1;
    if (offset == 0 || offset + leaf.size() >= path.size()) {
        return false;
    }
    std::ranges::copy(leaf, path.begin() + static_cast<std::ptrdiff_t>(offset));
    path[offset + leaf.size()] = L'\0';
    return true;
}
// Proton can report the casing in the import table. Only version.dll has
// this exception; directories and our private host/module must match exactly.
constexpr bool version_path(std::wstring_view actual, std::wstring_view wanted) {
    constexpr std::wstring_view kLeaf = L"\\version.dll";
    constexpr std::wstring_view kUpper = L"\\VERSION.DLL";
    if (!wanted.ends_with(kLeaf) || wanted.size() != actual.size()) {
        return false;
    }
    wanted.remove_suffix(kLeaf.size());
    if (!actual.starts_with(wanted)) {
        return false;
    }
    actual.remove_prefix(wanted.size());
    for (std::size_t i = 0; i < kLeaf.size(); ++i) {
        if (actual[i] != kLeaf[i] && actual[i] != kUpper[i]) {
            return false;
        }
    }
    return true;
}
inline bool exact_path(HMODULE image, const Path& wanted) {
    Path actual{};
    if (image == nullptr || !module_path(image, actual)) {
        return false;
    }
    return std::wstring_view(actual.data()) == wanted.data() || version_path(actual.data(), wanted.data());
}
inline HMODULE load_exact(const Path& path) {
    HMODULE image = LoadLibraryExW(path.data(), nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (exact_path(image, path)) {
        return image;
    }
    if (image != nullptr) {
        SetLastError(FreeLibrary(image) == 0 ? ERROR_INVALID_HANDLE : ERROR_INVALID_NAME);
    }
    return nullptr;
}
inline bool committed_region(const void* ptr, MEMORY_BASIC_INFORMATION& mbi, DWORD& prot) {
    if (ptr == nullptr || VirtualQuery(ptr, &mbi, sizeof(mbi)) == 0 || mbi.State != MEM_COMMIT ||
        (mbi.Protect & PAGE_GUARD) != 0U) {
        return false;
    }
    prot = mbi.Protect & 0xFFU;
    return true;
}
inline bool check_page_range(const void* ptr, std::size_t len, bool need_write) {
    MEMORY_BASIC_INFORMATION mbi{};
    DWORD prot = 0;
    if (len == 0U || !committed_region(ptr, mbi, prot)) {
        return false;
    }
    const bool writable = prot == PAGE_READWRITE || prot == PAGE_EXECUTE_READWRITE || prot == PAGE_WRITECOPY ||
                          prot == PAGE_EXECUTE_WRITECOPY;
    const bool ok = need_write ? writable : (writable || prot == PAGE_READONLY || prot == PAGE_EXECUTE_READ);
    const auto base = reinterpret_cast<std::uintptr_t>(mbi.BaseAddress);
    const auto addr = reinterpret_cast<std::uintptr_t>(ptr);
    return ok && addr >= base && len <= mbi.RegionSize - (addr - base);
}
inline bool readable_range(const void* ptr, std::size_t len) {
    return check_page_range(ptr, len, false);
}
inline bool writable_range(const void* ptr, std::size_t len) {
    return check_page_range(ptr, len, true);
}
inline bool executable_addr(const void* ptr) {
    MEMORY_BASIC_INFORMATION mbi{};
    DWORD prot = 0;
    return committed_region(ptr, mbi, prot) && (prot == PAGE_EXECUTE || prot == PAGE_EXECUTE_READ ||
                                                prot == PAGE_EXECUTE_READWRITE || prot == PAGE_EXECUTE_WRITECOPY);
}
inline DWORD check_module_abi(DWORD host_abi, const char* revision) {
    return (host_abi == kAbi && revision != nullptr && kRevision == revision) ? kAbi : 0UL;
}
inline bool write_flushed(HANDLE log, const char* data, DWORD length) {
    DWORD written = 0;
    return log != INVALID_HANDLE_VALUE && data != nullptr && length != 0UL &&
           WriteFile(log, data, length, &written, nullptr) != 0 && written == length && FlushFileBuffers(log) != 0;
}
PinStatus verify_pin(const Path& executable);
void start_probe(HMODULE self, bool from_attach);
DWORD pe_image_size(const unsigned char* base);
HookInstallResult install_x64_hook(const unsigned char* base, DWORD image_size, const HookRequest& request);
DWORD arm_observer(const ObserveHost* host, const spec::Step1Spec* layout, HookErr* hook_err);
DWORD arm_swapper(const ObserveHost* host, const spec::Step1Spec* layout, const maps::MapTable* table,
                  HookErr* hook_err);
DWORD arm_bridge(const ObserveHost* host, const bridge_spec::BridgeSpec* layout, HookErr* hook_err);
namespace proxy {
// Declare the eight-argument exports here so their MinGW symbols retain external linkage for version.def.
template <int Slot, typename... Args> DWORD WINAPI forward_wide_version_export(Args... args);
} // namespace proxy
} // namespace tgwv2
#endif
