# Shared by build and the disposable fake-host test. Run from clean repo root.
set -euo pipefail
umask 077
unset CDPATH
export LC_ALL=C
fail() { echo "Step 0: $1" >&2; exit 1; }
clean() {
    local changes
    changes=$(git status --porcelain --untracked-files=all)
    [[ -z $changes && $(git rev-parse HEAD) == "$revision" ]] || fail 'need exact clean revision'
}
prepare() {
    local parent=$1
    root=$(git rev-parse --show-toplevel)
    revision=$(git rev-parse HEAD)
    [[ $PWD == "$root" && $revision =~ ^[0-9a-f]{40}$ ]] || fail 'run at repository root'
    clean
    [[ $parent == /* && $parent == "$(realpath -e -- "$parent")" && -d $parent && -O $parent &&
        $(stat -c %a -- "$parent") == 700 && $parent/ != "$root/"* && $parent/ != */work/* &&
        $(stat -f -c %T -- "$parent") =~ ^(ext2/ext3|xfs|btrfs)$ ]] || fail 'need private physical external scratch'
    [[ ${TWWF_CHECK_ENV:-} == /* ]] || fail 'need absolute pinned checks environment'
    scratch=$(mktemp -d "$parent/step0.XXXXXXXX")
    trap 'rm -rf -- "$scratch"' EXIT
    zig=(env -i PATH=/usr/bin:/bin HOME="$scratch" TMPDIR="$scratch" LC_ALL=C
        ZIG_GLOBAL_CACHE_DIR="$scratch/global" ZIG_LOCAL_CACHE_DIR="$scratch/local"
        "$TWWF_CHECK_ENV/bin/python3" -IB -m ziglang)
    [[ $("${zig[@]}" version) == 0.17.1 ]] || fail 'expected ziglang 0.17.1'
    cc=("${zig[@]}" cc -target x86_64-windows-gnu -s)
    # Only reviewed, committed source. In particular no extra include roots or test defines.
    git archive "$revision" -- engine/{ai_hooks,bridge,bridge_module,carryover,client_held_ground,client_scars,crash_latch,entry,host,hook,module,observe,settings_store,version,probe,verify,workshop_loader,workshop_spec}.cpp engine/{ai_hooks_spec,bridge,bridge_spec,carryover_spec,client_held_ground_spec,client_host_spec,client_plugin_spec,client_scars_spec,crash_latch,engine_mem,maps,marker,pin,settings_store,spec,step,workshop_loader,workshop_spec,workshop_spec_path}.hpp engine/version.def |
        tar -xf - -C "$scratch"
}
compile() {
    "${zig[@]}" c++ -target x86_64-windows-gnu -std=c++20 -Iengine -O2 -g0 -fno-exceptions -fno-rtti \
        -Wall -Wextra -Wpedantic -Wconversion -Wsign-conversion -Wshadow -Wcast-qual -Wformat=2 -Wundef -Werror \
        -DTGWV2_GIT_SHA="\"$revision\"" -c "engine/$1.cpp" -o "${1##*/}.o"
}
dll() {
    local name=$1
    shift
    "${cc[@]}" -shared -nostdlib -lkernel32 -lntdllcrt -Wl,--entry,DllMain -o "$name.dll" "$@"
}
proxy() {
    compile verify
    dll version version.o probe.o verify.o engine/version.def -ladvapi32
}
