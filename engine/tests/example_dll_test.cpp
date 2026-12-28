#include <windows.h>

#include <array>
#include <cstdio>
#include <cstring>
#include <string_view>

#include "settings_store.hpp"
#include "workshop_loader.hpp"

namespace {

void check(bool cond, const char* msg) {
    if (!cond) {
        static_cast<void>(std::fprintf(stderr, "example_dll_test FAIL: %s\n", msg));
        ExitProcess(1UL);
    }
}

std::wstring_view decode_arg_path(const char* raw, tgwv2::StorePath& dst) {
    const std::string_view view(raw);
    check(view.size() < dst.size(), "cli path exceeds StorePath");
    for (std::size_t idx = 0; idx < view.size(); ++idx) {
        dst[idx] = static_cast<wchar_t>(static_cast<unsigned char>(view[idx]));
    }
    dst[view.size()] = L'\0';
    return {dst.data(), view.size()};
}

struct PathJoin {
    std::wstring_view base;
    std::wstring_view leaf;
};

std::wstring_view join_wide_path(const PathJoin& join, tgwv2::StorePath& dst) {
    const bool need_sep = !join.base.empty() && join.base.back() != L'\\' && join.base.back() != L'/';
    const std::size_t total = join.base.size() + (need_sep ? 1U : 0U) + join.leaf.size();
    check(total < dst.size(), "joined path exceeds StorePath");
    std::size_t pos = 0;
    if (!join.base.empty()) {
        std::memcpy(dst.data(), join.base.data(), join.base.size() * sizeof(wchar_t));
        pos += join.base.size();
    }
    if (need_sep) {
        dst[pos++] = L'\\';
    }
    if (!join.leaf.empty()) {
        std::memcpy(dst.data() + pos, join.leaf.data(), join.leaf.size() * sizeof(wchar_t));
        pos += join.leaf.size();
    }
    dst[pos] = L'\0';
    return {dst.data(), pos};
}

struct StageModSpec {
    std::wstring_view wid;
    std::string_view manifest;
    const wchar_t* src_manifest = nullptr;
    std::wstring_view dll_leaf;
    const wchar_t* src_dll = nullptr;
};

void stage_mod(std::wstring_view root, const StageModSpec& spec) {
    tgwv2::StorePath dir_buf{};
    const std::wstring_view dir = join_wide_path({.base = root, .leaf = spec.wid}, dir_buf);
    check(CreateDirectoryW(dir_buf.data(), nullptr) != 0 || GetLastError() == ERROR_ALREADY_EXISTS, "create item dir");
    tgwv2::StorePath man_buf{};
    static_cast<void>(join_wide_path({.base = dir, .leaf = L"tgwv2_dll.json"}, man_buf));
    if (spec.src_manifest != nullptr) {
        check(CopyFileW(spec.src_manifest, man_buf.data(), FALSE) != 0, "copy committed manifest");
    } else {
        HANDLE f =
            CreateFileW(man_buf.data(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        check(f != INVALID_HANDLE_VALUE, "open manifest for write");
        DWORD written = 0;
        const BOOL ok = WriteFile(f, spec.manifest.data(), static_cast<DWORD>(spec.manifest.size()), &written, nullptr);
        static_cast<void>(CloseHandle(f));
        check(ok != 0 && written == spec.manifest.size(), "write manifest bytes");
    }
    tgwv2::StorePath dll_buf{};
    static_cast<void>(join_wide_path({.base = dir, .leaf = spec.dll_leaf}, dll_buf));
    check(spec.src_dll != nullptr && CopyFileW(spec.src_dll, dll_buf.data(), FALSE) != 0, "copy example dll");
}

void save_list(std::wstring_view store_dir, const tgwv2::EnabledDllList& list) {
    static tgwv2::JsonBuffer buf{};
    check(tgwv2::serialize_enabled_dlls_json(list, buf), "serialize enabled list");
    check(tgwv2::write_validated_enabled_dlls(store_dir, tgwv2::buf_view(buf)) == tgwv2::StoreErr::kOk,
          "write enabled_dlls");
}

struct PingExpect {
    std::string_view arg;
    std::string_view expect;
};

bool call_ping(const PingExpect& req) {
    std::array<char, 128> out{};
    DWORD out_len = 0;
    const tgwv2::WorkshopHookQuery query{.mod_id = "example_hello", .hook_name = "ping", .arg = req.arg};
    if (!tgwv2::invoke_workshop_lua_hook(query, out.data(), static_cast<DWORD>(out.size()), out_len)) {
        return false;
    }
    return std::string_view(out.data(), out_len) == req.expect;
}

void verify_phase1_default_off(const tgwv2::WorkshopConfig& cfg) {
    tgwv2::reset_workshop_lua_hooks();
    const tgwv2::WorkshopSummary s1 = tgwv2::run_workshop_loader(cfg);
    check(s1.discovered == 2UL && s1.enabled == 0UL && s1.loaded == 0UL, "phase 1 default off");
    check(!tgwv2::store_file_exists(cfg.store_dir, tgwv2::StoreFile::kLoaderReport),
          "phase 1 creates no loader-report.txt when nothing enabled");
    check(!call_ping({.arg = "v2", .expect = "hello:v2"}), "phase 1 hook absent");
    check(tgwv2::is_core_dll_enabled(cfg.store_dir), "phase 1 core stays on");
}

void verify_phase2_enabled(const tgwv2::WorkshopConfig& cfg, const tgwv2::FixedStr<64>& hello_sha,
                           tgwv2::EnabledDllList& list) {
    list.count = 1;
    tgwv2::str_assign(list.items[0].mod_id, "example_hello");
    tgwv2::str_assign(list.items[0].workshop_id, "2001");
    list.items[0].enabled = true;
    list.items[0].sha256 = hello_sha;
    tgwv2::str_assign(list.items[0].status, "pending_on");
    save_list(cfg.store_dir, list);

    const tgwv2::WorkshopSummary s2 = tgwv2::run_workshop_loader(cfg);
    check(s2.loaded == 1UL && s2.skipped == 0UL, "phase 2 hello loaded");
    check(call_ping({.arg = "v2", .expect = "hello:v2"}), "phase 2 ping hook returns hello:v2");
    std::array<char, 4> tiny{};
    DWORD tiny_len = 0;
    check(!tgwv2::invoke_workshop_lua_hook({.mod_id = "example_hello", .hook_name = "ping", .arg = "v2"}, tiny.data(),
                                           static_cast<DWORD>(tiny.size()), tiny_len),
          "phase 2 overflow signals failure");
    static tgwv2::JsonBuffer report{};
    check(tgwv2::read_store_file(cfg.store_dir, tgwv2::StoreFile::kLoaderReport, report) == tgwv2::StoreErr::kOk &&
              tgwv2::buf_view(report).find("mod_log mod=example_hello msg=hello from example_hello") !=
                  std::string_view::npos,
          "phase 2 log line written");
}

void verify_phase3_broken_auto_disabled(const tgwv2::WorkshopConfig& cfg, const tgwv2::FixedStr<64>& broken_sha,
                                        tgwv2::EnabledDllList& list) {
    list.count = 2;
    tgwv2::str_assign(list.items[1].mod_id, "example_broken");
    tgwv2::str_assign(list.items[1].workshop_id, "2002");
    list.items[1].enabled = true;
    list.items[1].sha256 = broken_sha;
    tgwv2::str_assign(list.items[1].status, "pending_on");
    save_list(cfg.store_dir, list);
    tgwv2::reset_workshop_lua_hooks();

    const tgwv2::WorkshopSummary s3 = tgwv2::run_workshop_loader(cfg);
    check(s3.loaded == 1UL && s3.skipped == 1UL, "phase 3 broken skipped, hello loaded");
    static tgwv2::JsonBuffer buf{};
    check(tgwv2::read_store_file(cfg.store_dir, tgwv2::StoreFile::kEnabledDlls, buf) == tgwv2::StoreErr::kOk,
          "read phase 3 enabled_dlls");
    tgwv2::EnabledDllList after3{};
    check(tgwv2::parse_enabled_dlls_json(tgwv2::buf_view(buf), after3) && after3.count == 2U, "parse phase 3 list");
    check(after3.items[0].enabled && tgwv2::str_view(after3.items[0].status) == "loaded", "phase 3 hello stays loaded");
    check(!after3.items[1].enabled && tgwv2::str_view(after3.items[1].status) == "init_failed",
          "phase 3 broken auto-disabled as init_failed");
    static tgwv2::JsonBuffer report3{};
    check(tgwv2::read_store_file(cfg.store_dir, tgwv2::StoreFile::kLoaderReport, report3) == tgwv2::StoreErr::kOk &&
              tgwv2::buf_view(report3).find("mod_log mod=example_broken msg=example_broken refused startup") !=
                  std::string_view::npos &&
              tgwv2::buf_view(report3).find("mod=example_broken status=init_failed") != std::string_view::npos,
          "phase 3 broken refusal logged");
    check(tgwv2::is_core_dll_enabled(cfg.store_dir), "phase 3 core stays on");
    check(call_ping({.arg = "ok", .expect = "hello:ok"}), "phase 3 hello hook still works");
}

void verify_phase4_unticked(const tgwv2::WorkshopConfig& cfg, tgwv2::EnabledDllList& list) {
    list.count = 1;
    list.items[0].enabled = false;
    tgwv2::str_assign(list.items[0].status, "pending_off");
    save_list(cfg.store_dir, list);
    tgwv2::reset_workshop_lua_hooks();

    const tgwv2::WorkshopSummary s4 = tgwv2::run_workshop_loader(cfg);
    check(s4.loaded == 0UL && s4.enabled == 0UL, "phase 4 hello unticked -> not loaded");
    check(!call_ping({.arg = "v2", .expect = "hello:v2"}), "phase 4 hook gone");
    check(tgwv2::is_core_dll_enabled(cfg.store_dir), "phase 4 core stays on");
}

} // namespace

int main(int argc, const char* const* argv) {
    check(argc == 6, "args: store_dir workshop_root hello_dll hello_manifest broken_dll");
    tgwv2::StorePath store_buf{};
    tgwv2::StorePath root_buf{};
    tgwv2::StorePath hello_buf{};
    tgwv2::StorePath hello_man_buf{};
    tgwv2::StorePath broken_buf{};
    const std::wstring_view store_dir = decode_arg_path(argv[1], store_buf);
    const std::wstring_view workshop_root = decode_arg_path(argv[2], root_buf);
    static_cast<void>(decode_arg_path(argv[3], hello_buf));
    static_cast<void>(decode_arg_path(argv[4], hello_man_buf));
    static_cast<void>(decode_arg_path(argv[5], broken_buf));

    stage_mod(workshop_root, {
                                 .wid = L"2001",
                                 .manifest = "",
                                 .src_manifest = hello_man_buf.data(),
                                 .dll_leaf = L"TGWV2_ExampleHello.dll",
                                 .src_dll = hello_buf.data(),
                             });
    stage_mod(
        workshop_root,
        {
            .wid = L"2002",
            .manifest =
                R"({"mod_id":"example_broken","name":"Example Broken Add-On","version":"1.0","dll":"TGWV2_ExampleBroken.dll","target_build":17044257,"abi":1})",
            .src_manifest = nullptr,
            .dll_leaf = L"TGWV2_ExampleBroken.dll",
            .src_dll = broken_buf.data(),
        });

    tgwv2::FixedStr<64> hello_sha{};
    tgwv2::FixedStr<64> broken_sha{};
    check(tgwv2::compute_file_sha256_hex(hello_buf.data(), hello_sha), "hash hello dll");
    check(tgwv2::compute_file_sha256_hex(broken_buf.data(), broken_sha), "hash broken dll");

    const tgwv2::WorkshopConfig cfg{
        .store_dir = store_dir,
        .workshop_root = workshop_root,
        .game_build = 17044257UL,
        .loader_abi = tgwv2::kWorkshopLoaderAbi,
        .dry_run = false,
    };
    tgwv2::EnabledDllList list{};
    verify_phase1_default_off(cfg);
    verify_phase2_enabled(cfg, hello_sha, list);
    verify_phase3_broken_auto_disabled(cfg, broken_sha, list);
    verify_phase4_unticked(cfg, list);
    static_cast<void>(std::puts("example_dll_test: PASS"));
    return 0;
}
