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

void test_colour_look_tokens_and_splice(std::wstring_view dir) {
    tgwv2::ColourLook parsed = tgwv2::ColourLook::kWarm;
    require_true(tgwv2::parse_colour_look_token("warm", parsed) && parsed == tgwv2::ColourLook::kWarm, "parse warm");
    require_true(tgwv2::parse_colour_look_token("neutral_daylight", parsed) &&
                     parsed == tgwv2::ColourLook::kNeutralDaylight,
                 "parse neutral_daylight");
    require_true(!tgwv2::parse_colour_look_token("", parsed) && !tgwv2::parse_colour_look_token("Warm", parsed) &&
                     !tgwv2::parse_colour_look_token("off", parsed),
                 "reject bad colour look tokens");
    const tgwv2::ColourLookLoad miss = tgwv2::load_colour_look_with_source(dir);
    require_true(miss.look == tgwv2::ColourLook::kNeutralDaylight && miss.source == tgwv2::SettingLoadSource::kDefault,
                 "missing defaults neutral_daylight with source=default");
    require_true(!tgwv2::store_file_exists(dir, tgwv2::StoreFile::kModSettings), "missing read does not create file");

    static tgwv2::JsonBuffer spliced{};
    require_true(tgwv2::splice_colour_look_json("", tgwv2::ColourLook::kWarm, spliced) == tgwv2::StoreErr::kInvalidJson,
                 "splice rejects empty");
    require_true(tgwv2::splice_colour_look_json(R"({"ui":123})", tgwv2::ColourLook::kWarm, spliced) ==
                     tgwv2::StoreErr::kInvalidJson,
                 "splice rejects non-object ui");
    require_true(tgwv2::splice_colour_look_json(R"({"ui":{},"ui":{}})", tgwv2::ColourLook::kWarm, spliced) ==
                     tgwv2::StoreErr::kInvalidJson,
                 "splice rejects duplicate ui");
    require_true(tgwv2::splice_colour_look_json(R"({"ui":{"colour_look":"warm","colour_look":"warm"}})",
                                                tgwv2::ColourLook::kNeutralDaylight,
                                                spliced) == tgwv2::StoreErr::kInvalidJson,
                 "splice rejects duplicate colour_look");
    require_true(tgwv2::splice_colour_look_json("{}", tgwv2::ColourLook::kNeutralDaylight, spliced) ==
                         tgwv2::StoreErr::kOk &&
                     tgwv2::buf_view(spliced) == R"({"ui":{"colour_look":"neutral_daylight"}})",
                 "splice empty object");
    require_true(tgwv2::splice_colour_look_json(R"({"ui":{}})", tgwv2::ColourLook::kWarm, spliced) ==
                         tgwv2::StoreErr::kOk &&
                     tgwv2::buf_view(spliced) == R"({"ui":{"colour_look":"warm"}})",
                 "splice empty ui object");
}

void test_colour_look_precedence(std::wstring_view dir) {
    tgwv2::ColourLook parsed = tgwv2::ColourLook::kNeutralDaylight;
    static tgwv2::JsonBuffer buf{};
    require_true(tgwv2::write_store_json(dir, tgwv2::StoreFile::kModSettings,
                                         R"({"schema":1,"ui":{"do_not_show_dll_warning":true},"mods":{}})") ==
                     tgwv2::StoreErr::kOk,
                 "write unset ui.colour_look settings");
    const tgwv2::ColourLookLoad unset_ui = tgwv2::load_colour_look_with_source(dir);
    require_true(unset_ui.look == tgwv2::ColourLook::kNeutralDaylight &&
                     unset_ui.source == tgwv2::SettingLoadSource::kDefault,
                 "unset ui.colour_look defaults neutral_daylight with source=default");
    require_true(tgwv2::write_colour_look(dir, tgwv2::ColourLook::kWarm) == tgwv2::StoreErr::kOk,
                 "persist explicit warm");
    const tgwv2::ColourLookLoad loaded_warm = tgwv2::load_colour_look_with_source(dir);
    require_true(loaded_warm.look == tgwv2::ColourLook::kWarm && loaded_warm.source == tgwv2::SettingLoadSource::kStore,
                 "reload explicit warm with source=store");
    require_true(tgwv2::write_mod_settings_preserving_colour_look(
                     dir, R"({"schema":1,"ui":{"do_not_show_dll_warning":true},"mods":{"srv":{"k":1}}})") ==
                     tgwv2::StoreErr::kOk,
                 "preserve explicit warm on absent ui.colour_look");
    require_true(tgwv2::read_store_file(dir, tgwv2::StoreFile::kModSettings, buf) == tgwv2::StoreErr::kOk, "read back");
    require_true(tgwv2::extract_colour_look_from_json(tgwv2::buf_view(buf), parsed) &&
                     parsed == tgwv2::ColourLook::kWarm,
                 "explicit warm preserved after absent write");
    require_true(tgwv2::buf_view(buf).find(R"("do_not_show_dll_warning":true)") != std::string_view::npos &&
                     tgwv2::buf_view(buf).find(R"("k":1)") != std::string_view::npos,
                 "unrelated settings saved alongside preserved look");
    constexpr std::string_view kStaleNeutral =
        R"({"schema":1,"ui":{"do_not_show_dll_warning":false,"colour_look":"neutral_daylight"},)"
        R"("mods":{"srv":{"k":2}}})";
    require_true(tgwv2::write_mod_settings_preserving_colour_look(dir, kStaleNeutral) == tgwv2::StoreErr::kOk,
                 "preserve explicit warm on stale neutral_daylight write");
    require_true(tgwv2::load_colour_look_with_source(dir).look == tgwv2::ColourLook::kWarm,
                 "stale neutral_daylight write cannot revert explicit warm");
    require_true(tgwv2::write_mod_settings_preserving_colour_look(dir, R"({"schema":1,"mods":{"srv":{"k":3}}})") ==
                     tgwv2::StoreErr::kOk,
                 "preserve explicit warm when ui omitted");
    require_true(tgwv2::load_colour_look_with_source(dir).look == tgwv2::ColourLook::kWarm,
                 "omitted ui write cannot erase explicit warm");
    require_true(tgwv2::write_colour_look(dir, tgwv2::ColourLook::kNeutralDaylight) == tgwv2::StoreErr::kOk,
                 "switch to explicit neutral_daylight");
    const tgwv2::ColourLookLoad loaded_nd = tgwv2::load_colour_look_with_source(dir);
    require_true(loaded_nd.look == tgwv2::ColourLook::kNeutralDaylight &&
                     loaded_nd.source == tgwv2::SettingLoadSource::kStore,
                 "reload explicit neutral_daylight with source=store");
    require_true(tgwv2::read_store_file(dir, tgwv2::StoreFile::kModSettings, buf) == tgwv2::StoreErr::kOk &&
                     tgwv2::buf_view(buf).find(R"("k":3)") != std::string_view::npos,
                 "mods.srv.k=3 preserved");
    require_true(tgwv2::write_mod_settings_preserving_colour_look(
                     dir, R"({"schema":1,"ui":{"colour_look":"warm"},"mods":{"srv":{"k":4}}})") == tgwv2::StoreErr::kOk,
                 "stale warm write after neutral_daylight");
    require_true(tgwv2::load_colour_look_with_source(dir).look == tgwv2::ColourLook::kNeutralDaylight,
                 "stale warm cannot revert explicit neutral_daylight");
}

