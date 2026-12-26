#ifndef TGWV2_PIN_HPP
#define TGWV2_PIN_HPP
#include <string_view>
namespace tgwv2 {
struct Pin {
    unsigned long bytes;
    std::string_view sha256;
};
// SHA-256 of the entire executable includes the PE and debug records.
inline constexpr Pin kServer{
    .bytes = 28139912UL,
    .sha256 = "7e3d2db716af0686eed5e4257ec98870e282d5ca3940692d3fc6eb8cb0903c60",
};
inline constexpr Pin kClient{
    .bytes = 67945864UL,
    .sha256 = "0bf2379ae8c2b67fb3d858a2d0eafef6f6db84aed0d68eb2928b5c96d5d6f6d8",
};
} // namespace tgwv2
#endif
