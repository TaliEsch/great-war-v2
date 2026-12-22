#ifndef TGWV2_INSTALLER_VERSION_H
#define TGWV2_INSTALLER_VERSION_H

#include <cstdint>

namespace tgwv2_inst {

inline constexpr uint32_t kInstVerMajor = 0U;
inline constexpr uint32_t kInstVerMinor = 1U;
inline constexpr uint32_t kInstVerPatch = 0U;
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
inline constexpr const char* kProxyFilename = "version.dll";

} // namespace tgwv2_inst

#endif
