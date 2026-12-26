#ifndef TGWV2_INSTALLER_STEAM_DETECT_H
#define TGWV2_INSTALLER_STEAM_DETECT_H

#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

namespace tgwv2_inst {

enum class DetectStatus : std::uint8_t {
    kFoundSingle,
    kNotFound,
    kAmbiguousMultiple,
};

struct DetectOptions {
    std::string explicit_game_dir;
    std::string explicit_steam_root;
    std::string target_exe;
};

struct GameDetectionResult {
    DetectStatus status = DetectStatus::kNotFound;
    std::filesystem::path game_dir;
    std::vector<std::filesystem::path> candidates;
    std::vector<std::filesystem::path> steam_libraries;
    std::string detail;
};

struct WorkshopModInfo {
    bool found = false;
    std::filesystem::path mod_dir;
    std::string name;
    int version_high = -1;
    int version_low = -1;
    bool version_matches = false;
};

/* Parse Steam libraryfolders.vdf (both modern nested and legacy formats). */
std::vector<std::filesystem::path> parse_library_folders_vdf(const std::filesystem::path& vdf_path);

/* Parse Steam appmanifest_<appid>.acf to read installdir (empty if missing). */
std::string parse_appmanifest_installdir(const std::filesystem::path& acf_path);

/* Discover Steam roots from explicit hint, env var, Windows registry, or Linux defaults. */
std::vector<std::filesystem::path> discover_steam_roots(const std::string& explicit_steam_root);

/* Locate the game installation directory, refusing safely if 0 or >=2 copies are found. */
GameDetectionResult detect_game_directory(const DetectOptions& opts);

struct WorkshopSpecPaths {
    std::string store_dir;
    std::string workshop_root;
};

/* Check Steam Workshop libraries (or explicit workshop dir) for TheGreatWar_Mod.xml. */
WorkshopModInfo detect_workshop_mod(const std::vector<std::filesystem::path>& steam_libraries,
                                    const std::string& explicit_workshop_dir);

/* Resolve store_dir (%LOCALAPPDATA%/TGWV2) and Steam workshop content root for workshop.spec. */
WorkshopSpecPaths resolve_workshop_spec_paths(const GameDetectionResult& det, const std::string& explicit_workshop_dir);

} // namespace tgwv2_inst

#endif