void test_colour_look_fail_closed(std::wstring_view dir) {
    static tgwv2::JsonBuffer buf{};
    tgwv2::StorePath ms_path{};
    join_w(dir, L"mod_settings.json", ms_path);
    require_true(write_raw_file(ms_path.data(), R"({"schema":1,"ui":{"colour_look":"unknown"}})"),
                 "plant unknown colour_look");
    const tgwv2::ColourLookLoad unknown = tgwv2::load_colour_look_with_source(dir);
    require_true(unknown.look == tgwv2::ColourLook::kNeutralDaylight &&
                     unknown.source == tgwv2::SettingLoadSource::kFallback,
                 "unknown token falls back to neutral_daylight with source=fallback");
    require_true(write_raw_file(ms_path.data(), "{broken"), "plant corrupt mod_settings.json");
    const tgwv2::ColourLookLoad bad = tgwv2::load_colour_look_with_source(dir);
    require_true(bad.look == tgwv2::ColourLook::kNeutralDaylight && bad.source == tgwv2::SettingLoadSource::kFallback,
                 "corrupt reads neutral_daylight default with source=fallback");
    require_true(tgwv2::write_colour_look(dir, tgwv2::ColourLook::kWarm) == tgwv2::StoreErr::kInvalidJson,
                 "corrupt blocks write_colour_look");
    require_true(tgwv2::write_mod_settings_preserving_colour_look(dir, R"({"schema":1,"mods":{}})") ==
                     tgwv2::StoreErr::kInvalidJson,
                 "corrupt blocks generic Settings_Write");
    require_true(tgwv2::read_store_file(dir, tgwv2::StoreFile::kModSettings, buf) == tgwv2::StoreErr::kOk &&
                     tgwv2::buf_view(buf) == "{broken",
                 "corrupt bytes preserved untouched");

    static std::array<char, tgwv2::kMaxStoreJsonBytes + 32U> big{};
    big.fill(' ');
    big[0] = '{';
    big[big.size() - 1U] = '}';
    require_true(write_raw_file(ms_path.data(), {big.data(), big.size()}), "plant oversize mod_settings.json");
    require_true(tgwv2::write_colour_look(dir, tgwv2::ColourLook::kWarm) == tgwv2::StoreErr::kTooLarge,
                 "oversize blocks write_colour_look");
    require_true(tgwv2::write_mod_settings_preserving_colour_look(dir, R"({"schema":1,"mods":{}})") ==
                     tgwv2::StoreErr::kTooLarge,
                 "oversize blocks generic Settings_Write");
}

void test_colour_look_store(std::wstring_view base_dir) {
    tgwv2::StorePath sub_dir{};
    join_w(base_dir, L"colour_look_test", sub_dir);
    require_true(CreateDirectoryW(sub_dir.data(), nullptr) != 0 || GetLastError() == ERROR_ALREADY_EXISTS,
                 "create colour_look_test dir");
    const std::wstring_view dir(sub_dir.data());
    test_colour_look_tokens_and_splice(dir);
    test_colour_look_precedence(dir);
    test_colour_look_fail_closed(dir);
}

