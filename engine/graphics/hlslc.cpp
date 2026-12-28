#include <windows.h>

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <ranges>
#include <string_view>

#include "graphics/d3d12_abi.hpp"

namespace tgwv2::hlslc {
namespace {

constexpr DWORD kMaxSourceBytes = 262144UL;
constexpr std::size_t kMaxWidePath = 1024U;
constexpr UINT kCompileOptimizationLevel3 = 1U << 15U;
constexpr UINT kCompileWarningsAreErrors = 1U << 18U;

using D3dCompileFn = HRESULT(WINAPI*)(const void* data, SIZE_T data_size, const char* filename, const void* defines,
                                      void* include, const char* entrypoint, const char* target, UINT sflags,
                                      UINT eflags, d3d12::ComObject** shader, d3d12::ComObject** error_messages);

bool to_wide(std::string_view utf8, std::array<wchar_t, kMaxWidePath>& out) {
    if (utf8.empty() || utf8.size() >= kMaxWidePath) {
        return false;
    }
    const int n = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8.data(), static_cast<int>(utf8.size()),
                                      out.data(), static_cast<int>(out.size() - 1U));
    if (n <= 0) {
        return false;
    }
    out[static_cast<std::size_t>(n)] = L'\0';
    return true;
}

bool read_source_chunks(HANDLE file, std::array<char, kMaxSourceBytes>& buf, DWORD& total) {
    total = 0UL;
    while (total < kMaxSourceBytes) {
        DWORD got = 0UL;
        const DWORD remain = kMaxSourceBytes - total;
        if (ReadFile(file, buf.data() + total, remain, &got, nullptr) == 0) {
            return false;
        }
        if (got == 0UL) {
            return total > 0UL;
        }
        total += got;
    }
    char extra = 0;
    DWORD extra_got = 0UL;
    return ReadFile(file, &extra, 1UL, &extra_got, nullptr) != 0 && extra_got == 0UL;
}

bool read_source_file(const wchar_t* path, std::array<char, kMaxSourceBytes>& buf, DWORD& out_size) {
    out_size = 0UL;
    constexpr DWORD kBadAttrs =
        static_cast<DWORD>(FILE_ATTRIBUTE_DIRECTORY) | static_cast<DWORD>(FILE_ATTRIBUTE_REPARSE_POINT);
    const DWORD attrs = GetFileAttributesW(path);
    if (attrs == INVALID_FILE_ATTRIBUTES || (attrs & kBadAttrs) != 0UL) {
        return false;
    }
    HANDLE file =
        CreateFileW(path, GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        return false;
    }
    const bool ok = read_source_chunks(file, buf, out_size);
    static_cast<void>(CloseHandle(file));
    return ok;
}

bool write_output_file(const wchar_t* path, const void* data, std::size_t size) {
    if (data == nullptr || size == 0U || size > static_cast<std::size_t>(kMaxSourceBytes) * 4U) {
        return false;
    }
    HANDLE file = CreateFileW(path, GENERIC_WRITE, 0UL, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        return false;
    }
    DWORD written = 0UL;
    const auto want = static_cast<DWORD>(size);
    const bool ok =
        WriteFile(file, data, want, &written, nullptr) != 0 && written == want && FlushFileBuffers(file) != 0;
    static_cast<void>(CloseHandle(file));
    return ok;
}

bool valid_profile(std::string_view profile) {
    return profile == "ps_5_0" || profile == "vs_5_0" || profile == "cs_5_0" || profile == "ps_4_0" ||
           profile == "vs_4_0";
}

bool valid_ident(std::string_view ident) {
    if (ident.empty() || ident.size() > 64U) {
        return false;
    }
    return std::ranges::all_of(ident, [](char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_';
    });
}

void print_errors(const d3d12::ComObject* err_blob) {
    const void* ptr = d3d12::blob_data(err_blob);
    const std::size_t sz = d3d12::blob_size(err_blob);
    if (ptr != nullptr && sz > 0U) {
        static_cast<void>(std::fwrite(ptr, 1U, sz, stderr));
        static_cast<void>(std::fputc('\n', stderr));
    }
}

struct CompileArgs {
    const char* input_path = nullptr;
    const char* entry = nullptr;
    const char* profile = nullptr;
    const char* output_path = nullptr;
};

int compile_hlsl(const CompileArgs& args) {
    std::array<wchar_t, kMaxWidePath> in_w{};
    std::array<wchar_t, kMaxWidePath> out_w{};
    if (!to_wide(args.input_path, in_w) || !to_wide(args.output_path, out_w)) {
        static_cast<void>(std::fputs("hlslc: invalid path\n", stderr));
        return 2;
    }
    static std::array<char, kMaxSourceBytes> src{};
    DWORD src_size = 0UL;
    if (!read_source_file(in_w.data(), src, src_size)) {
        static_cast<void>(std::fputs("hlslc: cannot read input\n", stderr));
        return 3;
    }
    HMODULE compiler = LoadLibraryExW(L"d3dcompiler_47.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (compiler == nullptr) {
        static_cast<void>(std::fputs("hlslc: d3dcompiler_47.dll unavailable\n", stderr));
        return 4;
    }
    auto* compile_fn = reinterpret_cast<D3dCompileFn>(GetProcAddress(compiler, "D3DCompile"));
    if (compile_fn == nullptr) {
        static_cast<void>(FreeLibrary(compiler));
        static_cast<void>(std::fputs("hlslc: D3DCompile missing\n", stderr));
        return 5;
    }
    d3d12::ComObject* shader_blob = nullptr;
    d3d12::ComObject* err_blob = nullptr;
    const UINT flags = kCompileOptimizationLevel3 | kCompileWarningsAreErrors;
    const HRESULT hr = compile_fn(src.data(), src_size, args.input_path, nullptr, nullptr, args.entry, args.profile,
                                  flags, 0U, &shader_blob, &err_blob);
    if (err_blob != nullptr) {
        print_errors(err_blob);
        static_cast<void>(d3d12::com_release(err_blob));
    }
    int rc = 0;
    if (d3d12::hr_failed(hr) || shader_blob == nullptr) {
        static_cast<void>(std::fprintf(stderr, "hlslc: compile failed hr=0x%08lx\n", static_cast<unsigned long>(hr)));
        rc = 6;
    } else if (!write_output_file(out_w.data(), d3d12::blob_data(shader_blob), d3d12::blob_size(shader_blob))) {
        static_cast<void>(std::fputs("hlslc: write output failed\n", stderr));
        rc = 7;
    }
    static_cast<void>(d3d12::com_release(shader_blob));
    static_cast<void>(FreeLibrary(compiler));
    return rc;
}

} // namespace
} // namespace tgwv2::hlslc

int main(int argc, const char* const* argv) {
    if (argc != 5) {
        static_cast<void>(std::fputs("usage: hlslc <input.hlsl> <entry> <profile> <output.dxbc>\n", stderr));
        return 1;
    }
    if (!tgwv2::hlslc::valid_ident(argv[2]) || !tgwv2::hlslc::valid_profile(argv[3])) {
        static_cast<void>(std::fputs("hlslc: invalid entry or profile\n", stderr));
        return 1;
    }
    return tgwv2::hlslc::compile_hlsl({
        .input_path = argv[1],
        .entry = argv[2],
        .profile = argv[3],
        .output_path = argv[4],
    });
}
