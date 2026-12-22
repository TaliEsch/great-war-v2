#include "journal.h"

#ifdef _WIN32
#include <windows.h>
#endif

#include <algorithm>
#include <cctype>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <string_view>

#include "version.h"

namespace tgwv2_inst {
namespace {

std::string json_escape(const std::string& s) {
    std::string out;
    out.reserve(s.size() + 4);
    for (const char c : s) {
        if (c == '\\') {
            out += "\\\\";
        } else if (c == '"') {
            out += "\\\"";
        } else if (c == '\n') {
            out += "\\n";
        } else if (c == '\r') {
            out += "\\r";
        } else if (c == '\t') {
            out += "\\t";
        } else {
            out.push_back(c);
        }
    }
    return out;
}

bool decode_json_escape(char esc, char& out) {
    if (esc == '"' || esc == '\\' || esc == '/') {
        out = esc;
        return true;
    }
    if (esc == 'n') {
        out = '\n';
        return true;
    }
    if (esc == 'r') {
        out = '\r';
        return true;
    }
    if (esc == 't') {
        out = '\t';
        return true;
    }
    return false;
}

class MiniJsonParser {
  public:
    explicit MiniJsonParser(std::string_view text) : text_(text) {
    }

    void skip_ws() {
        while (pos_ < text_.size() && std::isspace(static_cast<unsigned char>(text_[pos_])) != 0) {
            ++pos_;
        }
    }

    bool consume_char(char expected) {
        skip_ws();
        if (pos_ < text_.size() && text_[pos_] == expected) {
            ++pos_;
            return true;
        }
        return false;
    }

    bool parse_string(std::string& out) {
        skip_ws();
        if (pos_ >= text_.size() || text_[pos_] != '"') {
            return false;
        }
        ++pos_;
        out.clear();
        while (pos_ < text_.size() && text_[pos_] != '"') {
            const char ch = text_[pos_++];
            if (ch != '\\') {
                out.push_back(ch);
                continue;
            }
            if (pos_ >= text_.size()) {
                return false;
            }
            const char esc = text_[pos_++];
            char decoded = '\0';
            if (!decode_json_escape(esc, decoded)) {
                return false;
            }
            out.push_back(decoded);
        }
        if (pos_ >= text_.size() || text_[pos_] != '"') {
            return false;
        }
        ++pos_;
        return true;
    }

    bool parse_uint64(uint64_t& out) {
        skip_ws();
        if (pos_ >= text_.size() || std::isdigit(static_cast<unsigned char>(text_[pos_])) == 0) {
            return false;
        }
        const std::size_t start = pos_;
        while (pos_ < text_.size() && std::isdigit(static_cast<unsigned char>(text_[pos_])) != 0) {
            ++pos_;
        }
        const std::string num(text_.substr(start, pos_ - start));
        char* end_ptr = nullptr;
        const unsigned long long val = std::strtoull(num.c_str(), &end_ptr, 10);
        if (end_ptr == num.c_str() || *end_ptr != '\0') {
            return false;
        }
        out = static_cast<uint64_t>(val);
        return true;
    }

    bool parse_string_array(std::vector<std::string>& out) {
        out.clear();
        if (!consume_char('[')) {
            return false;
        }
        if (consume_char(']')) {
            return true;
        }
        while (true) {
            std::string item;
            if (!parse_string(item)) {
                return false;
            }
            out.push_back(std::move(item));
            if (consume_char(']')) {
                return true;
            }
            if (!consume_char(',')) {
                return false;
            }
        }
    }

    bool parse_file_entry_field(const std::string& key, JournalFileEntry& out) {
        if (key == "rel_path") {
            return parse_string(out.rel_path);
        }
        if (key == "sha256") {
            return parse_string(out.sha256);
        }
        if (key == "size") {
            return parse_uint64(out.size);
        }
        return false;
    }

    bool parse_file_entry(JournalFileEntry& out) {
        if (!consume_char('{')) {
            return false;
        }
        if (consume_char('}')) {
            return true;
        }
        while (true) {
            std::string key;
            if (!parse_string(key) || !consume_char(':') || !parse_file_entry_field(key, out)) {
                return false;
            }
            if (consume_char('}')) {
                return true;
            }
            if (!consume_char(',')) {
                return false;
            }
        }
    }

