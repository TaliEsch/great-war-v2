#!/usr/bin/env bash
# Offline builder for the Great War V2 C++ installer (Windows x64 + Linux x64).
# Uses the pinned repo check environment ($TWWF_CHECK_ENV) and writes outputs
# outside tracked source directories.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
CHECK_ENV="${TWWF_CHECK_ENV:-${REPO_ROOT}/work/checks}"
PYTHON="${CHECK_ENV}/bin/python3"

MODE="${1:-windows}"
OUT_DIR="${2:-${REPO_ROOT}/work/installer-build}"

SOURCES=(
    "${SCRIPT_DIR}/src/sha256.cpp"
    "${SCRIPT_DIR}/src/pe_fingerprint.cpp"
    "${SCRIPT_DIR}/src/steam_detect.cpp"
    "${SCRIPT_DIR}/src/journal.cpp"
    "${SCRIPT_DIR}/src/installer_ops.cpp"
    "${SCRIPT_DIR}/src/main.cpp"
)

COMMON_CXXFLAGS=(
    -std=c++20
    -O2
    -Wall
    -Wextra
    -Wpedantic
    -Wconversion
    -Wsign-conversion
    -Wshadow
    -Wcast-qual
    -Wformat=2
    -Wundef
    -Werror
    "-I${SCRIPT_DIR}/src"
)

build_windows() {
    mkdir -p "${OUT_DIR}"
    local res_obj="${OUT_DIR}/installer.res"
    "${PYTHON}" -IB -m ziglang rc \
        /I "${SCRIPT_DIR}/res" \
        /I "${SCRIPT_DIR}/src" \
        /fo "${res_obj}" \
        "${SCRIPT_DIR}/res/installer.rc"

    "${PYTHON}" -IB -m ziglang c++ \
        -target x86_64-windows-gnu \
        "${COMMON_CXXFLAGS[@]}" \
        "${SOURCES[@]}" \
        "${res_obj}" \
        -ladvapi32 \
        -o "${OUT_DIR}/TGWV2-Setup.exe"

    echo "Built Windows installer: ${OUT_DIR}/TGWV2-Setup.exe"
}

build_linux() {
    mkdir -p "${OUT_DIR}"
    "${PYTHON}" -IB -m ziglang c++ \
        -target x86_64-linux-gnu \
        "${COMMON_CXXFLAGS[@]}" \
        "${SOURCES[@]}" \
        -o "${OUT_DIR}/tgwv2-setup-linux"

    echo "Built Linux installer: ${OUT_DIR}/tgwv2-setup-linux"
}

case "${MODE}" in
    windows)
        build_windows
        ;;
    linux)
        build_linux
        ;;
    all)
        build_windows
        build_linux
        ;;
    *)
        echo "Usage: $0 [windows|linux|all] [out-dir]" >&2
        exit 2
        ;;
esac