void test_remains_setting_splice(std::wstring_view dir) {
    const tgwv2::RemainsSettingLoad miss = tgwv2::load_keep_bodies_and_shell_holes_with_source(dir);
    require_true(miss.keep_bodies_and_shell_holes && miss.source == tgwv2::SettingLoadSource::kDefault,
                 "missing defaults keep_bodies_and_shell_holes=true");
    require_true(!tgwv2::store_file_exists(dir, tgwv2::StoreFile::kModSettings), "missing read does not create file");

    static tgwv2::JsonBuffer spliced{};
    require_true(tgwv2::splice_keep_bodies_and_shell_holes_json("", false, spliced) == tgwv2::StoreErr::kInvalidJson,
                 "remains splice rejects empty");
    require_true(tgwv2::splice_keep_bodies_and_shell_holes_json(R"({"mods":123})", false, spliced) ==
                     tgwv2::StoreErr::kInvalidJson,
                 "remains splice rejects non-object mods");
    require_true(tgwv2::splice_keep_bodies_and_shell_holes_json(R"({"mods":{"v2_battlefield":1}})", false, spliced) ==
                     tgwv2::StoreErr::kInvalidJson,
                 "remains splice rejects non-object v2_battlefield");
    require_true(tgwv2::splice_keep_bodies_and_shell_holes_json("{}", false, spliced) == tgwv2::StoreErr::kOk &&
                     tgwv2::buf_view(spliced) == R"({"mods":{"v2_battlefield":{"keep_bodies_and_shell_holes":false}}})",
                 "remains splice empty object");
    require_true(tgwv2::splice_keep_bodies_and_shell_holes_json(
                     R"({"ui":{"colour_look":"warm"},"mods":{"srv":{"k":1}}})", false, spliced) == tgwv2::StoreErr::kOk,
                 "remains splice preserves ui and sibling mods");
    bool extracted = true;
    require_true(tgwv2::extract_keep_bodies_and_shell_holes_from_json(tgwv2::buf_view(spliced), extracted) &&
                     !extracted,
                 "extract false after splice");
    require_true(tgwv2::buf_view(spliced).find(R"("colour_look":"warm")") != std::string_view::npos &&
                     tgwv2::buf_view(spliced).find(R"("srv":{"k":1})") != std::string_view::npos,
                 "unrelated ui and mods intact");
}

