#include "steam_detect.h"

#ifdef _WIN32
#include <windows.h>
#endif

#include <algorithm>
#include <array>
#include <cctype>
#include <cstdlib>
#include <fstream>
#include <set>
#include <sstream>
#include <string_view>
#include <utility>

#include "version.h"

namespace tgwv2_inst {
namespace {

bool is_all_digits(const std::string& s) {
    return !s.empty() && std::ranges::all_of(s, [](unsigned char c) { return std::isdigit(c) != 0; });
}

std::string read_vdf_quoted_value(const std::string& line, std::size_t& idx) {
    ++idx;
    std::string tok;
    while (idx < line.size() && line[idx] != '"') {
        if (line[idx] == '\\' && idx + 1 < line.size() && (line[idx + 1] == '\\' || line[idx + 1] == '"')) {
            tok.push_back(line[idx + 1]);
            idx += 2;
            continue;
        }
        tok.push_back(line[idx]);
        ++idx;
    }
    if (idx < line.size() && line[idx] == '"') {
        ++idx;
    }
    return tok;
}

/* Extract quoted VDF tokens from a single line, unescaping \\ and \". */
std::vector<std::string> extract_vdf_quoted_tokens(const std::string& line) {
    std::vector<std::string> tokens;
    std::size_t idx = 0;
    while (idx < line.size()) {
        if (line[idx] == '/' && idx + 1 < line.size() && line[idx + 1] == '/') {
            break;
        }
        if (line[idx] != '"') {
            ++idx;
            continue;
        }
        tokens.push_back(read_vdf_quoted_value(line, idx));
    }
    return tokens;
}

std::string canonical_key(const std::filesystem::path& p) {
    std::error_code ec;
    const std::filesystem::path canon = std::filesystem::weakly_canonical(p, ec);
    std::string s = (ec ? p.lexically_normal() : canon).string();
    std::ranges::replace(s, '\\', '/');
#ifdef _WIN32
    s = to_lower_ascii(std::move(s));
#endif
    while (s.size() > 1 && s.back() == '/') {
        s.pop_back();
    }
    return s;
}

void add_unique_path(std::vector<std::filesystem::path>& vec, std::set<std::string>& seen,
                     const std::filesystem::path& p) {
    if (p.empty()) {
        return;
    }
    const std::string key = canonical_key(p);
    if (seen.insert(key).second) {
        vec.push_back(p);
    }
}

std::string read_env_var(const char* name) {
#ifdef _WIN32
    std::array<char, 4096> buf{};
    const DWORD len = GetEnvironmentVariableA(name, buf.data(), static_cast<DWORD>(buf.size()));
    if (len == 0 || len >= buf.size()) {
        return {};
    }
    return {buf.data(), len};
#else
    const char* val = std::getenv(name);
    return val != nullptr ? std::string(val) : std::string{};
#endif
}

#ifdef _WIN32
struct RegQuery {
    HKEY root = nullptr;
    const char* subkey = nullptr;
    const char* value_name = nullptr;
};

std::string read_reg_string(const RegQuery& query) {
    HKEY key = nullptr;
    if (RegOpenKeyExA(query.root, query.subkey, 0, KEY_READ, &key) != ERROR_SUCCESS) {
        return {};
    }
    DWORD type = 0;
    DWORD size = 0;
    std::string out;
    if (RegQueryValueExA(key, query.value_name, nullptr, &type, nullptr, &size) == ERROR_SUCCESS &&
        (type == REG_SZ || type == REG_EXPAND_SZ) && size > 1 && size <= 4096) {
        std::string buf(size, '\0');
        if (RegQueryValueExA(key, query.value_name, nullptr, &type, reinterpret_cast<LPBYTE>(buf.data()), &size) ==
            ERROR_SUCCESS) {
            while (!buf.empty() && buf.back() == '\0') {
                buf.pop_back();
            }
            out = std::move(buf);
        }
    }
    RegCloseKey(key);
    return out;
}
#endif

std::string extract_xml_tag(const std::string& content, const char* tag) {
    const std::string open = std::string("<") + tag + ">";
    const std::string close = std::string("</") + tag + ">";
    const std::size_t start = content.find(open);
    if (start == std::string::npos) {
        return {};
    }
    const std::size_t val_start = start + open.size();
    const std::size_t end = content.find(close, val_start);
    if (end == std::string::npos) {
        return {};
    }
    return trim_ascii(content.substr(val_start, end - val_start));
}

bool try_parse_mod_xml(const std::filesystem::path& mod_dir, WorkshopModInfo& out_info) {
    const std::filesystem::path xml_path = mod_dir / "TheGreatWar_Mod.xml";
    std::error_code ec;
    if (!std::filesystem::is_regular_file(xml_path, ec)) {
        return false;
    }
    const std::ifstream in(xml_path);
    if (!in.is_open()) {
        return false;
    }
    std::ostringstream ss;
    ss << in.rdbuf();
    const std::string content = ss.str();
    const std::string name = extract_xml_tag(content, "Name");
    if (to_lower_ascii(name) != to_lower_ascii(kExpectedModName)) {
        return false;
    }
    out_info.found = true;
    out_info.mod_dir = mod_dir;
    out_info.name = name;
    const std::string hi_str = extract_xml_tag(content, "VersionHigh");
    const std::string lo_str = extract_xml_tag(content, "VersionLow");
    if (is_all_digits(hi_str) && is_all_digits(lo_str)) {
        char* hi_end = nullptr;
        char* lo_end = nullptr;
        const long hi_val = std::strtol(hi_str.c_str(), &hi_end, 10);
        const long lo_val = std::strtol(lo_str.c_str(), &lo_end, 10);
        if (hi_end != hi_str.c_str() && *hi_end == '\0' && lo_end != lo_str.c_str() && *lo_end == '\0') {
            out_info.version_high = static_cast<int>(hi_val);
            out_info.version_low = static_cast<int>(lo_val);
            out_info.version_matches = (std::cmp_equal(out_info.version_high, kExpectedModVerHigh) &&
                                        std::cmp_equal(out_info.version_low, kExpectedModVerLow));
        }
    }
    return true;
}

bool matches_game_dir(const std::filesystem::path& dir, const std::string& target_exe) {
    std::error_code ec;
    if (!target_exe.empty()) {
        return std::filesystem::is_regular_file(dir / target_exe, ec);
    }
    return std::filesystem::is_regular_file(dir / kJournalDir / kJournalFilename, ec);
}

void collect_steam_libraries(const std::string& explicit_steam_root, std::vector<std::filesystem::path>& out_libs) {
    const std::vector<std::filesystem::path> steam_roots = discover_steam_roots(explicit_steam_root);
    std::set<std::string> lib_seen;
    for (const auto& root : steam_roots) {
        add_unique_path(out_libs, lib_seen, root);
        for (const char* vdf_rel : {"steamapps/libraryfolders.vdf", "config/libraryfolders.vdf"}) {
            const std::filesystem::path vdf = root / vdf_rel;
            std::error_code ec;
            if (!std::filesystem::is_regular_file(vdf, ec)) {
                continue;
            }
            for (const auto& lib : parse_library_folders_vdf(vdf)) {
                add_unique_path(out_libs, lib_seen, lib);
            }
        }
    }
}

void collect_game_candidates(const std::vector<std::filesystem::path>& steam_libs, const std::string& target_exe,
                             std::vector<std::filesystem::path>& out_candidates) {
    std::set<std::string> cand_seen;
    const std::string manifest_name = std::string("appmanifest_") + kSteamAppId + ".acf";
    for (const auto& lib : steam_libs) {
        std::string install_dir = parse_appmanifest_installdir(lib / "steamapps" / manifest_name);
        if (install_dir.empty()) {
            install_dir = kDefaultInstallDir;
        }
        const std::filesystem::path cand = lib / "steamapps" / "common" / install_dir;
        if (matches_game_dir(cand, target_exe)) {
            add_unique_path(out_candidates, cand_seen, cand);
        }
    }
}

} // namespace

std::vector<std::filesystem::path> parse_library_folders_vdf(const std::filesystem::path& vdf_path) {
    std::vector<std::filesystem::path> paths;
    std::set<std::string> seen;
    std::ifstream in(vdf_path);
    if (!in.is_open()) {
        return paths;
    }
    std::string line;
    while (std::getline(in, line)) {
        const std::vector<std::string> tokens = extract_vdf_quoted_tokens(line);
        if (tokens.size() < 2) {
            continue;
        }
        const std::string key_lower = to_lower_ascii(tokens[0]);
        const bool is_legacy_lib =
            is_all_digits(tokens[0]) && !tokens[1].empty() &&
            (tokens[1].find('/') != std::string::npos || tokens[1].find('\\') != std::string::npos);
        if (key_lower == "path" || is_legacy_lib) {
            add_unique_path(paths, seen, std::filesystem::path(tokens[1]));
        }
    }
    return paths;
}

std::string parse_appmanifest_installdir(const std::filesystem::path& acf_path) {
    std::ifstream in(acf_path);
    if (!in.is_open()) {
        return {};
    }
    std::string line;
    while (std::getline(in, line)) {
        const std::vector<std::string> tokens = extract_vdf_quoted_tokens(line);
        if (tokens.size() >= 2 && to_lower_ascii(tokens[0]) == "installdir") {
            return tokens[1];
        }
    }
    return {};
}

std::vector<std::filesystem::path> discover_steam_roots(const std::string& explicit_steam_root) {
    std::vector<std::filesystem::path> roots;
    std::set<std::string> seen;

    if (!explicit_steam_root.empty()) {
        add_unique_path(roots, seen, std::filesystem::path(explicit_steam_root));
        return roots;
    }

    const std::string env_root = read_env_var("TGWV2_STEAM_ROOT");
    if (!env_root.empty()) {
        add_unique_path(roots, seen, std::filesystem::path(env_root));
        return roots;
    }

#ifdef _WIN32
    const std::array<RegQuery, 3> queries = {
        RegQuery{
            .root = HKEY_CURRENT_USER,
            .subkey = R"(Software\Valve\Steam)",
            .value_name = "SteamPath",
        },
        RegQuery{
            .root = HKEY_LOCAL_MACHINE,
            .subkey = R"(SOFTWARE\WOW6432Node\Valve\Steam)",
            .value_name = "InstallPath",
        },
        RegQuery{
            .root = HKEY_LOCAL_MACHINE,
            .subkey = R"(SOFTWARE\Valve\Steam)",
            .value_name = "InstallPath",
        },
    };
    for (const auto& q : queries) {
        const std::string val = read_reg_string(q);
        if (!val.empty()) {
            add_unique_path(roots, seen, std::filesystem::path(val));
        }
    }
#else
    const std::string home = read_env_var("HOME");
    if (!home.empty()) {
        const std::filesystem::path h(home);
        for (const auto& rel : {".local/share/Steam", ".steam/steam", ".steam/root"}) {
            std::error_code ec;
            const std::filesystem::path cand = h / rel;
            if (std::filesystem::is_directory(cand, ec)) {
                add_unique_path(roots, seen, cand);
            }
        }
    }
#endif
    return roots;
}

GameDetectionResult detect_game_directory(const DetectOptions& opts) {
    GameDetectionResult res;

    if (!opts.explicit_game_dir.empty()) {
        const std::filesystem::path dir(opts.explicit_game_dir);
        if (matches_game_dir(dir, opts.target_exe)) {
            res.status = DetectStatus::kFoundSingle;
            res.game_dir = dir;
            res.candidates.push_back(dir);
            res.detail = "explicit --game-dir";
            return res;
        }
        res.status = DetectStatus::kNotFound;
        res.detail = "Target game directory check failed: " + opts.explicit_game_dir;
        return res;
    }

    collect_steam_libraries(opts.explicit_steam_root, res.steam_libraries);
    collect_game_candidates(res.steam_libraries, opts.target_exe, res.candidates);

    if (res.candidates.empty()) {
        res.status = DetectStatus::kNotFound;
        res.detail = "Could not find The Great War: Western Front in any Steam library. "
                     "If installed elsewhere (e.g. Epic Games Store or custom folder), pass "
                     "--game-dir <path>.";
    } else if (res.candidates.size() == 1) {
        res.status = DetectStatus::kFoundSingle;
        res.game_dir = res.candidates[0];
        res.detail = "auto-detected via Steam library";
    } else {
        res.status = DetectStatus::kAmbiguousMultiple;
        res.detail = "Found multiple installations across Steam libraries; refusing to guess. "
                     "Pass --game-dir <path> to choose one explicitly.";
    }
    return res;
}

WorkshopModInfo detect_workshop_mod(const std::vector<std::filesystem::path>& steam_libraries,
                                    const std::string& explicit_workshop_dir) {
    WorkshopModInfo info;
    if (!explicit_workshop_dir.empty() && try_parse_mod_xml(std::filesystem::path(explicit_workshop_dir), info)) {
        return info;
    }

    for (const auto& lib : steam_libraries) {
        const std::filesystem::path ws_root = lib / "steamapps" / "workshop" / "content" / kSteamAppId;
        std::error_code ec;
        if (!std::filesystem::is_directory(ws_root, ec)) {
            continue;
        }
        for (const auto& entry : std::filesystem::directory_iterator(ws_root, ec)) {
            if (entry.is_directory(ec) && try_parse_mod_xml(entry.path(), info)) {
                return info;
            }
        }
    }
    return info;
}

namespace {

std::string to_win_spec_path(std::string path) {
    if (path.empty()) {
        return {};
    }
#ifndef _WIN32
    if (path[0] == '/') {
        path = "Z:" + path;
    }
#endif
    std::ranges::replace(path, '/', '\\');
    return path;
}

std::string resolve_workshop_root_raw(const GameDetectionResult& det, const std::string& explicit_workshop_dir) {
    std::error_code ec;
    if (!explicit_workshop_dir.empty()) {
        const std::filesystem::path ws_path(explicit_workshop_dir);
        if (std::filesystem::is_regular_file(ws_path / "TheGreatWar_Mod.xml", ec) && !ws_path.parent_path().empty()) {
            return ws_path.parent_path().string();
        }
        return ws_path.string();
    }
    for (const auto& lib : det.steam_libraries) {
        const std::filesystem::path ws_root = lib / "steamapps" / "workshop" / "content" / kSteamAppId;
        if (std::filesystem::is_directory(ws_root, ec)) {
            return ws_root.string();
        }
    }
    if (!det.steam_libraries.empty()) {
        return (det.steam_libraries[0] / "steamapps" / "workshop" / "content" / kSteamAppId).string();
    }
    const std::filesystem::path parent = det.game_dir.parent_path();
    const std::filesystem::path grand = parent.parent_path();
    if (to_lower_ascii(parent.filename().string()) == "common" &&
        to_lower_ascii(grand.filename().string()) == "steamapps") {
        return (grand / "workshop" / "content" / kSteamAppId).string();
    }
    return {};
}

} // namespace

WorkshopSpecPaths resolve_workshop_spec_paths(const GameDetectionResult& det,
                                              const std::string& explicit_workshop_dir) {
    WorkshopSpecPaths out;
    const std::string local_app_data = read_env_var("LOCALAPPDATA");
    if (!local_app_data.empty()) {
        out.store_dir = (std::filesystem::path(local_app_data) / "TGWV2").string();
    }
#ifndef _WIN32
    if (out.store_dir.empty()) {
        const std::string home = read_env_var("HOME");
        if (!home.empty()) {
            out.store_dir = (std::filesystem::path(home) / ".local" / "share" / "TGWV2").string();
        }
    }
#endif
    out.store_dir = to_win_spec_path(std::move(out.store_dir));
    out.workshop_root = to_win_spec_path(resolve_workshop_root_raw(det, explicit_workshop_dir));
    return out;
}

} // namespace tgwv2_inst
