#ifndef TGWV2_WORKSHOP_SPEC_HPP
#define TGWV2_WORKSHOP_SPEC_HPP

#include <windows.h>

#include <array>
#include <cstddef>
#include <string_view>

#include "settings_store.hpp"

namespace tgwv2 {

struct WorkshopSpec {
    StorePath store_dir{};
    std::size_t store_dir_len = 0;
    StorePath workshop_root{};
    std::size_t workshop_root_len = 0;
    // Explicit opt-in for steam:// fallback restart; strictly false by default (never set in TEST kits).
    bool allow_steam_restart = false;
};

inline std::wstring_view spec_store_dir(const WorkshopSpec& spec) {
    return {spec.store_dir.data(), spec.store_dir_len};
}

inline std::wstring_view spec_workshop_root(const WorkshopSpec& spec) {
    return {spec.workshop_root.data(), spec.workshop_root_len};
}

// Parse key=value LF-delimited workshop.spec text (schema=1, store_dir=..., workshop_root=..., optional
// allow_steam_restart=0|1).
bool parse_workshop_spec(std::string_view text, WorkshopSpec& out);

// Load sibling workshop.spec from the directory containing module_handle (returns false if absent or invalid).
bool load_sibling_workshop_spec(HMODULE module_handle, WorkshopSpec& out);

// Returns true if a runner/TEST tgwv2_run.marker exists beside module_handle or in its parent directory.
bool has_sibling_run_marker(HMODULE module_handle);

} // namespace tgwv2

#endif