void test_remains_setting_store(std::wstring_view base_dir) {
    tgwv2::StorePath sub_dir{};
    join_w(base_dir, L"remains_setting_test", sub_dir);
    require_true(CreateDirectoryW(sub_dir.data(), nullptr) != 0 || GetLastError() == ERROR_ALREADY_EXISTS,
                 "create remains_setting_test dir");
    const std::wstring_view dir(sub_dir.data());
    test_remains_setting_splice(dir);

    require_true(tgwv2::write_keep_bodies_and_shell_holes(dir, false) == tgwv2::StoreErr::kOk, "write false");
    const tgwv2::RemainsSettingLoad off = tgwv2::load_keep_bodies_and_shell_holes_with_source(dir);
    require_true(!off.keep_bodies_and_shell_holes && off.source == tgwv2::SettingLoadSource::kStore, "reload false");
    require_true(tgwv2::write_keep_bodies_and_shell_holes(dir, true) == tgwv2::StoreErr::kOk, "write true");
    const tgwv2::RemainsSettingLoad on = tgwv2::load_keep_bodies_and_shell_holes_with_source(dir);
    require_true(on.keep_bodies_and_shell_holes && on.source == tgwv2::SettingLoadSource::kStore, "reload true");

    tgwv2::StorePath ms_path{};
    join_w(dir, L"mod_settings.json", ms_path);
    require_true(write_raw_file(ms_path.data(), R"({"mods":{"v2_battlefield":{"keep_bodies_and_shell_holes":"yes"}}})"),
                 "plant non-bool remains setting");
    const tgwv2::RemainsSettingLoad bad_tok = tgwv2::load_keep_bodies_and_shell_holes_with_source(dir);
    require_true(bad_tok.keep_bodies_and_shell_holes && bad_tok.source == tgwv2::SettingLoadSource::kFallback,
                 "non-bool falls back to default true");
    require_true(write_raw_file(ms_path.data(), "{broken"), "plant corrupt remains json");
    require_true(tgwv2::write_keep_bodies_and_shell_holes(dir, false) == tgwv2::StoreErr::kInvalidJson,
                 "corrupt blocks write_keep_bodies_and_shell_holes");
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

struct ExpectedStatus {
    std::string_view mod_id;
    std::string_view status;
    bool enabled;
};

void verify_one_status(const tgwv2::EnabledDllEntry& e) {
    constexpr std::array<ExpectedStatus, 14> kExpected = {
        {
            {.mod_id = "core_lib", .status = "loaded", .enabled = true},
            {.mod_id = "dep_mod", .status = "loaded", .enabled = true},
            {.mod_id = "fork_mod", .status = "loaded", .enabled = true},
            {.mod_id = "old_mod", .status = "incompatible_build", .enabled = true},
            {.mod_id = "tampered_mod", .status = "paused_updated_reconfirm", .enabled = true},
            {.mod_id = "removed_mod", .status = "removed_auto_disabled", .enabled = false},
            {.mod_id = "wrong_wid_mod", .status = "removed_auto_disabled", .enabled = false},
            {.mod_id = "crashy_mod", .status = "crashed_auto_disabled", .enabled = false},
            {.mod_id = "fail_init_mod", .status = "init_failed", .enabled = false},
            {.mod_id = "dep_of_fail", .status = "missing_dependency", .enabled = true},
            {.mod_id = "trans_mid", .status = "missing_dependency", .enabled = true},
            {.mod_id = "trans_leaf", .status = "missing_dependency", .enabled = true},
            {.mod_id = "cyc_a", .status = "dependency_cycle", .enabled = true},
            {.mod_id = "cyc_b", .status = "dependency_cycle", .enabled = true},
        },
    };
    const std::string_view id = tgwv2::str_view(e.mod_id);
    const std::string_view st = tgwv2::str_view(e.status);
    for (const auto& exp : kExpected) {
        if (id == exp.mod_id) {
            require_true(st == exp.status && e.enabled == exp.enabled, "persisted mod status/enabled mismatch");
            return;
        }
    }
    require_true(false, "unexpected mod_id in persisted enabled_dlls.json");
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
    require_true(rpt.find("mod=core_lib status=loaded") != std::string_view::npos &&
                     rpt.find("mod_log mod=core_lib msg=core_lib ready") != std::string_view::npos,
                 "report contains core_lib loaded and WorkshopHostApi log line");
    const std::size_t core_pos = rpt.find("mod=core_lib status=loaded");
    const std::size_t dep_pos = rpt.find("mod=dep_mod status=loaded");
    require_true(core_pos != std::string_view::npos && dep_pos != std::string_view::npos && core_pos < dep_pos,
                 "core_lib loaded before dep_mod");
    std::array<char, 128> hook_out{};
    DWORD hook_len = 0;
    require_true(tgwv2::invoke_workshop_lua_hook({.mod_id = "core_lib", .hook_name = "echo", .arg = "v2"},
                                                 hook_out.data(), static_cast<DWORD>(hook_out.size()), hook_len) &&
                     std::string_view(hook_out.data(), hook_len) == "core_lib:v2",
                 "WorkshopHostApi registered echo hook returns core_lib:v2");
    require_true(!tgwv2::invoke_workshop_lua_hook({.mod_id = "core_lib", .hook_name = "missing", .arg = "v2"},
                                                  hook_out.data(), static_cast<DWORD>(hook_out.size()), hook_len),
                 "unknown hook returns false");
    require_true(rpt.find("mod=fail_init_mod status=init_failed") != std::string_view::npos,
                 "report contains fail_init_mod");
    require_true(rpt.find("mod=dep_of_fail status=missing_dependency detail=dependency_load_failed") !=
                     std::string_view::npos,
                 "dep_of_fail skipped after fail_init_mod");
}

void add_entry(tgwv2::EnabledDllList& list, const EntrySeed& seed) {
    auto& e = list.items[list.count++];
    tgwv2::str_assign(e.mod_id, seed.mod_id);
    tgwv2::str_assign(e.workshop_id, seed.wid);
    e.enabled = true;
    tgwv2::str_assign(e.sha256, seed.sha);
    tgwv2::str_assign(e.status, "pending");
}

void seed_extra_workshop_items(std::wstring_view workshop_root, const wchar_t* dummy_dll) {
    constexpr std::array<ItemSeed, 9> kExtra = {
        {
            {
                .wid = L"1007",
                .manifest =
                    R"({"mod_id":"fail_init_mod","name":"Fail Init","version":"1.0","dll":"fail_init.dll","target_build":17044257,"abi":1})",
                .dst_leaf = L"fail_init.dll",
            },
            {
                .wid = L"1008",
                .manifest =
                    R"({"mod_id":"dep_of_fail","name":"Dep Of Fail","version":"1.0","dll":"dep_fail.dll","target_build":17044257,"abi":1,"requires":["fail_init_mod"]})",
                .dst_leaf = L"dep_fail.dll",
            },
            {
                .wid = L"1009",
                .manifest =
                    R"({"mod_id":"trans_mid","name":"Trans Mid","version":"1.0","dll":"trans_mid.dll","target_build":17044257,"abi":1,"requires":["absent_dep"]})",
                .dst_leaf = L"trans_mid.dll",
            },
            {
                .wid = L"1010",
                .manifest =
                    R"({"mod_id":"trans_leaf","name":"Trans Leaf","version":"1.0","dll":"trans_leaf.dll","target_build":17044257,"abi":1,"requires":["trans_mid"]})",
                .dst_leaf = L"trans_leaf.dll",
            },
            {
                .wid = L"1011",
                .manifest =
                    R"({"mod_id":"cyc_a","name":"Cyc A","version":"1.0","dll":"cyc_a.dll","target_build":17044257,"abi":1,"requires":["cyc_b"]})",
                .dst_leaf = L"cyc_a.dll",
            },
            {
                .wid = L"1012",
                .manifest =
                    R"({"mod_id":"cyc_b","name":"Cyc B","version":"1.0","dll":"cyc_b.dll","target_build":17044257,"abi":1,"requires":["cyc_a"]})",
                .dst_leaf = L"cyc_b.dll",
            },
            {
                .wid = L"1013",
                .manifest =
                    R"({"mod_id":"wrong_wid_mod","name":"Wrong WID","version":"1.0","dll":"wrong_wid.dll","target_build":17044257,"abi":1})",
                .dst_leaf = L"wrong_wid.dll",
            },
            {
                .wid = L"1014",
                .manifest =
                    R"({"mod_id":"fork_mod","name":"Fork Orig","version":"1.0","dll":"fork_orig.dll","target_build":17044257,"abi":1})",
                .dst_leaf = L"fork_orig.dll",
            },
            {
                .wid = L"1015",
                .manifest =
                    R"({"mod_id":"fork_mod","name":"Fork Maintained","version":"1.1","dll":"fork_new.dll","target_build":17044257,"abi":1})",
                .dst_leaf = L"fork_new.dll",
            },
        },
    };
    for (const auto& item : kExtra) {
        setup_workshop_item(workshop_root, item, dummy_dll);
    }
}

void test_json_reader_edge_cases() {
    tgwv2::WorkshopManifest man{};
    constexpr std::string_view kTricky =
        R"({"meta":{"mod_id":"spoof","version":"0.0","arr":["}"]},"name":"version","mod_id":"dll","version":"1.2\"beta}","dll":"real.dll","target_build":17044257,"abi":1})";
    require_true(tgwv2::parse_workshop_manifest(kTricky, "777", man), "parse tricky manifest");
    require_true(tgwv2::str_view(man.mod_id) == "dll", "mod_id not confused by nested key");
    require_true(tgwv2::str_view(man.name) == "version", "name value equal to another key name");
    require_true(tgwv2::str_view(man.version) == "1.2\"beta}", "version decoded escaped quote and brace");
    require_true(tgwv2::str_view(man.dll_leaf) == "real.dll", "dll leaf parsed after mod_id==dll");
}

