// Compiler control: an implicit narrowing conversion must fail -Wconversion -Werror.
namespace tgwv2::control {

int narrow(long long value) {
    return value;
}

} // namespace tgwv2::control
