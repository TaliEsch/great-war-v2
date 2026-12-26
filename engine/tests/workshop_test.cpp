#include <windows.h>

#include <array>
#include <cstdio>
#include <string_view>

#include "crash_latch.hpp"
#include "settings_store.hpp"
#include "workshop_loader.hpp"
#include "workshop_spec.hpp"

namespace {

constexpr DWORD kTestBuild = 17044257UL;

struct EntrySeed {
    std::string_view mod_id;
    std::string_view wid;
    std::string_view sha;
};

struct ItemSeed {
    std::wstring_view wid;
    std::string_view manifest;
    std::wstring_view dst_leaf;
};

void widen_to(std::string_view src, tgwv2::StorePath& out) {
    const std::size_t n = src.size() < out.size() - 1U ? src.size() : out.size() - 1U;
    for (std::size_t i = 0; i < n; ++i) {
        out[i] = static_cast<wchar_t>(static_cast<unsigned char>(src[i]));
    }
    out[n] = L'\0';
}

void join_w(std::wstring_view base, const wchar_t* leaf, tgwv2::StorePath& out) {
    std::size_t pos = 0;
    for (const wchar_t c : base) {
        out[pos++] = c;
    }
    out[pos++] = L'\\';
    for (const wchar_t* p = leaf; *p != L'\0'; ++p) {
        out[pos++] = *p;
    }
    out[pos] = L'\0';
}

bool write_raw_file(const wchar_t* path, std::string_view data) {
    HANDLE h = CreateFileW(path, GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        return false;
    }
    DWORD written = 0;
    const auto want = static_cast<DWORD>(data.size());
    const bool ok = WriteFile(h, data.data(), want, &written, nullptr) != 0 && written == want;
    return CloseHandle(h) != 0 && ok;
}

void require_true(bool cond, const char* label) {
    if (!cond) {
        static_cast<void>(std::fprintf(stderr, "FAIL: %s\n", label));
        ExitProcess(1U);
    }
}

void test_settings_store(std::wstring_view store_dir) {
    require_true(!tgwv2::is_valid_json_object(""), "empty json rejected");
    require_true(!tgwv2::is_valid_json_object("[1,2,3]"), "array root rejected");
    require_true(!tgwv2::is_valid_json_object(R"({"a":1} trailing)"), "trailing garbage rejected");
    require_true(tgwv2::is_valid_json_object(R"({"mods":[{"id":"a","enabled":false,"n":1.5}]})"), "valid nested json");

    require_true(tgwv2::write_store_json(store_dir, tgwv2::StoreFile::kModSettings, "not json") ==
                     tgwv2::StoreErr::kInvalidJson,
                 "reject bad json write");
    static std::array<char, tgwv2::kMaxStoreJsonBytes + 32U> huge{};
    huge.fill('x');
    require_true(tgwv2::write_store_json(store_dir, tgwv2::StoreFile::kModSettings,
                                         std::string_view(huge.data(), huge.size())) == tgwv2::StoreErr::kTooLarge,
                 "reject oversized json");

    constexpr std::string_view kSample = R"({"probe_a":{"timer":90,"mode":"normal"}})";
    require_true(tgwv2::write_store_json(store_dir, tgwv2::StoreFile::kModSettings, kSample) == tgwv2::StoreErr::kOk,
                 "write mod_settings.json");
    static tgwv2::JsonBuffer readback{};
    require_true(tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kModSettings, readback) == tgwv2::StoreErr::kOk,
                 "read mod_settings.json");
    require_true(tgwv2::buf_view(readback) == kSample, "roundtrip mod_settings.json");
}

void test_crash_latch(std::wstring_view store_dir) {
    tgwv2::PendingBoot stale{};
    require_true(!tgwv2::recover_stale_boot_latch(store_dir, stale), "clean start has no stale latch");
    require_true(tgwv2::arm_boot_latch(store_dir, "bad_mod", "1001") == tgwv2::StoreErr::kOk, "arm latch");
    require_true(tgwv2::store_file_exists(store_dir, tgwv2::StoreFile::kBootPending), "boot_pending exists");
    require_true(tgwv2::recover_stale_boot_latch(store_dir, stale), "recover detects stale latch");
    require_true(tgwv2::token_view(stale.mod_id) == "bad_mod" && tgwv2::token_view(stale.workshop_id) == "1001",
                 "recovered mod_id matches");
    require_true(!tgwv2::store_file_exists(store_dir, tgwv2::StoreFile::kBootPending), "boot_pending cleared");
}