void verify_dry_run_readonly(std::wstring_view store_dir, std::wstring_view workshop_root) {
    require_true(tgwv2::arm_boot_latch(store_dir, "dep_mod", "1002") == tgwv2::StoreErr::kOk, "plant dry-run latch");
    static tgwv2::JsonBuffer enabled_before{};
    static tgwv2::JsonBuffer report_before{};
    static tgwv2::JsonBuffer latch_before{};
    require_true(tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kEnabledDlls, enabled_before) ==
                     tgwv2::StoreErr::kOk,
                 "snapshot enabled_dlls before dry_run");
    require_true(tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kLoaderReport, report_before) ==
                     tgwv2::StoreErr::kOk,
                 "snapshot report before dry_run");
    require_true(tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kBootPending, latch_before) ==
                     tgwv2::StoreErr::kOk,
                 "snapshot latch before dry_run");
    const tgwv2::WorkshopConfig dry_cfg{
        .store_dir = store_dir,
        .workshop_root = workshop_root,
        .game_build = kTestBuild,
        .loader_abi = tgwv2::kWorkshopLoaderAbi,
        .dry_run = true,
    };
    const tgwv2::WorkshopSummary s2 = tgwv2::run_workshop_loader(dry_cfg);
    require_true(s2.crash_recovered && tgwv2::str_view(s2.recovered_mod_id) == "dep_mod", "dry_run peeks latch");
    require_true(s2.discovered == 14UL && s2.enabled == 9UL && s2.loaded == 2UL && s2.skipped == 7UL,
                 "dry_run summary matches read-only evaluation");
    static tgwv2::JsonBuffer enabled_after{};
    static tgwv2::JsonBuffer report_after{};
    static tgwv2::JsonBuffer latch_after{};
    require_true(tgwv2::store_file_exists(store_dir, tgwv2::StoreFile::kBootPending), "dry_run keeps boot_pending");
    require_true(tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kBootPending, latch_after) ==
                         tgwv2::StoreErr::kOk &&
                     tgwv2::buf_view(latch_after) == tgwv2::buf_view(latch_before),
                 "dry_run leaves boot_pending unchanged");
    require_true(tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kEnabledDlls, enabled_after) ==
                         tgwv2::StoreErr::kOk &&
                     tgwv2::buf_view(enabled_after) == tgwv2::buf_view(enabled_before),
                 "dry_run leaves enabled_dlls unchanged");
    require_true(tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kLoaderReport, report_after) ==
                         tgwv2::StoreErr::kOk &&
                     tgwv2::buf_view(report_after) == tgwv2::buf_view(report_before),
                 "dry_run leaves loader-report unchanged");
    require_true(tgwv2::clear_boot_latch(store_dir) == tgwv2::StoreErr::kOk, "clean up dry-run test latch");
}

void verify_always_on_core_and_crash_isolation(std::wstring_view store_dir, std::wstring_view workshop_root) {
    const tgwv2::WorkshopConfig live_cfg{
        .store_dir = store_dir,
        .workshop_root = workshop_root,
        .game_build = kTestBuild,
        .loader_abi = tgwv2::kWorkshopLoaderAbi,
        .dry_run = false,
    };
    static tgwv2::JsonBuffer after_core{};
    static tgwv2::EnabledDllList parsed_after{};
    const auto verify_only_core_loaded = [&](const char* msg) {
        require_true(
            tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kEnabledDlls, after_core) == tgwv2::StoreErr::kOk &&
                tgwv2::parse_enabled_dlls_json(tgwv2::buf_view(after_core), parsed_after) && parsed_after.count == 1U &&
                parsed_after.items[0].enabled && tgwv2::str_view(parsed_after.items[0].status) == "loaded",
            msg);
    };
    // Forged third-party list trying to disable tgwv2_core must NEVER turn our built-in core off.
    constexpr std::string_view kCoreOff =
        R"({"mods":[{"mod_id":"tgwv2_core","workshop_id":"0","enabled":false,"sha256":"","status":"pending_off"}]})";
    require_true(tgwv2::write_validated_enabled_dlls(store_dir, kCoreOff) == tgwv2::StoreErr::kOk,
                 "write_validated_enabled_dlls normalizes forged tgwv2_core enabled=false");
    require_true(tgwv2::is_core_dll_enabled(store_dir), "tgwv2_core remains enabled even after forged disable");
    static_cast<void>(tgwv2::run_workshop_loader(live_cfg));
    verify_only_core_loaded("tgwv2_core stays enabled=true status=loaded across reboot");
    // Stale third-party latch naming tgwv2_core must NEVER disable tgwv2_core.
    require_true(tgwv2::arm_boot_latch(store_dir, "tgwv2_core", "0") == tgwv2::StoreErr::kOk,
                 "plant forged core latch");
    static_cast<void>(tgwv2::run_workshop_loader(live_cfg));
    verify_only_core_loaded("forged third-party latch cannot disable tgwv2_core");
    // Unknown-culprit third-party crash pauses all other enabled third-party mods while keeping tgwv2_core ON.
    constexpr std::string_view kUnknownCrashList =
        R"({"mods":[)"
        R"({"mod_id":"tgwv2_core","workshop_id":"0","enabled":true,"sha256":"","status":"loaded"},)"
        R"({"mod_id":"fork_mod","workshop_id":"1015","enabled":true,"sha256":"","status":"loaded"})"
        R"(]})";
    require_true(tgwv2::write_validated_enabled_dlls(store_dir, kUnknownCrashList) == tgwv2::StoreErr::kOk,
                 "seed unknown-culprit list");
    require_true(tgwv2::arm_boot_latch(store_dir, "ghost_mod", "7777") == tgwv2::StoreErr::kOk,
                 "plant unknown-culprit stale latch");
    const tgwv2::WorkshopSummary s_unk = tgwv2::run_workshop_loader(live_cfg);
    require_true(s_unk.crash_recovered &&
                     tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kEnabledDlls, after_core) ==
                         tgwv2::StoreErr::kOk &&
                     tgwv2::parse_enabled_dlls_json(tgwv2::buf_view(after_core), parsed_after) &&
                     parsed_after.count == 2U && parsed_after.items[0].enabled &&
                     tgwv2::str_view(parsed_after.items[0].status) == "loaded" && !parsed_after.items[1].enabled &&
                     tgwv2::str_view(parsed_after.items[1].status) == "other_mods_crash_paused",
                 "unknown-culprit crash pauses all other third-party mods while keeping tgwv2_core ON");
}