    bool parse_file_array(std::vector<JournalFileEntry>& out) {
        out.clear();
        if (!consume_char('[')) {
            return false;
        }
        if (consume_char(']')) {
            return true;
        }
        while (true) {
            JournalFileEntry entry;
            if (!parse_file_entry(entry)) {
                return false;
            }
            out.push_back(std::move(entry));
            if (consume_char(']')) {
                return true;
            }
            if (!consume_char(',')) {
                return false;
            }
        }
    }

  private:
    std::string_view text_;
    std::size_t pos_ = 0;
};

bool parse_journal_string_field(MiniJsonParser& parser, const std::string& key, InstallJournal& j, bool& handled) {
    handled = true;
    if (key == "installer_version") {
        return parser.parse_string(j.installer_version);
    }
    if (key == "target_build") {
        return parser.parse_string(j.target_build);
    }
    if (key == "game_exe_sha256") {
        return parser.parse_string(j.game_exe_sha256);
    }
    handled = false;
    return false;
}

bool parse_journal_field(MiniJsonParser& parser, const std::string& key, InstallJournal& j, std::string& out_error) {
    bool handled = false;
    const bool str_ok = parse_journal_string_field(parser, key, j, handled);
    if (handled) {
        if (!str_ok) {
            out_error = "invalid " + key + " in journal";
        }
        return str_ok;
    }
    if (key == "schema_version") {
        uint64_t sv = 0;
        if (!parser.parse_uint64(sv)) {
            out_error = "invalid schema_version in journal";
            return false;
        }
        j.schema_version = static_cast<int>(sv);
        return true;
    }
    if (key == "created_dirs") {
        if (!parser.parse_string_array(j.created_dirs)) {
            out_error = "invalid created_dirs in journal";
            return false;
        }
        return true;
    }
    if (key == "created_files") {
        if (!parser.parse_file_array(j.created_files)) {
            out_error = "invalid created_files in journal";
            return false;
        }
        return true;
    }
    out_error = "unknown key in journal: " + key;
    return false;
}

bool validate_journal_entries(const InstallJournal& j, std::string& out_error) {
    if (j.schema_version != 1) {
        out_error = "unsupported journal schema_version";
        return false;
    }
    for (const auto& d : j.created_dirs) {
        if (!is_safe_relative_path(d)) {
            out_error = "unsafe directory path in journal: " + d;
            return false;
        }
    }
    for (const auto& f : j.created_files) {
        if (!is_safe_relative_path(f.rel_path) || f.sha256.size() != 64U) {
            out_error = "unsafe or malformed file entry in journal: " + f.rel_path;
            return false;
        }
    }
    return true;
}

std::string format_journal_json(const InstallJournal& journal) {
    std::ostringstream out;
    out << "{\n";
    out << R"(  "schema_version": )" << journal.schema_version << ",\n";
    out << R"(  "installer_version": ")" << json_escape(journal.installer_version) << "\",\n";
    out << R"(  "target_build": ")" << json_escape(journal.target_build) << "\",\n";
    out << R"(  "game_exe_sha256": ")" << json_escape(journal.game_exe_sha256) << "\",\n";
    out << R"(  "created_dirs": [)";
    for (std::size_t i = 0; i < journal.created_dirs.size(); ++i) {
        if (i > 0) {
            out << ", ";
        }
        out << "\"" << json_escape(journal.created_dirs[i]) << "\"";
    }
    out << "],\n";
    out << R"(  "created_files": [)" << "\n";
    for (std::size_t i = 0; i < journal.created_files.size(); ++i) {
        const auto& f = journal.created_files[i];
        out << R"(    {"rel_path": ")" << json_escape(f.rel_path) << R"(", "sha256": ")" << json_escape(f.sha256)
            << R"(", "size": )" << f.size << "}";
        if (i + 1 < journal.created_files.size()) {
            out << ",";
        }
        out << "\n";
    }
    out << "  ]\n";
    out << "}\n";
    return out.str();
}

bool parse_journal_object(MiniJsonParser& parser, InstallJournal& j, std::string& out_error) {
    if (!parser.consume_char('{')) {
        out_error = "invalid journal JSON: expected '{'";
        return false;
    }
    if (parser.consume_char('}')) {
        return true;
    }
    while (true) {
        std::string key;
        if (!parser.parse_string(key) || !parser.consume_char(':')) {
            out_error = "invalid journal JSON: malformed key/value";
            return false;
        }
        if (!parse_journal_field(parser, key, j, out_error)) {
            return false;
        }
        if (parser.consume_char('}')) {
            return true;
        }
        if (!parser.consume_char(',')) {
            out_error = "invalid journal JSON: expected ',' or '}'";
            return false;
        }
    }
}

} // namespace

