// clang-tidy control: NULL instead of nullptr and a C-style array must be reported.
#include <cstddef>

namespace tgwv2::control {

int first(const int* values) {
    if (values == NULL) {
        return 0;
    }
    return values[0];
}

} // namespace tgwv2::control