void verify_bridge_store_helpers(std::wstring_view store_dir, std::wstring_view workshop_root) {
    static tgwv2::JsonBuffer orig_enabled{};
    require_true(tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kEnabledDlls, orig_enabled) ==
                     tgwv2::StoreErr::kOk,
                 "snapshot enabled_dlls before bridge helper test");
    const tgwv2::WorkshopConfig cfg{
        .store_dir = store_dir,
        .workshop_root = workshop_root,
        .game_build = kTestBuild,
        .loader_abi = tgwv2::kWorkshopLoaderAbi,
        .dry_run = true,
    };
    static tgwv2::JsonBuffer state_json{};
    require_true(tgwv2::build_dll_state_json(cfg, false, true, state_json), "build_dll_state_json succeeds");
    const std::string_view sv = tgwv2::buf_view(state_json);
    require_true(tgwv2::is_valid_json_object(sv), "dll state snapshot is valid json object");
    require_true(
        sv.starts_with(R"({"is_test_kit":false,"core_loaded":true,"core_crash_stopped":false,"discovered":[)") &&
            sv.find(R"("persisted":{)") != std::string_view::npos,
        "dll state has is_test_kit, core_loaded, core_crash_stopped, discovered, and persisted sections");
    require_true(
        tgwv2::build_dll_state_json(cfg, false, false, state_json, true) &&
            tgwv2::buf_view(state_json)
                .starts_with(R"({"is_test_kit":false,"core_loaded":false,"core_crash_stopped":true,"discovered":[)"),
        "own crash stop reports core_loaded=false and core_crash_stopped=true");
    require_true(sv.find(R"("mod_id":"core_lib")") != std::string_view::npos &&
                     sv.find(R"("status":"incompatible_build")") != std::string_view::npos &&
                     sv.find(R"("workshop_id":"1015")") != std::string_view::npos,
                 "dll state includes core_lib, incompatible_build, and fork 1015");
    require_true(tgwv2::write_validated_enabled_dlls(store_dir, "bad json") == tgwv2::StoreErr::kInvalidJson,
                 "write_validated_enabled_dlls rejects bad json");
    // Round-trip non-empty list with forked Workshop items sharing mod_id + tgwv2_core across run_workshop_loader.
    constexpr std::string_view kForkAndCore =
        R"({"mods":[)"
        R"({"mod_id":"tgwv2_core","workshop_id":"0","enabled":true,"sha256":"","status":"pending_on"},)"
        R"({"mod_id":"fork_mod","workshop_id":"1014","enabled":false,"sha256":"","status":"not_loaded"},)"
        R"({"mod_id":"fork_mod","workshop_id":"1015","enabled":false,"sha256":"","status":"not_loaded"})"
        R"(]})";
    require_true(tgwv2::write_validated_enabled_dlls(store_dir, kForkAndCore) == tgwv2::StoreErr::kOk,
                 "write_validated_enabled_dlls writes forked entries and core");
    require_true(tgwv2::is_core_dll_enabled(store_dir), "tgwv2_core enabled=true reads true");
    const tgwv2::WorkshopConfig live_cfg{
        .store_dir = store_dir,
        .workshop_root = workshop_root,
        .game_build = kTestBuild,
        .loader_abi = tgwv2::kWorkshopLoaderAbi,
        .dry_run = false,
    };
    static_cast<void>(tgwv2::run_workshop_loader(live_cfg));
    static tgwv2::JsonBuffer after_core{};
    static tgwv2::EnabledDllList parsed_after{};
    require_true(
        tgwv2::read_store_file(store_dir, tgwv2::StoreFile::kEnabledDlls, after_core) == tgwv2::StoreErr::kOk &&
            tgwv2::parse_enabled_dlls_json(tgwv2::buf_view(after_core), parsed_after) && parsed_after.count == 3U,
        "forked (mod_id, workshop_id) pair and tgwv2_core all survive run_workshop_loader");
    require_true(tgwv2::str_view(parsed_after.items[0].mod_id) == "tgwv2_core" && parsed_after.items[0].enabled &&
                     tgwv2::str_view(parsed_after.items[0].status) == "loaded",
                 "tgwv2_core stays enabled=true status=loaded (never removed_auto_disabled)");
    verify_always_on_core_and_crash_isolation(store_dir, workshop_root);
    require_true(tgwv2::write_validated_enabled_dlls(store_dir, R"({"mods":[]})") == tgwv2::StoreErr::kOk,
                 "write_validated_enabled_dlls writes clean empty list");
    require_true(tgwv2::is_core_dll_enabled(store_dir), "absent tgwv2_core defaults enabled=true");
    require_true(tgwv2::write_store_json(store_dir, tgwv2::StoreFile::kEnabledDlls, tgwv2::buf_view(orig_enabled)) ==
                     tgwv2::StoreErr::kOk,
                 "restore enabled_dlls after bridge helper test");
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
    seed_extra_workshop_items(workshop_root, dummy_dll);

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
    require_true(s0.discovered == 14UL && s0.enabled == 0UL && s0.loaded == 0UL, "default-off loads nothing");

    static tgwv2::EnabledDllList list{};
    list.count = 0;
    const std::string_view sha = tgwv2::str_view(dll_sha);
    add_entry(list, {.mod_id = "dep_mod", .wid = "1002", .sha = sha});
    add_entry(list, {.mod_id = "core_lib", .wid = "1001", .sha = sha});
    add_entry(list, {.mod_id = "fork_mod", .wid = "1015", .sha = sha});
    add_entry(list, {.mod_id = "old_mod", .wid = "1003", .sha = sha});
    add_entry(list, {
                        .mod_id = "tampered_mod",
                        .wid = "1004",
                        .sha = "0000000000000000000000000000000000000000000000000000000000000000",
                    });
    add_entry(list, {.mod_id = "removed_mod", .wid = "9999", .sha = sha});
    add_entry(list, {.mod_id = "crashy_mod", .wid = "1006", .sha = sha});
    add_entry(list, {.mod_id = "dep_of_fail", .wid = "1008", .sha = sha});
    add_entry(list, {.mod_id = "fail_init_mod", .wid = "1007", .sha = sha});
    add_entry(list, {.mod_id = "trans_leaf", .wid = "1010", .sha = sha});
    add_entry(list, {.mod_id = "trans_mid", .wid = "1009", .sha = sha});
    add_entry(list, {.mod_id = "cyc_a", .wid = "1011", .sha = sha});
    add_entry(list, {.mod_id = "cyc_b", .wid = "1012", .sha = sha});
    add_entry(list, {.mod_id = "wrong_wid_mod", .wid = "8888", .sha = sha});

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
    require_true(s1.loaded == 3UL && s1.skipped == 10UL,
                 "3 valid loaded (dep-ordered + fork 1015), 10 refused/skipped");
    require_true(!tgwv2::store_file_exists(store_dir, tgwv2::StoreFile::kBootPending), "boot_pending cleared");
    verify_persisted_results(store_dir);
    verify_dry_run_readonly(store_dir, workshop_root);
    verify_bridge_store_helpers(store_dir, workshop_root);
}