void setup_workshop_item(std::wstring_view root, const ItemSeed& seed, const wchar_t* src_dll) {
    tgwv2::StorePath wid_nul{};
    for (std::size_t i = 0; i < seed.wid.size(); ++i) {
        wid_nul[i] = seed.wid[i];
    }
    tgwv2::StorePath dir{};
    join_w(root, wid_nul.data(), dir);
    require_true(CreateDirectoryW(dir.data(), nullptr) != 0 || GetLastError() == ERROR_ALREADY_EXISTS,
                 "create workshop item dir");
    tgwv2::StorePath man_path{};
    join_w(dir.data(), L"tgwv2_dll.json", man_path);
    require_true(write_raw_file(man_path.data(), seed.manifest), "write manifest");
    tgwv2::StorePath leaf_nul{};
    for (std::size_t i = 0; i < seed.dst_leaf.size(); ++i) {
        leaf_nul[i] = seed.dst_leaf[i];
    }
    tgwv2::StorePath dll_dst{};
    join_w(dir.data(), leaf_nul.data(), dll_dst);
    require_true(CopyFileW(src_dll, dll_dst.data(), FALSE) != 0, "copy dummy dll");
}

void verify_one_status(const tgwv2::EnabledDllEntry& e) {
    const std::string_view id = tgwv2::str_view(e.mod_id);
    const std::string_view st = tgwv2::str_view(e.status);
    if (id == "core_lib" || id == "dep_mod") {
        require_true(st == "loaded" && e.enabled, "valid mod marked loaded");
    } else if (id == "old_mod") {
        require_true(st == "incompatible_build", "old build refused");
    } else if (id == "tampered_mod") {
        require_true(st == "paused_updated_reconfirm", "sha mismatch refused");
    } else if (id == "removed_mod") {
        require_true(st == "removed_auto_disabled" && !e.enabled, "removed mod auto-disabled");
    } else if (id == "crashy_mod") {
        require_true(st == "crashed_auto_disabled" && !e.enabled, "crashed mod auto-disabled");
    }
}

void verify_persisted_results(std::wstring_view store_dir) {
    static tgwv2::JsonBuffer persisted{};
    require_true(tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kEnabledDlls, persisted) == tgwv2::StoreErr::kOk,
                 "read updated enabled_dlls.json");
    static tgwv2::EnabledDllList updated{};
    require_true(tgwv2::parse_enabled_dlls_json(tgwv2::buf_view(persisted), updated), "parse updated enabled_dlls");
    for (std::size_t i = 0; i < updated.count; ++i) {
        verify_one_status(updated.items[i]);
    }
    static tgwv2::JsonBuffer report{};
    require_true(tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kLoaderReport, report) == tgwv2::StoreErr::kOk,
                 "read loader-report.txt");
    const std::string_view rpt = tgwv2::buf_view(report);
    require_true(rpt.find("CRASH_RECOVERY auto-disabled mod=crashy_mod") != std::string_view::npos,
                 "report contains crash recovery");
    require_true(rpt.find("mod=core_lib status=loaded") != std::string_view::npos, "report contains core_lib loaded");
    require_true(rpt.find("mod=dep_mod status=loaded") != std::string_view::npos, "report contains dep_mod loaded");
}

void add_entry(tgwv2::EnabledDllList& list, const EntrySeed& seed) {
    auto& e = list.items[list.count++];
    tgwv2::str_assign(e.mod_id, seed.mod_id);
    tgwv2::str_assign(e.workshop_id, seed.wid);
    e.enabled = true;
    tgwv2::str_assign(e.sha256, seed.sha);
    tgwv2::str_assign(e.status, "pending");
}

