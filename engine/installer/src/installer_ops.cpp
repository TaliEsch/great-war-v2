#include "installer_ops.h"

#ifdef _WIN32
#include <windows.h>
#endif

#include <algorithm>
#include <array>
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <functional>
#include <iostream>
#include <map>
#include <ranges>
#include <set>
#include <sstream>
#include <string_view>
#include <utility>
#include <vector>

#include "journal.h"
#include "sha256.h"
#include "steam_detect.h"
#include "version.h"

namespace tgwv2_inst {
namespace {

OpResult make_result(int code, std::string summary) {
    return OpResult{
        .code = code,
        .summary = std::move(summary),
    };
}

std::string normalize_rel_path(const std::filesystem::path& rel) {
    std::string s = rel.generic_string();
    while (!s.empty() && s[0] == '/') {
        s.erase(s.begin());
    }
    return s;
}

std::filesystem::path resolve_exe_dir(const char* argv0) {
#ifdef _WIN32
    std::array<char, MAX_PATH> buf{};
    const DWORD len = GetModuleFileNameA(nullptr, buf.data(), static_cast<DWORD>(buf.size()));
    if (len > 0 && len < buf.size()) {
        return std::filesystem::path(buf.data()).parent_path();
    }
#endif
    if (argv0 != nullptr && *argv0 != '\0') {
        const std::filesystem::path exe_dir = std::filesystem::path(argv0).parent_path();
        if (!exe_dir.empty()) {
            return exe_dir;
        }
    }
    return {};
}

bool load_expected_spec(const InstallerOptions& opts, const char* argv0, ExpectedFingerprint& out_exp,
                        std::string& out_err) {
    if (!opts.build_spec_path.empty()) {
        return load_expected_fingerprint_file(opts.build_spec_path, out_exp, out_err);
    }
    const std::filesystem::path payload_dir =
        opts.payload_dir.empty() ? resolve_default_payload_dir(argv0) : std::filesystem::path(opts.payload_dir);
    const std::filesystem::path exe_dir = resolve_exe_dir(argv0);
    std::vector<std::filesystem::path> candidates;
    if (!exe_dir.empty()) {
        candidates.push_back(exe_dir / kDefaultBuildSpec);
    }
    if (!payload_dir.empty()) {
        candidates.push_back(payload_dir / kDefaultBuildSpec);
        if (!payload_dir.parent_path().empty()) {
            candidates.push_back(payload_dir.parent_path() / kDefaultBuildSpec);
        }
    }
    candidates.emplace_back(kDefaultBuildSpec);

    std::error_code ec;
    for (const auto& candidate : candidates) {
        if (std::filesystem::is_regular_file(candidate, ec)) {
            return load_expected_fingerprint_file(candidate.string(), out_exp, out_err);
        }
    }
    out_err = "Missing target build settings file (" + std::string(kDefaultBuildSpec) +
              "). Pass --build-spec <path> or keep target_build.spec beside the installer.";
    return false;
}

enum class EntryPresence : uint8_t {
    kMissing,
    kSymlink,
    kDirectory,
    kRegular,
    kOther,
    kError,
};

EntryPresence classify_entry_nofollow(const std::filesystem::path& path) {
    std::error_code ec;
    const std::filesystem::file_status st = std::filesystem::symlink_status(path, ec);
    if (ec) {
        if (ec == std::errc::no_such_file_or_directory || ec == std::errc::not_a_directory) {
            return EntryPresence::kMissing;
        }
        return EntryPresence::kError;
    }
    switch (st.type()) {
    case std::filesystem::file_type::not_found:
        return EntryPresence::kMissing;
    case std::filesystem::file_type::symlink:
        return EntryPresence::kSymlink;
    case std::filesystem::file_type::directory:
        return EntryPresence::kDirectory;
    case std::filesystem::file_type::regular:
        return EntryPresence::kRegular;
    default:
        return EntryPresence::kOther;
    }
}

enum class PathSafety : uint8_t {
    kSafe,
    kSymlink,
    kAccessError,
};

constexpr const char* kWriteProbeFilename = ".tgwv2_write_probe.tmp";

PathSafety inspect_path_safety(const std::filesystem::path& game_dir, std::string_view rel_path,
                               std::string& out_bad_rel) {
    std::filesystem::path accum;
    for (const auto& part : std::filesystem::path(rel_path)) {
        accum /= part;
        const EntryPresence kind = classify_entry_nofollow(game_dir / accum);
        if (kind == EntryPresence::kSymlink) {
            out_bad_rel = normalize_rel_path(accum);
            return PathSafety::kSymlink;
        }
        if (kind == EntryPresence::kError) {
            out_bad_rel = normalize_rel_path(accum);
            return PathSafety::kAccessError;
        }
        if (kind == EntryPresence::kMissing) {
            break;
        }
    }
    return PathSafety::kSafe;
}

std::string journal_rel_path() {
    return std::string(kJournalDir) + "/" + kJournalFilename;
}

std::string journal_tmp_rel_path() {
    return journal_rel_path() + ".tmp";
}

std::string upgrade_backup_rel_path() {
    return std::string(kJournalDir) + "/" + kUpgradeBackupDir;
}

std::string workshop_spec_rel_path() {
    return std::string(kModulesDir) + "/workshop.spec";
}

bool is_safe_workshop_spec_value(std::string_view val) {
    constexpr std::size_t kMaxSpecPathLen = 500U;
    if (val.size() < 3U || val.size() >= kMaxSpecPathLen || val.find("..") != std::string_view::npos) {
        return false;
    }
    return std::ranges::all_of(val, [](char c) {
        const auto u = static_cast<unsigned char>(c);
        return u >= 0x20U && u < 0x7FU;
    });
}

std::string build_workshop_spec_content(const GameDetectionResult& det, const InstallerOptions& opts) {
    const WorkshopSpecPaths paths = resolve_workshop_spec_paths(det, opts.workshop_dir);
    if (!is_safe_workshop_spec_value(paths.store_dir) || !is_safe_workshop_spec_value(paths.workshop_root)) {
        return {};
    }
    return "schema=1\nstore_dir=" + paths.store_dir + "\nworkshop_root=" + paths.workshop_root + "\n";
}

OpResult refuse_unsafe_target(PathSafety safety, const std::string& bad_rel) {
    if (safety == PathSafety::kAccessError) {
        std::cout << "REFUSED: Cannot access target path '" << bad_rel
                  << "' inside the game folder (permission denied).\n"
                  << "  Action taken: None (no files were modified).\n";
        return make_result(exit_code::kPermissionDenied, "permission_denied:" + bad_rel);
    }
    std::cout << "REFUSED: Target path '" << bad_rel
              << "' contains a symbolic link inside the game folder. Refusing to follow symlinks.\n"
              << "  Action taken: None (no files were modified).\n";
    return make_result(exit_code::kConflictOtherMod, "conflict_symlink_path:" + bad_rel);
}

OpResult check_target_path_safe(const std::filesystem::path& game_dir, std::string_view rel_path) {
    std::string bad_rel;
    const PathSafety safety = inspect_path_safety(game_dir, rel_path, bad_rel);
    if (safety != PathSafety::kSafe) {
        return refuse_unsafe_target(safety, bad_rel);
    }
    return make_result(exit_code::kOk, "ok");
}

OpResult probe_directory_writable(const std::filesystem::path& dir) {
    const std::filesystem::path probe = dir / kWriteProbeFilename;
    const EntryPresence probe_kind = classify_entry_nofollow(probe);
    if (probe_kind == EntryPresence::kSymlink) {
        return refuse_unsafe_target(PathSafety::kSymlink, kWriteProbeFilename);
    }
    if (probe_kind == EntryPresence::kError) {
        return refuse_unsafe_target(PathSafety::kAccessError, kWriteProbeFilename);
    }
    if (probe_kind != EntryPresence::kMissing) {
        std::cout << "REFUSED: Pre-existing '" << kWriteProbeFilename
                  << "' found in game directory; refusing to overwrite or delete it.\n"
                  << "  Action taken: None (no files were modified).\n";
        return make_result(exit_code::kConflictOtherMod, "conflict_existing_write_probe");
    }
    bool write_ok = false;
    {
        std::ofstream ofs(probe, std::ios::binary | std::ios::trunc);
        if (!ofs.is_open()) {
            std::cout << "REFUSED: Cannot write to game directory (permission denied or read-only): " << dir.string()
                      << "\nIf the game is inside Program Files, right-click TGWV2-Setup.exe and "
                         "choose 'Run as administrator', or check folder permissions.\n";
            return make_result(exit_code::kPermissionDenied, "permission_denied");
        }
        ofs << "probe";
        ofs.flush();
        write_ok = ofs.good();
    }
    std::error_code ec;
    std::filesystem::remove(probe, ec);
    if (!write_ok || ec) {
        std::cout << "REFUSED: Failed completing write probe in game directory: " << dir.string() << "\n";
        return make_result(exit_code::kPermissionDenied, "permission_denied");
    }
    return make_result(exit_code::kOk, "ok");
}

bool copy_file_binary(const std::filesystem::path& src, const std::filesystem::path& dst, std::string& out_err) {
    if (classify_entry_nofollow(dst) == EntryPresence::kSymlink) {
        out_err = "refusing to write through symlink destination: " + dst.string();
        return false;
    }
    std::ifstream in(src, std::ios::binary);
    if (!in.is_open()) {
        out_err = "cannot open payload file: " + src.string();
        return false;
    }
    std::ofstream out(dst, std::ios::binary | std::ios::trunc);
    if (!out.is_open()) {
        out_err = "cannot write destination file (permission denied or read-only): " + dst.string();
        return false;
    }
    std::array<char, 65536> buf{};
    while (in) {
        in.read(buf.data(), static_cast<std::streamsize>(buf.size()));
        const std::streamsize count = in.gcount();
        if (count > 0) {
            out.write(buf.data(), count);
            if (!out.good()) {
                out_err = "error writing destination file: " + dst.string();
                return false;
            }
        }
    }
    if (in.bad()) {
        out_err = "error reading payload file: " + src.string();
        return false;
    }
    out.flush();
    if (!out.good()) {
        out_err = "error writing destination file: " + dst.string();
        return false;
    }
    return true;
}

bool is_reserved_payload_path(const std::string& rel_str) {
    const std::string low = to_lower_ascii(rel_str);
    const std::string journal_rel = to_lower_ascii(journal_rel_path());
    const std::string journal_tmp_rel = to_lower_ascii(journal_tmp_rel_path());
    const std::string backup_prefix = to_lower_ascii(upgrade_backup_rel_path());
    const std::string workshop_spec_rel = to_lower_ascii(workshop_spec_rel_path());
    const std::string probe_rel = to_lower_ascii(kWriteProbeFilename);
    return low == journal_rel || low == journal_tmp_rel || low == probe_rel || low == workshop_spec_rel ||
           low == backup_prefix || low.starts_with(backup_prefix + "/");
}

bool process_payload_entry(const std::filesystem::directory_entry& entry, const std::filesystem::path& payload_dir,
                           std::vector<std::string>& out_rel_files, std::string& out_err) {
    std::error_code ec;
    if (entry.is_symlink(ec) || ec) {
        out_err = "Symlink not allowed in payload: " + entry.path().string();
        return false;
    }
    if (!entry.is_regular_file(ec)) {
        return true;
    }
    const std::filesystem::path rel = std::filesystem::relative(entry.path(), payload_dir, ec);
    if (ec) {
        out_err = "Failed computing relative payload path: " + ec.message();
        return false;
    }
    const std::string rel_str = normalize_rel_path(rel);
    if (!is_safe_relative_path(rel_str) || is_reserved_payload_path(rel_str)) {
        out_err = "Unsafe or reserved relative path in payload: " + rel_str;
        return false;
    }
    out_rel_files.push_back(rel_str);
    return true;
}

bool scan_payload_directory(const std::filesystem::path& payload_dir, std::vector<std::string>& out_rel_files,
                            std::string& out_err) {
    std::error_code ec;
    if (!std::filesystem::is_directory(payload_dir, ec) || std::filesystem::is_symlink(payload_dir, ec)) {
        out_err = "Payload directory not found: " + payload_dir.string() +
                  "\nExtract the entire release ZIP before running TGWV2-Setup.exe.";
        return false;
    }
    for (const auto& entry : std::filesystem::recursive_directory_iterator(payload_dir, ec)) {
        if (ec) {
            out_err = "Failed scanning payload directory: " + ec.message();
            return false;
        }
        if (!process_payload_entry(entry, payload_dir, out_rel_files, out_err)) {
            return false;
        }
    }
    return true;
}

bool validate_required_payload_files(const std::filesystem::path& payload_dir,
                                     const std::vector<std::string>& rel_files, std::string& out_err) {
    const std::string mod_prefix = std::string(kModulesDir) + "/";
    const std::array<std::string, 8> required = {
        to_lower_ascii(kProxyFilename),
        to_lower_ascii(mod_prefix + "TGWV2Host.dll"),
        to_lower_ascii(mod_prefix + "TGWV2_DeepFront.dll"),
        to_lower_ascii(mod_prefix + "TGWV2_LuaBridge.dll"),
        to_lower_ascii(mod_prefix + "step2.spec"),
        to_lower_ascii(mod_prefix + "step2.maps"),
        to_lower_ascii(mod_prefix + "bridge.spec"),
        to_lower_ascii(mod_prefix + "carryover.spec"),
    };
    std::set<std::string> present;
    for (const auto& rel : rel_files) {
        present.insert(to_lower_ascii(rel));
    }
    for (const auto& req : required) {
        if (!present.contains(req)) {
            out_err = "Payload directory is incomplete (missing required file '" + req +
                      "'; requires DLLs and .spec/.maps files): " + payload_dir.string();
            return false;
        }
    }
    return true;
}

bool collect_payload_files(const std::filesystem::path& payload_dir, std::vector<std::string>& out_rel_files,
                           std::string& out_err) {
    if (!scan_payload_directory(payload_dir, out_rel_files, out_err)) {
        return false;
    }
    std::ranges::sort(out_rel_files);
    if (!validate_required_payload_files(payload_dir, out_rel_files, out_err)) {
        return false;
    }
    // Publish version.dll LAST so the proxy only activates once all modules and specs are in place.
    const std::string proxy_low = to_lower_ascii(kProxyFilename);
    std::ranges::stable_partition(out_rel_files,
                                  [&proxy_low](const std::string& rel) { return to_lower_ascii(rel) != proxy_low; });
    return true;
}

void print_workshop_status(const WorkshopModInfo& ws) {
    if (!ws.found) {
        std::cout << "Workshop mod : Not detected in Steam Workshop folder\n"
                  << "               (Subscribe to '" << kExpectedModName
                  << "' on Steam Workshop and enable it in the in-game Mod Manager.)\n";
        return;
    }
    std::cout << "Workshop mod : Found '" << ws.name << "' v" << ws.version_high << "." << ws.version_low << " at "
              << ws.mod_dir.string() << "\n";
    if (!ws.version_matches) {
        std::cout << "WARNING      : Workshop mod version v" << ws.version_high << "." << ws.version_low
                  << " does not match expected v" << kExpectedModVerHigh << "." << kExpectedModVerLow
                  << ". Update both the Workshop item and this native package.\n";
    }
}

void print_build_mismatch(const ExpectedFingerprint& exp, const FingerprintMatchResult& fp_res) {
    std::cout << "REFUSED: Unsupported game version (" << fp_res.reason << ").\n"
              << "  Expected build : " << exp.build_label << " (" << exp.process_name << ")\n"
              << "  Expected PDB   : " << exp.pdb_guid << " age=" << exp.pdb_age << "\n"
              << "  Expected size  : " << exp.file_size << " bytes (ImageSize 0x" << std::hex << exp.size_of_image
              << std::dec << ")\n";
    if (fp_res.observed.valid_pe) {
        std::cout << "  Observed PDB   : " << (fp_res.observed.has_pdb ? fp_res.observed.pdb_guid : "<none>")
                  << " age=" << fp_res.observed.pdb_age << "\n"
                  << "  Observed size  : " << fp_res.observed.file_size << " bytes (ImageSize 0x" << std::hex
                  << fp_res.observed.size_of_image << std::dec << ")\n";
    }
    std::cout << "  Explanation    : The game may have been updated, modified, or come from an "
                 "unsupported storefront build.\n"
              << "  Action taken   : None (no game files were modified).\n"
              << "  Next step      : Check the Great War V2 GitHub Releases page for an update "
                 "matching your game build.\n";
}

bool ensure_parent_dirs(const std::filesystem::path& game_dir, const std::string& rel_file,
                        std::vector<std::string>& created_dirs, std::set<std::string>& created_dir_set,
                        std::string& out_err) {
    const std::filesystem::path rel_parent = std::filesystem::path(rel_file).parent_path();
    if (rel_parent.empty()) {
        return true;
    }
    std::filesystem::path accum;
    for (const auto& part : rel_parent) {
        accum /= part;
        const std::string rel_dir = normalize_rel_path(accum);
        const std::filesystem::path full_dir = game_dir / accum;
        const EntryPresence kind = classify_entry_nofollow(full_dir);
        if (kind == EntryPresence::kSymlink) {
            out_err = "Refusing symlink component in target path: " + full_dir.string();
            return false;
        }
        if (kind == EntryPresence::kDirectory) {
            continue;
        }
        if (kind != EntryPresence::kMissing) {
            out_err = "Expected directory but found existing file: " + full_dir.string();
            return false;
        }
        std::error_code ec;
        if (!std::filesystem::create_directory(full_dir, ec)) {
            out_err = "Failed creating directory " + full_dir.string() + ": " + ec.message();
            return false;
        }
        if (created_dir_set.insert(to_lower_ascii(rel_dir)).second) {
            created_dirs.push_back(rel_dir);
        }
    }
    return true;
}

struct ExistingInstallContext {
    std::map<std::string, JournalFileEntry> owned_files;
    std::vector<std::string> preserved_created_dirs;
    std::set<std::string> preserved_dir_set;
};

OpResult verify_journal_path_safe(const std::filesystem::path& game_dir, bool& out_has_journal) {
    out_has_journal = false;
    if (OpResult safe = check_target_path_safe(game_dir, journal_rel_path()); safe.code != exit_code::kOk) {
        return safe;
    }
    out_has_journal = classify_entry_nofollow(journal_file_path(game_dir)) == EntryPresence::kRegular;
    return make_result(exit_code::kOk, "ok");
}

OpResult load_existing_install_context(const std::filesystem::path& game_dir, ExistingInstallContext& ctx) {
    bool has_journal = false;
    if (OpResult chk = verify_journal_path_safe(game_dir, has_journal); chk.code != exit_code::kOk) {
        return chk;
    }
    if (!has_journal) {
        return make_result(exit_code::kOk, "ok");
    }
    const std::filesystem::path jpath = journal_file_path(game_dir);
    InstallJournal existing;
    std::string jerr;
    if (!read_install_journal(jpath, existing, jerr)) {
        std::cout << "REFUSED: Existing V2 journal is unreadable (" << jerr << "). Refusing to overwrite.\n";
        return make_result(exit_code::kPayloadOrJournalError, jerr);
    }
    for (const auto& f : existing.created_files) {
        ctx.owned_files[to_lower_ascii(f.rel_path)] = f;
    }
    for (const auto& d : existing.created_dirs) {
        if (ctx.preserved_dir_set.insert(to_lower_ascii(d)).second) {
            ctx.preserved_created_dirs.push_back(d);
        }
    }
    return make_result(exit_code::kOk, "ok");
}

OpResult check_owned_files_unmodified(const std::filesystem::path& game_dir, const ExistingInstallContext& ctx,
                                      bool force) {
    for (const auto& [low_key, entry] : ctx.owned_files) {
        (void)low_key;
        if (OpResult safe = check_target_path_safe(game_dir, entry.rel_path); safe.code != exit_code::kOk) {
            return safe;
        }
        const std::filesystem::path dst = game_dir / entry.rel_path;
        const EntryPresence kind = classify_entry_nofollow(dst);
        if (kind == EntryPresence::kMissing) {
            continue;
        }
        if (kind != EntryPresence::kRegular) {
            std::cout << "REFUSED: Previously installed V2 path '" << entry.rel_path
                      << "' is no longer a regular file.\n";
            return make_result(exit_code::kConflictOtherMod, "conflict_nonregular_v2_file:" + entry.rel_path);
        }
        if (force) {
            continue;
        }
        std::string cur_sha;
        uint64_t cur_size = 0;
        if (!Sha256::hash_file(dst.string(), cur_sha, cur_size) || cur_sha != entry.sha256) {
            std::cout << "REFUSED: Previously installed V2 file '" << entry.rel_path
                      << "' was modified externally. Refusing to overwrite without --force.\n";
            return make_result(exit_code::kConflictOtherMod, "conflict_modified_v2_file:" + entry.rel_path);
        }
    }
    return make_result(exit_code::kOk, "ok");
}

OpResult check_install_temp_paths(const std::filesystem::path& game_dir) {
    if (OpResult safe = check_target_path_safe(game_dir, upgrade_backup_rel_path()); safe.code != exit_code::kOk) {
        return safe;
    }
    const std::string jtmp_rel = journal_tmp_rel_path();
    if (OpResult safe = check_target_path_safe(game_dir, jtmp_rel); safe.code != exit_code::kOk) {
        return safe;
    }
    if (classify_entry_nofollow(game_dir / jtmp_rel) != EntryPresence::kMissing) {
        std::cout << "REFUSED: Pre-existing temporary journal path '" << jtmp_rel
                  << "' found in game folder; refusing to overwrite or delete it.\n"
                  << "  Action taken: None (no files were modified).\n";
        return make_result(exit_code::kConflictOtherMod, "conflict_existing_journal_tmp");
    }
    return make_result(exit_code::kOk, "ok");
}

OpResult check_install_conflicts(const std::filesystem::path& game_dir, const std::vector<std::string>& payload_files,
                                 bool force, ExistingInstallContext& ctx) {
    OpResult load_res = load_existing_install_context(game_dir, ctx);
    if (load_res.code != exit_code::kOk) {
        return load_res;
    }

    if (OpResult tmp_res = check_install_temp_paths(game_dir); tmp_res.code != exit_code::kOk) {
        return tmp_res;
    }

    for (const auto& rel : payload_files) {
        if (OpResult safe = check_target_path_safe(game_dir, rel); safe.code != exit_code::kOk) {
            return safe;
        }
        const std::filesystem::path dst = game_dir / rel;
        const EntryPresence kind = classify_entry_nofollow(dst);
        if (kind == EntryPresence::kMissing) {
            continue;
        }
        if (!ctx.owned_files.contains(to_lower_ascii(rel))) {
            std::cout << "REFUSED: Existing file '" << rel
                      << "' already exists in the game folder and was NOT installed by Great War "
                         "V2 (possibly from another mod).\n"
                      << "  Action taken: None (no files were modified).\n"
                      << "  Next step   : Remove the conflicting mod before installing V2.\n";
            return make_result(exit_code::kConflictOtherMod, "conflict_existing_file:" + rel);
        }
        if (kind != EntryPresence::kRegular) {
            std::cout << "REFUSED: Target path '" << rel << "' is not a regular file.\n";
            return make_result(exit_code::kConflictOtherMod, "conflict_nonregular_file:" + rel);
        }
    }
    return check_owned_files_unmodified(game_dir, ctx, force);
}

struct CopyPlan {
    std::filesystem::path game_dir;
    std::filesystem::path payload_dir;
    std::vector<std::string> payload_files;
    std::string workshop_spec_content;
    ExpectedFingerprint expected;
    std::string game_exe_sha256;
};

struct UpgradeBackup {
    std::filesystem::path backup_dir;
    std::vector<std::string> backed_up_files;
    std::set<std::string> backed_up_set;
    std::vector<std::string> obsolete_files;
};

struct CopyState {
    std::vector<std::string> newly_created_files;
    std::vector<std::string> created_dirs;
    std::set<std::string> created_dir_set;
    std::vector<std::string> rollback_dirs;
    InstallJournal journal;
};

bool ensure_tracked_dirs(const std::filesystem::path& game_dir, const std::string& rel, CopyState& state,
                         std::string& out_err) {
    const std::size_t before = state.created_dirs.size();
    if (!ensure_parent_dirs(game_dir, rel, state.created_dirs, state.created_dir_set, out_err)) {
        return false;
    }
    for (std::size_t i = before; i < state.created_dirs.size(); ++i) {
        state.rollback_dirs.push_back(state.created_dirs[i]);
    }
    return true;
}

bool backup_single_owned_file(const std::filesystem::path& game_dir, const std::string& rel_path, UpgradeBackup& backup,
                              std::string& out_err) {
    std::string bad_rel;
    const PathSafety safety = inspect_path_safety(game_dir, rel_path, bad_rel);
    if (safety != PathSafety::kSafe) {
        out_err = (safety == PathSafety::kAccessError ? "permission denied accessing path during upgrade backup: "
                                                      : "refusing symlink component during upgrade backup: ") +
                  bad_rel;
        return false;
    }
    const std::filesystem::path src = game_dir / rel_path;
    if (classify_entry_nofollow(src) != EntryPresence::kRegular) {
        return true;
    }
    std::error_code ec;
    const std::filesystem::path bak = backup.backup_dir / rel_path;
    std::filesystem::create_directories(bak.parent_path(), ec);
    if (ec || !copy_file_binary(src, bak, out_err)) {
        return false;
    }
    backup.backed_up_files.push_back(rel_path);
    backup.backed_up_set.insert(to_lower_ascii(rel_path));
    return true;
}

bool prepare_upgrade_backup(const CopyPlan& plan, const ExistingInstallContext& ctx, UpgradeBackup& backup,
                            std::string& out_err) {
    if (ctx.owned_files.empty()) {
        return true;
    }
    std::set<std::string> new_files;
    for (const auto& rel : plan.payload_files) {
        new_files.insert(to_lower_ascii(rel));
    }
    if (!plan.workshop_spec_content.empty()) {
        new_files.insert(to_lower_ascii(workshop_spec_rel_path()));
    }
    backup.backup_dir = plan.game_dir / kJournalDir / kUpgradeBackupDir;
    std::error_code ec;
    std::filesystem::remove_all(backup.backup_dir, ec);
    std::filesystem::create_directories(backup.backup_dir, ec);
    if (ec) {
        out_err = "failed creating upgrade backup directory: " + ec.message();
        return false;
    }
    for (const auto& [low_key, entry] : ctx.owned_files) {
        if (!new_files.contains(low_key)) {
            backup.obsolete_files.push_back(entry.rel_path);
        }
        if (!backup_single_owned_file(plan.game_dir, entry.rel_path, backup, out_err)) {
            std::filesystem::remove_all(backup.backup_dir, ec);
            return false;
        }
    }
    // Deactivate old proxy FIRST during in-place upgrade before mutating modules.
    const std::string proxy_low = to_lower_ascii(kProxyFilename);
    const std::filesystem::path proxy_path = plan.game_dir / kProxyFilename;
    if (ctx.owned_files.contains(proxy_low) && classify_entry_nofollow(proxy_path) == EntryPresence::kRegular &&
        !std::filesystem::remove(proxy_path, ec)) {
        std::filesystem::remove_all(backup.backup_dir, ec);
        out_err = "failed deactivating existing " + std::string(kProxyFilename) + ": " + ec.message();
        return false;
    }
    return true;
}

void prune_rollback_dirs(const std::filesystem::path& game_dir, const std::vector<std::string>& rollback_dirs) {
    std::error_code ec;
    for (const auto& created_dir : std::views::reverse(rollback_dirs)) {
        const std::filesystem::path dir = game_dir / created_dir;
        if (classify_entry_nofollow(dir) == EntryPresence::kDirectory && std::filesystem::is_empty(dir, ec)) {
            std::filesystem::remove(dir, ec);
        }
    }
}

void rollback_install(const std::filesystem::path& game_dir, const CopyState& state, const UpgradeBackup& backup) {
    std::error_code ec;
    // Deactivate proxy first before reverting payload files.
    std::filesystem::remove(game_dir / kProxyFilename, ec);
    for (const auto& rel : std::views::reverse(state.newly_created_files)) {
        std::filesystem::remove(game_dir / rel, ec);
    }
    if (!backup.backup_dir.empty()) {
        std::vector<std::string> ordered = backup.backed_up_files;
        const std::string proxy_low = to_lower_ascii(kProxyFilename);
        std::ranges::stable_partition(
            ordered, [&proxy_low](const std::string& rel) { return to_lower_ascii(rel) != proxy_low; });
        for (const auto& rel : ordered) {
            const std::filesystem::path dst = game_dir / rel;
            std::filesystem::create_directories(dst.parent_path(), ec);
            std::string ignored;
            (void)copy_file_binary(backup.backup_dir / rel, dst, ignored);
        }
        std::filesystem::remove_all(backup.backup_dir, ec);
    }
    prune_rollback_dirs(game_dir, state.rollback_dirs);
}

void prune_empty_tracked_dirs(const std::filesystem::path& game_dir, std::vector<std::string>& created_dirs) {
    std::vector<std::size_t> order(created_dirs.size());
    for (std::size_t idx = 0; idx < order.size(); ++idx) {
        order[idx] = idx;
    }
    std::ranges::sort(order, [&created_dirs](std::size_t a, std::size_t b) {
        return created_dirs[a].size() > created_dirs[b].size();
    });
    const std::string journal_low = to_lower_ascii(kJournalDir);
    std::set<std::size_t> pruned;
    std::error_code ec;
    for (const std::size_t idx : order) {
        if (to_lower_ascii(created_dirs[idx]) == journal_low) {
            continue;
        }
        const std::filesystem::path full_dir = game_dir / created_dirs[idx];
        if (classify_entry_nofollow(full_dir) == EntryPresence::kDirectory && std::filesystem::is_empty(full_dir, ec) &&
            std::filesystem::remove(full_dir, ec)) {
            pruned.insert(idx);
        }
    }
    if (pruned.empty()) {
        return;
    }
    std::vector<std::string> kept;
    for (std::size_t idx = 0; idx < created_dirs.size(); ++idx) {
        if (!pruned.contains(idx)) {
            kept.push_back(std::move(created_dirs[idx]));
        }
    }
    created_dirs = std::move(kept);
}

bool remove_obsolete_and_prune_dirs(const std::filesystem::path& game_dir, const UpgradeBackup& backup,
                                    std::vector<std::string>& created_dirs, std::string& out_err) {
    std::error_code ec;
    for (const auto& rel : backup.obsolete_files) {
        std::string bad_rel;
        const PathSafety safety = inspect_path_safety(game_dir, rel, bad_rel);
        if (safety != PathSafety::kSafe) {
            out_err = (safety == PathSafety::kAccessError ? "permission denied removing obsolete V2 file "
                                                          : "refusing symlink component removing obsolete V2 file ") +
                      bad_rel;
            return false;
        }
        const std::filesystem::path full = game_dir / rel;
        if (classify_entry_nofollow(full) == EntryPresence::kRegular && !std::filesystem::remove(full, ec)) {
            out_err = "failed removing obsolete V2 file " + rel + ": " + ec.message();
            return false;
        }
    }
    prune_empty_tracked_dirs(game_dir, created_dirs);
    return true;
}

OpResult install_single_payload_file(const CopyPlan& plan, const std::string& rel, const UpgradeBackup& backup,
                                     CopyState& state) {
    std::string dir_err;
    if (!ensure_tracked_dirs(plan.game_dir, rel, state, dir_err)) {
        std::cout << "ERROR: " << dir_err << "\n";
        return make_result(exit_code::kPermissionDenied, dir_err);
    }

    const std::filesystem::path src = plan.payload_dir / rel;
    const std::filesystem::path dst = plan.game_dir / rel;
    if (!backup.backed_up_set.contains(to_lower_ascii(rel))) {
        state.newly_created_files.push_back(rel);
    }

    std::string copy_err;
    if (!copy_file_binary(src, dst, copy_err)) {
        std::cout << "ERROR: " << copy_err << "\n";
        return make_result(exit_code::kPermissionDenied, copy_err);
    }

    JournalFileEntry entry;
    entry.rel_path = rel;
    if (!Sha256::hash_file(dst.string(), entry.sha256, entry.size)) {
        std::cout << "ERROR: Failed verifying SHA-256 of installed file: " << rel << "\n";
        return make_result(exit_code::kPayloadOrJournalError, "hash_failed");
    }
    state.journal.created_files.push_back(std::move(entry));
    return make_result(exit_code::kOk, "ok");
}

OpResult install_generated_file(const std::filesystem::path& game_dir, const std::string& rel, std::string_view content,
                                const UpgradeBackup& backup, CopyState& state) {
    std::string dir_err;
    if (!ensure_tracked_dirs(game_dir, rel, state, dir_err)) {
        std::cout << "ERROR: " << dir_err << "\n";
        return make_result(exit_code::kPermissionDenied, dir_err);
    }

    const std::filesystem::path dst = game_dir / rel;
    if (classify_entry_nofollow(dst) == EntryPresence::kSymlink) {
        std::cout << "ERROR: refusing to write through symlink destination: " << dst.string() << "\n";
        return make_result(exit_code::kConflictOtherMod, "conflict_symlink_path:" + rel);
    }
    if (!backup.backed_up_set.contains(to_lower_ascii(rel))) {
        state.newly_created_files.push_back(rel);
    }
    {
        std::ofstream out(dst, std::ios::binary | std::ios::trunc);
        if (!out.is_open()) {
            std::cout << "ERROR: cannot write generated file: " << dst.string() << "\n";
            return make_result(exit_code::kPermissionDenied, "write_generated_failed");
        }
        out.write(content.data(), static_cast<std::streamsize>(content.size()));
        out.flush();
        if (!out.good()) {
            std::cout << "ERROR: error writing generated file: " << dst.string() << "\n";
            return make_result(exit_code::kPermissionDenied, "write_generated_failed");
        }
    }

    JournalFileEntry entry;
    entry.rel_path = rel;
    if (!Sha256::hash_file(dst.string(), entry.sha256, entry.size)) {
        std::cout << "ERROR: Failed verifying SHA-256 of generated file: " << rel << "\n";
        return make_result(exit_code::kPayloadOrJournalError, "hash_failed");
    }
    state.journal.created_files.push_back(std::move(entry));
    return make_result(exit_code::kOk, "ok");
}

OpResult install_planned_files(const CopyPlan& plan, const UpgradeBackup& backup, CopyState& state) {
    if (!plan.workshop_spec_content.empty()) {
        OpResult spec_step =
            install_generated_file(plan.game_dir, workshop_spec_rel_path(), plan.workshop_spec_content, backup, state);
        if (spec_step.code != exit_code::kOk) {
            return spec_step;
        }
    }
    for (const auto& rel : plan.payload_files) {
        OpResult step = install_single_payload_file(plan, rel, backup, state);
        if (step.code != exit_code::kOk) {
            return step;
        }
    }
    return make_result(exit_code::kOk, "ok");
}

OpResult copy_payload_and_journal(const CopyPlan& plan, ExistingInstallContext& ctx, std::size_t& out_file_count) {
    CopyState state;
    state.created_dirs = std::move(ctx.preserved_created_dirs);
    state.created_dir_set = std::move(ctx.preserved_dir_set);
    state.journal.schema_version = 1;
    state.journal.installer_version = kInstVerString;
    state.journal.target_build = plan.expected.build_label;
    state.journal.game_exe_sha256 = plan.game_exe_sha256;

    std::string dir_err;
    if (!ensure_tracked_dirs(plan.game_dir, std::string(kJournalDir) + "/placeholder", state, dir_err)) {
        std::cout << "ERROR: " << dir_err << "\n";
        return make_result(exit_code::kPermissionDenied, dir_err);
    }

    UpgradeBackup backup;
    std::string backup_err;
    if (!prepare_upgrade_backup(plan, ctx, backup, backup_err)) {
        prune_rollback_dirs(plan.game_dir, state.rollback_dirs);
        std::cout << "ERROR: " << backup_err << "\n";
        return make_result(exit_code::kPermissionDenied, backup_err);
    }

    if (OpResult step = install_planned_files(plan, backup, state); step.code != exit_code::kOk) {
        rollback_install(plan.game_dir, state, backup);
        return step;
    }

    std::string obs_err;
    if (!remove_obsolete_and_prune_dirs(plan.game_dir, backup, state.created_dirs, obs_err)) {
        rollback_install(plan.game_dir, state, backup);
        std::cout << "ERROR: " << obs_err << "\n";
        return make_result(exit_code::kPermissionDenied, obs_err);
    }

    state.journal.created_dirs = std::move(state.created_dirs);
    std::string jwrite_err;
    if (!write_install_journal(journal_file_path(plan.game_dir), state.journal, jwrite_err)) {
        rollback_install(plan.game_dir, state, backup);
        std::cout << "ERROR: " << jwrite_err << "\n";
        return make_result(exit_code::kPermissionDenied, jwrite_err);
    }

    if (!backup.backup_dir.empty()) {
        std::error_code ec;
        std::filesystem::remove_all(backup.backup_dir, ec);
    }
    out_file_count = state.journal.created_files.size();
    return make_result(exit_code::kOk, "installed");
}

OpResult inspect_journaled_file_nofollow(const std::filesystem::path& game_dir, std::string_view rel_path,
                                         EntryPresence& out_kind) {
    out_kind = EntryPresence::kMissing;
    if (OpResult safe = check_target_path_safe(game_dir, rel_path); safe.code != exit_code::kOk) {
        return safe;
    }
    out_kind = classify_entry_nofollow(game_dir / rel_path);
    return make_result(exit_code::kOk, "ok");
}

OpResult require_missing_or_regular_file(const std::filesystem::path& game_dir, std::string_view rel_path,
                                         bool& out_exists) {
    out_exists = false;
    EntryPresence kind = EntryPresence::kMissing;
    if (OpResult chk = inspect_journaled_file_nofollow(game_dir, rel_path, kind); chk.code != exit_code::kOk) {
        return chk;
    }
    if (kind == EntryPresence::kMissing) {
        return make_result(exit_code::kOk, "ok");
    }
    if (kind != EntryPresence::kRegular) {
        std::cout << "REFUSED: Installed path '" << rel_path << "' is not a regular file.\n";
        return make_result(exit_code::kConflictOtherMod, "conflict_nonregular_file:" + std::string(rel_path));
    }
    out_exists = true;
    return make_result(exit_code::kOk, "ok");
}

OpResult report_journal_status(const std::filesystem::path& game_dir, const FingerprintMatchResult& fp) {
    const std::filesystem::path jpath = journal_file_path(game_dir);
    InstallJournal journal;
    std::string jerr;
    if (!read_install_journal(jpath, journal, jerr)) {
        std::cout << "V2 status    : CORRUPT JOURNAL (" << jerr << ")\n";
        return make_result(exit_code::kPayloadOrJournalError, jerr);
    }

    std::size_t missing = 0;
    std::size_t modified = 0;
    for (const auto& f : journal.created_files) {
        EntryPresence kind = EntryPresence::kMissing;
        if (OpResult chk = inspect_journaled_file_nofollow(game_dir, f.rel_path, kind); chk.code != exit_code::kOk) {
            return chk;
        }
        std::string cur_sha;
        uint64_t cur_size = 0;
        if (kind == EntryPresence::kMissing) {
            ++missing;
        } else if (kind != EntryPresence::kRegular ||
                   !Sha256::hash_file((game_dir / f.rel_path).string(), cur_sha, cur_size) || cur_sha != f.sha256) {
            ++modified;
        }
    }

    if (missing > 0 || modified > 0) {
        std::cout << "V2 status    : PARTIAL OR MODIFIED (" << missing << " missing, " << modified
                  << " modified out of " << journal.created_files.size() << " journaled files)\n";
        return make_result(exit_code::kPayloadOrJournalError, "installed_tampered");
    }
    if (!fp.matched) {
        std::cout << "V2 status    : INSTALLED (v" << journal.installer_version
                  << ") — GAME UPDATED / BUILD MISMATCH. Native host will stay dormant.\n"
                  << "               Run 'uninstall' to remove cleanly.\n";
        return make_result(exit_code::kBuildMismatch, "installed_game_updated");
    }
    std::cout << "V2 status    : INSTALLED AND HEALTHY (v" << journal.installer_version << ", "
              << journal.created_files.size() << " files verified)\n";
    return make_result(exit_code::kOk, "installed_healthy");
}

OpResult verify_uninstall_integrity(const std::filesystem::path& game_dir, const InstallJournal& journal, bool force) {
    for (const auto& f : journal.created_files) {
        bool exists = false;
        if (OpResult chk = require_missing_or_regular_file(game_dir, f.rel_path, exists); chk.code != exit_code::kOk) {
            return chk;
        }
        if (!exists || force) {
            continue;
        }
        std::string cur_sha;
        uint64_t cur_size = 0;
        if (!Sha256::hash_file((game_dir / f.rel_path).string(), cur_sha, cur_size) || cur_sha != f.sha256) {
            std::cout << "REFUSED: Installed file '" << f.rel_path
                      << "' was modified externally (SHA-256 mismatch). Pass --force to remove anyway.\n";
            return make_result(exit_code::kConflictOtherMod, "external_modification:" + f.rel_path);
        }
    }
    return make_result(exit_code::kOk, "ok");
}

OpResult remove_single_journaled_file(const std::filesystem::path& game_dir, std::string_view rel_path,
                                      std::size_t& out_removed) {
    bool exists = false;
    if (OpResult chk = require_missing_or_regular_file(game_dir, rel_path, exists); chk.code != exit_code::kOk) {
        return chk;
    }
    if (!exists) {
        return make_result(exit_code::kOk, "ok");
    }
    const std::filesystem::path full = game_dir / rel_path;
    std::error_code ec;
    if (!std::filesystem::remove(full, ec)) {
        std::cout << "ERROR: Failed removing " << full.string() << ": " << ec.message() << "\n";
        return make_result(exit_code::kPermissionDenied, "remove_failed");
    }
    ++out_removed;
    return make_result(exit_code::kOk, "ok");
}

OpResult remove_journaled_dirs(const std::filesystem::path& game_dir, const std::vector<std::string>& created_dirs) {
    std::vector<std::pair<std::size_t, std::size_t>> dir_order;
    dir_order.reserve(created_dirs.size());
    for (std::size_t idx = 0; idx < created_dirs.size(); ++idx) {
        dir_order.emplace_back(created_dirs[idx].size(), idx);
    }
    std::ranges::sort(dir_order, std::greater<>{});
    std::error_code ec;
    for (const auto& [len, idx] : dir_order) {
        (void)len;
        if (OpResult safe = check_target_path_safe(game_dir, created_dirs[idx]); safe.code != exit_code::kOk) {
            return safe;
        }
        const std::filesystem::path full_dir = game_dir / created_dirs[idx];
        if (classify_entry_nofollow(full_dir) == EntryPresence::kDirectory && std::filesystem::is_empty(full_dir, ec)) {
            std::filesystem::remove(full_dir, ec);
        }
    }
    return make_result(exit_code::kOk, "ok");
}

OpResult remove_journaled_artifacts(const std::filesystem::path& game_dir, const InstallJournal& journal,
                                    std::size_t& out_removed) {
    // Withdraw in reverse order so version.dll (installed last) is removed FIRST.
    out_removed = 0;
    for (const auto& item : std::views::reverse(journal.created_files)) {
        if (OpResult rm = remove_single_journaled_file(game_dir, item.rel_path, out_removed);
            rm.code != exit_code::kOk) {
            return rm;
        }
    }

    if (OpResult safe = check_target_path_safe(game_dir, journal_rel_path()); safe.code != exit_code::kOk) {
        return safe;
    }
    const std::filesystem::path jpath = journal_file_path(game_dir);
    std::error_code ec;
    if (classify_entry_nofollow(jpath) != EntryPresence::kRegular || !std::filesystem::remove(jpath, ec)) {
        std::cout << "ERROR: Failed removing journal " << jpath.string() << ": " << ec.message() << "\n";
        return make_result(exit_code::kPermissionDenied, "journal_remove_failed");
    }
    return remove_journaled_dirs(game_dir, journal.created_dirs);
}

OpResult report_uninstalled_status(const std::filesystem::path& game_dir, const FingerprintMatchResult& fp) {
    if (classify_entry_nofollow(game_dir / kProxyFilename) != EntryPresence::kMissing) {
        std::cout << "V2 status    : CONFLICT — found existing " << kProxyFilename
                  << " without a Great War V2 install journal (likely another mod).\n";
        return make_result(exit_code::kConflictOtherMod, "conflict_other_mod");
    }
    std::cout << "V2 status    : NOT INSTALLED (clean stock game folder)\n";
    return make_result(fp.matched ? exit_code::kOk : exit_code::kBuildMismatch,
                       fp.matched ? "not_installed_ready" : "not_installed_build_mismatch");
}

OpResult resolve_single_game_dir(const InstallerOptions& opts, const std::string& target_exe, bool status_format,
                                 GameDetectionResult& out_det) {
    const DetectOptions det_opts{
        .explicit_game_dir = opts.game_dir,
        .explicit_steam_root = opts.steam_root,
        .target_exe = target_exe,
    };
    out_det = detect_game_directory(det_opts);
    if (out_det.status == DetectStatus::kFoundSingle) {
        return make_result(exit_code::kOk, "ok");
    }
    if (status_format) {
        std::cout << "Game folder  : NOT RESOLVED (" << out_det.detail << ")\n";
        for (const auto& c : out_det.candidates) {
            std::cout << "  Candidate  : " << c.string() << "\n";
        }
    } else {
        std::cout << "REFUSED: " << out_det.detail << "\n";
        for (const auto& c : out_det.candidates) {
            std::cout << "  Found: " << c.string() << "\n";
        }
    }
    return make_result(exit_code::kGameNotFoundOrAmbiguous, out_det.detail);
}

OpResult load_spec_and_detect(const InstallerOptions& opts, const char* argv0, bool status_format,
                              ExpectedFingerprint& out_exp, GameDetectionResult& out_det) {
    std::string spec_err;
    if (!load_expected_spec(opts, argv0, out_exp, spec_err)) {
        std::cout << "ERROR: " << spec_err << "\n";
        return make_result(exit_code::kUsageOrError, spec_err);
    }
    return resolve_single_game_dir(opts, out_exp.process_name, status_format, out_det);
}

} // namespace

std::filesystem::path resolve_default_payload_dir(const char* argv0) {
    const std::filesystem::path exe_dir = resolve_exe_dir(argv0);
    if (!exe_dir.empty()) {
        const std::filesystem::path sibling = exe_dir / "payload";
        std::error_code ec;
        if (std::filesystem::is_directory(sibling, ec)) {
            return sibling;
        }
    }
    return {"payload"};
}

OpResult run_status(const InstallerOptions& opts, const char* argv0) {
    ExpectedFingerprint expected;
    GameDetectionResult det;
    if (OpResult prep = load_spec_and_detect(opts, argv0, true, expected, det); prep.code != exit_code::kOk) {
        return prep;
    }

    std::cout << "Game folder  : " << det.game_dir.string() << " (" << det.detail << ")\n";
    const FingerprintMatchResult fp =
        verify_target_executable((det.game_dir / expected.process_name).string(), expected);
    if (fp.matched) {
        std::cout << "Game build   : MATCH (build " << expected.build_label << ", PDB " << fp.observed.pdb_guid
                  << ")\n";
    } else {
        std::cout << "Game build   : MISMATCH (" << fp.reason << ")\n";
    }
    print_workshop_status(detect_workshop_mod(det.steam_libraries, opts.workshop_dir));

    bool has_journal = false;
    if (OpResult chk = verify_journal_path_safe(det.game_dir, has_journal); chk.code != exit_code::kOk) {
        return chk;
    }
    if (!has_journal) {
        return report_uninstalled_status(det.game_dir, fp);
    }
    return report_journal_status(det.game_dir, fp);
}

OpResult run_install(const InstallerOptions& opts, const char* argv0) {
    ExpectedFingerprint expected;
    GameDetectionResult det;
    if (OpResult prep = load_spec_and_detect(opts, argv0, false, expected, det); prep.code != exit_code::kOk) {
        return prep;
    }

    const FingerprintMatchResult fp =
        verify_target_executable((det.game_dir / expected.process_name).string(), expected);
    if (!fp.matched) {
        print_build_mismatch(expected, fp);
        return make_result(exit_code::kBuildMismatch, fp.reason);
    }

    const std::filesystem::path payload_dir =
        opts.payload_dir.empty() ? resolve_default_payload_dir(argv0) : std::filesystem::path(opts.payload_dir);
    std::vector<std::string> payload_files;
    std::string payload_err;
    if (!collect_payload_files(payload_dir, payload_files, payload_err)) {
        std::cout << "ERROR: " << payload_err << "\n";
        return make_result(exit_code::kPayloadOrJournalError, payload_err);
    }

    const std::string workshop_spec = build_workshop_spec_content(det, opts);
    std::vector<std::string> conflict_targets = payload_files;
    if (!workshop_spec.empty()) {
        conflict_targets.push_back(workshop_spec_rel_path());
    }

    ExistingInstallContext ctx;
    OpResult conflict = check_install_conflicts(det.game_dir, conflict_targets, opts.force, ctx);
    if (conflict.code != exit_code::kOk) {
        return conflict;
    }

    if (OpResult probe_res = probe_directory_writable(det.game_dir); probe_res.code != exit_code::kOk) {
        return probe_res;
    }

    const CopyPlan plan{
        .game_dir = det.game_dir,
        .payload_dir = payload_dir,
        .payload_files = std::move(payload_files),
        .workshop_spec_content = workshop_spec,
        .expected = expected,
        .game_exe_sha256 = fp.observed.sha256,
    };
    std::size_t file_count = 0;
    OpResult copy_res = copy_payload_and_journal(plan, ctx, file_count);
    if (copy_res.code != exit_code::kOk) {
        return copy_res;
    }

    std::cout << "INSTALLED: Great War V2 native component v" << kInstVerString << " (build " << expected.build_label
              << ")\n"
              << "  Game folder : " << det.game_dir.string() << "\n"
              << "  Files added : " << file_count << " (+ install journal)\n";
    print_workshop_status(detect_workshop_mod(det.steam_libraries, opts.workshop_dir));
    return make_result(exit_code::kOk, "installed");
}

OpResult run_uninstall(const InstallerOptions& opts, const char* argv0) {
    ExpectedFingerprint expected;
    std::string spec_err;
    const std::string target_exe = load_expected_spec(opts, argv0, expected, spec_err) ? expected.process_name : "";
    GameDetectionResult det;
    if (OpResult prep = resolve_single_game_dir(opts, target_exe, false, det); prep.code != exit_code::kOk) {
        return prep;
    }

    bool has_journal = false;
    if (OpResult chk = verify_journal_path_safe(det.game_dir, has_journal); chk.code != exit_code::kOk) {
        return chk;
    }
    if (!has_journal) {
        if (classify_entry_nofollow(det.game_dir / kProxyFilename) != EntryPresence::kMissing) {
            std::cout << "REFUSED: Found " << kProxyFilename
                      << " but no Great War V2 install journal. Refusing to delete a file that "
                         "may belong to another mod.\n";
            return make_result(exit_code::kConflictOtherMod, "refused_unknown_proxy");
        }
        std::cout << "ALREADY CLEAN: Great War V2 is not installed in " << det.game_dir.string() << "\n";
        return make_result(exit_code::kOk, "already_clean");
    }
    const std::filesystem::path jpath = journal_file_path(det.game_dir);

    InstallJournal journal;
    std::string jerr;
    if (!read_install_journal(jpath, journal, jerr)) {
        std::cout << "ERROR: Cannot read V2 install journal (" << jerr << ").\n";
        return make_result(exit_code::kPayloadOrJournalError, jerr);
    }

    if (OpResult probe_res = probe_directory_writable(det.game_dir); probe_res.code != exit_code::kOk) {
        return probe_res;
    }

    OpResult integrity = verify_uninstall_integrity(det.game_dir, journal, opts.force);
    if (integrity.code != exit_code::kOk) {
        return integrity;
    }

    std::size_t removed_files = 0;
    OpResult rm_res = remove_journaled_artifacts(det.game_dir, journal, removed_files);
    if (rm_res.code != exit_code::kOk) {
        return rm_res;
    }

    std::cout << "UNINSTALLED: Removed " << removed_files << " V2 file(s) and install journal from "
              << det.game_dir.string() << "\n"
              << "  Your game folder is restored to stock.\n";
    return make_result(exit_code::kOk, "uninstalled");
}

} // namespace tgwv2_inst