struct WorkshopTestDirs {
    std::wstring_view store_dir;
    std::wstring_view workshop_root;
};

void test_per_mod_latch_clear_regression(WorkshopTestDirs dirs) {
    const tgwv2::WorkshopConfig cfg{
        .store_dir = dirs.store_dir,
        .workshop_root = dirs.workshop_root,
        .game_build = kTestBuild,
        .loader_abi = tgwv2::kWorkshopLoaderAbi,
        .dry_run = false,
    };
    static tgwv2::WorkshopManifestList discovered{};
    tgwv2::scan_workshop_manifests(dirs.workshop_root, discovered);
    const tgwv2::WorkshopManifest* core_man = nullptr;
    const tgwv2::WorkshopManifest* fail_man = nullptr;
    for (std::size_t i = 0; i < discovered.count; ++i) {
        const std::string_view id = tgwv2::str_view(discovered.items[i].mod_id);
        if (id == "core_lib") {
            core_man = &discovered.items[i];
        } else if (id == "fail_init_mod") {
            fail_man = &discovered.items[i];
        }
    }
    require_true(core_man != nullptr && fail_man != nullptr, "found core_lib and fail_init_mod manifests");
    tgwv2::EnabledDllEntry ok_entry{};
    tgwv2::str_assign(ok_entry.mod_id, "core_lib");
    tgwv2::str_assign(ok_entry.workshop_id, tgwv2::str_view(core_man->workshop_id));
    ok_entry.enabled = true;
    require_true(tgwv2::load_one_workshop_dll(cfg, *core_man, ok_entry), "load_one_workshop_dll succeeds on core_lib");
    require_true(!tgwv2::store_file_exists(dirs.store_dir, tgwv2::StoreFile::kBootPending),
                 "F5a: boot_pending cleared immediately on healthy load return");

    tgwv2::EnabledDllEntry bad_entry{};
    tgwv2::str_assign(bad_entry.mod_id, "fail_init_mod");
    tgwv2::str_assign(bad_entry.workshop_id, tgwv2::str_view(fail_man->workshop_id));
    bad_entry.enabled = true;
    require_true(!tgwv2::load_one_workshop_dll(cfg, *fail_man, bad_entry),
                 "load_one_workshop_dll returns false on fail_init_mod");
    require_true(!tgwv2::store_file_exists(dirs.store_dir, tgwv2::StoreFile::kBootPending),
                 "F5a: boot_pending cleared immediately on init_failed return");
}

void test_enabled_dlls_too_many_regression(std::wstring_view store_dir) {
    static tgwv2::JsonBuffer huge{};
    huge.len = 0U;
    constexpr std::string_view kHead = R"({"mods":[)";
    std::memcpy(huge.data.data(), kHead.data(), kHead.size());
    std::size_t pos = kHead.size();
    for (std::size_t i = 0; i <= tgwv2::kMaxWorkshopMods; ++i) {
        std::array<char, 192> item{};
        const int n = std::snprintf(item.data(), item.size(),
                                    R"(%s{"mod_id":"mod_%03zu","workshop_id":"%zu","enabled":true,"sha256":")"
                                    "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
                                    R"(","status":"loaded"})",
                                    i > 0U ? "," : "", i, 2000U + i);
        require_true(n > 0 && pos + static_cast<std::size_t>(n) + 2U < huge.data.size(), "build >64 mods json");
        std::memcpy(huge.data.data() + pos, item.data(), static_cast<std::size_t>(n));
        pos += static_cast<std::size_t>(n);
    }
    huge.data[pos++] = ']';
    huge.data[pos++] = '}';
    huge.len = pos;
    require_true(tgwv2::write_validated_enabled_dlls(store_dir, tgwv2::buf_view(huge)) == tgwv2::StoreErr::kTooLarge,
                 "F5b: >64 unique enabled mods rejected as kTooLarge");
}

