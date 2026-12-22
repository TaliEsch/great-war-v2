#ifndef TGWV2_INSTALLER_VERSION_H
#define TGWV2_INSTALLER_VERSION_H

#include <algorithm>
#include <cctype>
#include <cstdint>
#include <string>

namespace tgwv2_inst {

inline std::string to_lower_ascii(std::string text) {
    std::ranges::transform(text, text.begin(), [](unsigned char ch) { return static_cast<char>(std::tolower(ch)); });
    return text;
}

inline std::string trim_ascii(const std::string& raw) {
    std::size_t start = 0;
    while (start < raw.size() && std::isspace(static_cast<unsigned char>(raw[start])) != 0) {
        ++start;
    }
    std::size_t end = raw.size();
    while (end > start && std::isspace(static_cast<unsigned char>(raw[end - 1])) != 0) {
        --end;
    }
    return raw.substr(start, end - start);
}

inline constexpr const char* kInstVerString = "0.1.0";

inline constexpr const char* kSteamAppId = "2109370";
inline constexpr const char* kDefaultInstallDir = "TheGreatWar";
inline constexpr const char* kExpectedModName = "The Great War V2";
inline constexpr uint32_t kExpectedModVerHigh = 0U;
inline constexpr uint32_t kExpectedModVerLow = 3U;

inline constexpr const char* kDefaultBuildSpec = "target_build.spec";
inline constexpr const char* kModulesDir = "tgwv2_modules";
inline constexpr const char* kJournalDir = "TGWV2";
inline constexpr const char* kJournalFilename = "tgwv2_install_journal.json";
inline constexpr const char* kUpgradeBackupDir = ".tgwv2_upgrade_backup";
inline constexpr const char* kProxyFilename = "version.dll";

} // namespace tgwv2_inst

#endif