std::filesystem::path journal_file_path(const std::filesystem::path& game_dir) {
    return game_dir / kJournalDir / kJournalFilename;
}

bool is_safe_relative_path(const std::string& rel_path) {
    if (rel_path.empty() || rel_path[0] == '/' || rel_path.find('\\') != std::string::npos) {
        return false;
    }
    if (rel_path.size() >= 2 && rel_path[1] == ':') {
        return false;
    }
    const std::filesystem::path p(rel_path);
    if (p.is_absolute()) {
        return false;
    }
    return std::ranges::all_of(p, [](const std::filesystem::path& part) { return part != "." && part != ".."; });
}

namespace {

bool atomic_replace_file(const std::filesystem::path& src, const std::filesystem::path& dst, std::string& out_error) {
#ifdef _WIN32
    if (MoveFileExW(src.c_str(), dst.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) == 0) {
        out_error = "failed finalizing journal file (Win32 error " + std::to_string(GetLastError()) + ")";
        return false;
    }
    return true;
#else
    std::error_code ec;
    std::filesystem::rename(src, dst, ec);
    if (ec) {
        out_error = "failed finalizing journal file: " + ec.message();
        return false;
    }
    return true;
#endif
}

} // namespace

bool write_install_journal(const std::filesystem::path& path, const InstallJournal& journal, std::string& out_error) {
    std::error_code dst_ec;
    const std::filesystem::file_status dst_st = std::filesystem::symlink_status(path, dst_ec);
    if (!dst_ec && dst_st.type() == std::filesystem::file_type::symlink) {
        out_error = "refusing symlink journal file: " + path.string();
        return false;
    }

    const std::string data = format_journal_json(journal);
    std::filesystem::path tmp_path = path;
    tmp_path += ".tmp";

    std::error_code tmp_ec;
    const std::filesystem::file_status tmp_st = std::filesystem::symlink_status(tmp_path, tmp_ec);
    if (!tmp_ec && tmp_st.type() != std::filesystem::file_type::not_found) {
        if (tmp_st.type() == std::filesystem::file_type::symlink) {
            out_error = "refusing symlink journal temp file: " + tmp_path.string();
        } else {
            out_error = "refusing to overwrite pre-existing journal temp file: " + tmp_path.string();
        }
        return false;
    }
    if (tmp_ec && tmp_ec != std::errc::no_such_file_or_directory && tmp_ec != std::errc::not_a_directory) {
        out_error = "cannot inspect journal temp file: " + tmp_ec.message();
        return false;
    }

    {
        std::ofstream ofs(tmp_path, std::ios::binary | std::ios::trunc);
        if (!ofs.is_open()) {
            out_error = "failed to create journal temp file: " + tmp_path.string();
            return false;
        }
        ofs.write(data.data(), static_cast<std::streamsize>(data.size()));
        ofs.flush();
        if (!ofs.good()) {
            ofs.close();
            std::error_code rm_ec;
            std::filesystem::remove(tmp_path, rm_ec);
            out_error = "failed writing journal temp file: " + tmp_path.string();
            return false;
        }
    }

    if (!atomic_replace_file(tmp_path, path, out_error)) {
        std::error_code rm_ec;
        std::filesystem::remove(tmp_path, rm_ec);
        return false;
    }
    return true;
}

bool read_install_journal(const std::filesystem::path& path, InstallJournal& out_journal, std::string& out_error) {
    const std::ifstream ifs(path, std::ios::binary);
    if (!ifs.is_open()) {
        out_error = "cannot open journal file: " + path.string();
        return false;
    }
    std::ostringstream ss;
    ss << ifs.rdbuf();
    const std::string content = ss.str();

    MiniJsonParser parser(content);
    InstallJournal j;
    if (!parse_journal_object(parser, j, out_error)) {
        return false;
    }
    if (!validate_journal_entries(j, out_error)) {
        return false;
    }
    out_journal = std::move(j);
    return true;
}

} // namespace tgwv2_inst
