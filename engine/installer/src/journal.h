#ifndef TGWV2_INSTALLER_JOURNAL_H
#define TGWV2_INSTALLER_JOURNAL_H

#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

namespace tgwv2_inst {

struct JournalFileEntry {
    std::string rel_path;
    std::string sha256;
    uint64_t size = 0;
};

struct InstallJournal {
    int schema_version = 1;
    std::string installer_version;
    std::string target_build;
    std::string game_exe_sha256;
    std::vector<std::string> created_dirs;
    std::vector<JournalFileEntry> created_files;
};

/* Return path to <game_dir>/TGWV2/tgwv2_install_journal.json. */
std::filesystem::path journal_file_path(const std::filesystem::path& game_dir);

/* Validate that rel_path is a safe relative path staying strictly inside game_dir. */
bool is_safe_relative_path(const std::string& rel_path);

/* Write journal atomically (write .tmp then rename/replace). */
bool write_install_journal(const std::filesystem::path& path, const InstallJournal& journal, std::string& out_error);

/* Read and validate an existing install journal JSON file. */
bool read_install_journal(const std::filesystem::path& path, InstallJournal& out_journal, std::string& out_error);

} // namespace tgwv2_inst

#endif
