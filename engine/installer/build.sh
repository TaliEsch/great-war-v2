#!/usr/bin/env bash
# Offline builder for the Great War V2 C++ installer (Windows x64 + Linux x64).
# Uses the pinned repo check environment ($TWWF_CHECK_ENV, ziglang 0.17.1) and
# writes outputs only to an explicit non-symlink directory outside the checkout
# and work/.
set -euo pipefail
umask 077
unset CDPATH
export LC_ALL=C

fail() {
    echo "installer build: $1" >&2
    exit 1
}

[[ $# == 2 ]] || {
    echo "Usage: $0 [windows|linux|all] <absolute-out-dir>" >&2
    exit 2
}

MODE="$1"
OUT_DIR="$2"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd -P)"

[[ ${OUT_DIR} == /* ]] || fail "out-dir must be an absolute path: ${OUT_DIR}"
OUT_REAL="$(realpath -m -- "${OUT_DIR}")"
[[ ${OUT_REAL} == "${OUT_DIR}" ]] || fail "out-dir must not contain symlink or relative components: ${OUT_DIR}"
[[ ${OUT_DIR}/ != "${REPO_ROOT}/"* && ${OUT_DIR}/ != */work/* ]] ||
    fail "out-dir must be outside the repository checkout and work/: ${OUT_DIR}"
[[ ! -L ${OUT_DIR} ]] || fail "out-dir must not be a symlink: ${OUT_DIR}"

# Verify no existing ancestor of OUT_DIR is a symlink.
CHECK_PARENT="$(dirname -- "${OUT_DIR}")"
if [[ -e ${CHECK_PARENT} ]]; then
    [[ "$(realpath -e -- "${CHECK_PARENT}")" == "${CHECK_PARENT}" ]] ||
        fail "parent of out-dir contains symlink components: ${CHECK_PARENT}"
fi

CHECK_ENV="${TWWF_CHECK_ENV:-}"
[[ ${CHECK_ENV} == /* && -x ${CHECK_ENV}/bin/python3 ]] ||
    fail "set TWWF_CHECK_ENV to the absolute pinned checks environment"

BUILD_SCRATCH="$(mktemp -d)"
trap 'rm -rf -- "${BUILD_SCRATCH}"' EXIT

ZIG=(
    env -i
    PATH=/usr/bin:/bin
    HOME="${BUILD_SCRATCH}"
    TMPDIR="${BUILD_SCRATCH}"
    LC_ALL=C
    ZIG_GLOBAL_CACHE_DIR="${BUILD_SCRATCH}/zig-global"
    ZIG_LOCAL_CACHE_DIR="${BUILD_SCRATCH}/zig-local"
    "${CHECK_ENV}/bin/python3" -IB -m ziglang
)
[[ $("${ZIG[@]}" version) == 0.17.1 ]] || fail "expected ziglang 0.17.1"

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
    -g0
    "-ffile-prefix-map=${REPO_ROOT}=."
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
    mkdir -m 700 -p -- "${OUT_DIR}"
    local res_obj="${BUILD_SCRATCH}/installer.res"
    "${ZIG[@]}" rc \
        /I "${SCRIPT_DIR}/res" \
        /I "${SCRIPT_DIR}/src" \
        /fo "${res_obj}" \
        "${SCRIPT_DIR}/res/installer.rc"

    # Zig 0.17.1 single-step `-O2 -s` emits a PE `.buildid` Debug Directory entry on Windows;
    # compile objects with `-O2 -g0` and link separately with `-s -fno-sanitize=undefined` so
    # PE symbol/debug directories stay zeroed without pulling in Zig's default Debug `libubsan`.
    local obj_dir="${BUILD_SCRATCH}/win-objs"
    mkdir -m 700 -p -- "${obj_dir}"
    local win_objs=()
    local src obj
    for src in "${SOURCES[@]}"; do
        obj="${obj_dir}/$(basename "${src}" .cpp).o"
        "${ZIG[@]}" c++ \
            -target x86_64-windows-gnu \
            "${COMMON_CXXFLAGS[@]}" \
            -c "${src}" \
            -o "${obj}"
        win_objs+=("${obj}")
    done

    "${ZIG[@]}" c++ \
        -target x86_64-windows-gnu \
        -s \
        -fno-sanitize=undefined \
        "${win_objs[@]}" \
        "${res_obj}" \
        -ladvapi32 \
        -o "${OUT_DIR}/TGWV2-Setup.exe"

    echo "Built Windows installer: ${OUT_DIR}/TGWV2-Setup.exe"
}

build_linux() {
    mkdir -m 700 -p -- "${OUT_DIR}"
    "${ZIG[@]}" c++ \
        -target x86_64-linux-gnu \
        "${COMMON_CXXFLAGS[@]}" \
        -s \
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
        echo "Usage: $0 [windows|linux|all] <absolute-out-dir>" >&2
        exit 2
        ;;
esac