void test_workshop_loader(std::wstring_view store_dir, std::wstring_view workshop_root, const wchar_t* dummy_dll) {
    tgwv2::StorePath root_nul{};
    const std::size_t rlen = workshop_root.size();
    for (std::size_t i = 0; i < rlen; ++i) {
        root_nul[i] = workshop_root[i];
    }
    root_nul[rlen] = L'\0';
    require_true(CreateDirectoryW(root_nul.data(), nullptr) != 0 || GetLastError() == ERROR_ALREADY_EXISTS,
                 "create workshop root");

    setup_workshop_item(
        workshop_root,
        {
            .wid = L"1001",
            .manifest =
                R"({"mod_id":"core_lib","name":"Core Lib","version":"1.0","dll":"core_lib.dll","target_build":17044257,"abi":1})",
            .dst_leaf = L"core_lib.dll",
        },
        dummy_dll);
    setup_workshop_item(
        workshop_root,
        {
            .wid = L"1002",
            .manifest =
                R"({"mod_id":"dep_mod","name":"Dep Mod","version":"1.0","dll":"dep_mod.dll","target_build":17044257,"abi":1,"requires":["core_lib"]})",
            .dst_leaf = L"dep_mod.dll",
        },
        dummy_dll);
    setup_workshop_item(
        workshop_root,
        {
            .wid = L"1003",
            .manifest =
                R"({"mod_id":"old_mod","name":"Old Mod","version":"0.5","dll":"old_mod.dll","target_build":99999,"abi":1})",
            .dst_leaf = L"old_mod.dll",
        },
        dummy_dll);
    setup_workshop_item(
        workshop_root,
        {
            .wid = L"1004",
            .manifest =
                R"({"mod_id":"tampered_mod","name":"Tampered","version":"1.0","dll":"tampered.dll","target_build":17044257,"abi":1})",
            .dst_leaf = L"tampered.dll",
        },
        dummy_dll);
    setup_workshop_item(
        workshop_root,
        {
            .wid = L"1005",
            .manifest =
                R"({"mod_id":"unticked_mod","name":"Unticked","version":"1.0","dll":"unticked.dll","target_build":17044257,"abi":1})",
            .dst_leaf = L"unticked.dll",
        },
        dummy_dll);

    tgwv2::FixedStr<64> dll_sha{};
    require_true(tgwv2::compute_file_sha256_hex(dummy_dll, dll_sha), "hash dummy dll");

    const tgwv2::WorkshopConfig cfg{
        .store_dir = store_dir,
        .workshop_root = workshop_root,
        .game_build = kTestBuild,
        .loader_abi = tgwv2::kWorkshopLoaderAbi,
        .dry_run = false,
    };
    const tgwv2::WorkshopSummary s0 = tgwv2::run_workshop_loader(cfg);
    require_true(s0.discovered == 5UL && s0.enabled == 0UL && s0.loaded == 0UL, "default-off loads nothing");

    static tgwv2::EnabledDllList list{};
    list.count = 0;
    add_entry(list, {.mod_id = "dep_mod", .wid = "1002", .sha = tgwv2::str_view(dll_sha)});
    add_entry(list, {.mod_id = "core_lib", .wid = "1001", .sha = tgwv2::str_view(dll_sha)});
    add_entry(list, {.mod_id = "old_mod", .wid = "1003", .sha = tgwv2::str_view(dll_sha)});
    add_entry(list, {
                        .mod_id = "tampered_mod",
                        .wid = "1004",
                        .sha = "0000000000000000000000000000000000000000000000000000000000000000",
                    });
    add_entry(list, {.mod_id = "removed_mod", .wid = "9999", .sha = tgwv2::str_view(dll_sha)});
    add_entry(list, {.mod_id = "crashy_mod", .wid = "1006", .sha = tgwv2::str_view(dll_sha)});

    static tgwv2::JsonBuffer out_json{};
    require_true(tgwv2::serialize_enabled_dlls_json(list, out_json), "serialize enabled_dlls");
    require_true(tgwv2::write_store_json(store_dir, tgwv2::StoreFile::kEnabledDlls, tgwv2::buf_view(out_json)) ==
                     tgwv2::StoreErr::kOk,
                 "write enabled_dlls.json");
    require_true(tgwv2::arm_boot_latch(store_dir, "crashy_mod", "1006") == tgwv2::StoreErr::kOk,
                 "plant stale crash latch");

    const tgwv2::WorkshopSummary s1 = tgwv2::run_workshop_loader(cfg);
    require_true(s1.crash_recovered && tgwv2::str_view(s1.recovered_mod_id) == "crashy_mod",
                 "crash recovery triggered");
    require_true(s1.loaded == 2UL && s1.skipped == 3UL, "2 valid loaded (dep-ordered), 3 refused/skipped");
    require_true(!tgwv2::store_file_exists(store_dir, tgwv2::StoreFile::kBootPending), "boot_pending cleared");
    verify_persisted_results(store_dir);
}

void test_workshop_spec() {
    tgwv2::WorkshopSpec spec{};
    require_true(tgwv2::parse_workshop_spec("schema=1\nstore_dir=C:\\Users\\Test\\AppData\\Local\\TGWV2\n"
                                            "workshop_root=C:\\Steam\\steamapps\\workshop\\content\\2109370\n",
                                            spec),
                 "valid workshop.spec");
    require_true(tgwv2::spec_store_dir(spec) == L"C:\\Users\\Test\\AppData\\Local\\TGWV2", "store_dir parsed");
    require_true(tgwv2::spec_workshop_root(spec) == L"C:\\Steam\\steamapps\\workshop\\content\\2109370",
                 "workshop_root parsed");
    require_true(!tgwv2::parse_workshop_spec("schema=2\nstore_dir=C:\\a\nworkshop_root=C:\\b\n", spec),
                 "reject bad schema");
    require_true(!tgwv2::parse_workshop_spec("schema=1\nstore_dir=C:\\..\\bad\nworkshop_root=C:\\b\n", spec),
                 "reject dotdot path");
    require_true(!tgwv2::parse_workshop_spec("schema=1\nstore_dir=C:\\a\n", spec), "reject missing workshop_root");
}

} // namespace

int main(int argc, const char* const* argv) {
    require_true(argc == 4, "expected args: store_dir workshop_root dummy_dll");
    tgwv2::StorePath store_dir{};
    tgwv2::StorePath workshop_root{};
    tgwv2::StorePath dummy_dll{};
    widen_to(argv[1], store_dir);
    widen_to(argv[2], workshop_root);
    widen_to(argv[3], dummy_dll);
    test_workshop_spec();
    test_settings_store(store_dir.data());
    test_crash_latch(store_dir.data());
    test_workshop_loader(store_dir.data(), workshop_root.data(), dummy_dll.data());
    static_cast<void>(std::puts("workshop_test: PASS"));
    return 0;
}