void test_enabled_dlls_strict_and_compact_regression(WorkshopTestDirs dirs) {
    static tgwv2::JsonBuffer orig{};
    require_true(tgwv2::read_store_file(dirs.store_dir, tgwv2::StoreFile::kEnabledDlls, orig) == tgwv2::StoreErr::kOk,
                 "snapshot enabled_dlls");
    constexpr std::string_view kGood = R"({"mods":[{"mod_id":"good_mod","workshop_id":"1001","enabled":true,"sha256":")"
                                       "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
                                       R"(","status":"loaded"}]})";
    require_true(tgwv2::write_validated_enabled_dlls(dirs.store_dir, kGood) == tgwv2::StoreErr::kOk, "seed good list");
    require_true(tgwv2::write_validated_enabled_dlls(dirs.store_dir, R"({"mods":[123,{"mod_id":"BAD!"}]})") ==
                     tgwv2::StoreErr::kInvalidJson,
                 "F5b: malformed array element rejected");
    test_enabled_dlls_too_many_regression(dirs.store_dir);
    static tgwv2::JsonBuffer after{};
    require_true(tgwv2::read_store_file(dirs.store_dir, tgwv2::StoreFile::kEnabledDlls, after) ==
                         tgwv2::StoreErr::kOk &&
                     tgwv2::buf_view(after).find("good_mod") != std::string_view::npos,
                 "F5b: valid enabled_dlls preserved after rejected writes");

    static tgwv2::JsonBuffer padded{};
    padded.len = 0U;
    std::memcpy(padded.data.data(), kGood.data(), kGood.size() - 1U);
    std::size_t pos = kGood.size() - 1U;
    while (pos < 55000U) {
        padded.data[pos++] = ' ';
    }
    padded.data[pos++] = '}';
    padded.len = pos;
    require_true(tgwv2::write_store_json(dirs.store_dir, tgwv2::StoreFile::kEnabledDlls, tgwv2::buf_view(padded)) ==
                     tgwv2::StoreErr::kOk,
                 "write whitespace-padded enabled_dlls");
    const tgwv2::WorkshopConfig cfg{
        .store_dir = dirs.store_dir,
        .workshop_root = dirs.workshop_root,
        .game_build = kTestBuild,
        .loader_abi = tgwv2::kWorkshopLoaderAbi,
        .dry_run = true,
    };
    static tgwv2::JsonBuffer state_buf{};
    require_true(tgwv2::build_dll_state_json(cfg, false, true, state_buf, false),
                 "F5c: build_dll_state_json compacts persisted enabled_dlls under 64 KiB");
    require_true(tgwv2::write_store_json(dirs.store_dir, tgwv2::StoreFile::kEnabledDlls, tgwv2::buf_view(orig)) ==
                     tgwv2::StoreErr::kOk,
                 "restore enabled_dlls");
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
    require_true(!spec.allow_steam_restart, "allow_steam_restart defaults false");
    require_true(
        tgwv2::parse_workshop_spec("schema=1\nstore_dir=C:\\a\nworkshop_root=C:\\b\nallow_steam_restart=1\n", spec) &&
            spec.allow_steam_restart,
        "explicit allow_steam_restart=1 accepted");
    require_true(
        !tgwv2::parse_workshop_spec("schema=1\nstore_dir=C:\\a\nworkshop_root=C:\\b\nallow_steam_restart=yes\n", spec),
        "reject invalid allow_steam_restart");
    require_true(!tgwv2::parse_workshop_spec("schema=2\nstore_dir=C:\\a\nworkshop_root=C:\\b\n", spec),
                 "reject bad schema");
    require_true(!tgwv2::parse_workshop_spec("schema=1\nstore_dir=C:\\..\\bad\nworkshop_root=C:\\b\n", spec),
                 "reject dotdot path");
    require_true(!tgwv2::parse_workshop_spec("schema=1\nstore_dir=/home/user/TGWV2\nworkshop_root=Z:\\b\n", spec),
                 "reject raw posix path");
    require_true(!tgwv2::parse_workshop_spec("schema=1\nstore_dir=\\\\srv\\share\nworkshop_root=Z:\\b\n", spec),
                 "reject unc path");
    require_true(!tgwv2::parse_workshop_spec("schema=1\nstore_dir=rel\\dir\nworkshop_root=Z:\\b\n", spec),
                 "reject relative path");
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
    test_json_reader_edge_cases();
    test_settings_store(store_dir.data());
    test_colour_look_store(store_dir.data());
    test_remains_setting_store(store_dir.data());
    test_crash_latch(store_dir.data());
    test_workshop_loader(store_dir.data(), workshop_root.data(), dummy_dll.data());
    test_per_mod_latch_clear_regression({.store_dir = store_dir.data(), .workshop_root = workshop_root.data()});
    test_enabled_dlls_strict_and_compact_regression(
        {.store_dir = store_dir.data(), .workshop_root = workshop_root.data()});
    static_cast<void>(std::puts("workshop_test: PASS"));
    return 0;
}
