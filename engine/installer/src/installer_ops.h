#ifndef TGWV2_INSTALLER_OPS_H
#define TGWV2_INSTALLER_OPS_H

#include <filesystem>
#include <string>

#include "pe_fingerprint.h"

namespace tgwv2_inst {

namespace exit_code {
constexpr int kOk = 0;
constexpr int kUsageOrError = 1;
constexpr int kGameNotFoundOrAmbiguous = 2;
constexpr int kBuildMismatch = 3;
constexpr int kConflictOtherMod = 4;
constexpr int kPermissionDenied = 5;
constexpr int kPayloadOrJournalError = 6;
} // namespace exit_code

struct InstallerOptions {
    std::string game_dir;
    std::string steam_root;
    std::string payload_dir;
    std::string workshop_dir;
    std::string build_spec_path;
    bool force = false;
    bool verbose = false;
};

struct OpResult {
    int code = exit_code::kOk;
    std::string summary;
};

/* Resolve default payload directory adjacent to executable (or ./payload). */
std::filesystem::path resolve_default_payload_dir(const char* argv0);

/* Run status inspection on detected or explicit game directory. */
OpResult run_status(const InstallerOptions& opts, const char* argv0);

/* Run fail-closed journaled install. */
OpResult run_install(const InstallerOptions& opts, const char* argv0);

/* Run journal-verified uninstall restoring byte-identical game folder. */
OpResult run_uninstall(const InstallerOptions& opts, const char* argv0);

} // namespace tgwv2_inst

#endif
