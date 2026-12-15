#!/usr/bin/env bash
# Shared by run.sh and setup.sh. Adapted from PascalVODKA's Linux scripts
# (XiRIseven's #204 and LarpCity) for everclear: GTX 1080 / 1080 Ti only.
# shellcheck shell=bash

die() { printf 'everclear: %s\n' "$*" >&2; exit 1; }
note() { printf 'everclear: %s\n' "$*" >&2; }

linux_path() {
    local path
    path=$(realpath -m -- "$1") || return 1
    [[ $path != *:* && $path != *\\* && $path != *$'\n'* ]] ||
        die "Wine paths cannot contain colons, backslashes or newlines: $1"
    printf '%s\n' "$path"
}

wine_path() {
    printf 'Z:%s\n' "${1//\//\\}"
}

state_path() {
    local path parent
    [[ $1 == /* ]] || die "Use an absolute Linux path for $1"
    path=$(linux_path "$1") || return 1
    [[ $path != / ]] || die 'Use a dedicated directory, not /.'
    parent=$path
    while [[ -n $parent ]]; do
        [[ ! -f $parent/.larp-root ]] || die "Keep saves, prefix and caches outside the checkout: $path"
        parent=${parent%/*}
    done
    printf '%s\n' "$path"
}

layout() {
    local target candidate
    root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
    if [[ -f $root/larp.exe ]]; then
        bin=$root
        shaders=$root/shader-replace
    else
        target=${CARGO_TARGET_DIR:-target}
        [[ $target == /* ]] || target=$root/$target
        bin=$target/x86_64-pc-windows-msvc/release
        shaders=$root/target/shader-replace
    fi
    bin=$(linux_path "$bin")
    shaders=$(linux_path "$shaders")
    [[ -f $bin/larp.exe && -r $bin/larp.exe ]] ||
        die "Missing $bin/larp.exe. Extract the complete everclear package or build with bash linux/build.sh."
    compiler=$bin/d3dcompiler_47.dll
    for candidate in "$bin"/[dD]3[dD][cC][oO][mM][pP][iI][lL][eE][rR]_47.[dD][lL][lL]; do
        [[ -e $candidate || -L $candidate ]] || continue
        [[ ! -e $compiler || $compiler -ef $candidate ]] ||
            die "Multiple copies of d3dcompiler_47.dll in $bin. Use a clean everclear folder."
        compiler=$candidate
    done
    compiler_sha=3e56c1a0867aa04cbca948b3664fcac5d51275865cd044a45a3fd6ce636ee914
    # The meshemu proxy (third-party/meshemu): turns mesh draws into vertex
    # draws on a GTX 10 card, which has no mesh shaders. It must sit beside larp.exe.
    proxy=$bin/d3d12.dll
    proxy_sha=51c8824d415f1932fab3f54cd512f2efafefa5f6f9fbce9e2772c84814307624
}

# everclear runs only on a GTX 1080 or GTX 1080 Ti (PCI 10de:1b80, 1ba0,
# 1be0 for the GTX 1080; 10de:1b06 for the 1080 Ti). EVERCLEAR_PCI_ROOT is
# for the offline tests.
gtx_1080_present() {
    local dev vendor device pci=${EVERCLEAR_PCI_ROOT:-/sys/bus/pci/devices}
    for dev in "$pci"/*; do
        [[ -r $dev/vendor && -r $dev/device ]] || continue
        read -r vendor < "$dev/vendor" || continue
        read -r device < "$dev/device" || continue
        [[ ${vendor,,} == 0x10de ]] || continue
        case ${device,,} in 0x1b80|0x1ba0|0x1be0|0x1b06) return 0 ;; esac
    done
    return 1
}

# Pascal's last driver branch is 580 (Arch: nvidia-580xx-dkms from the AUR);
# 590 and later dropped GTX 10 cards. GE-Proton uses ntsync by itself when the
# kernel has it (6.14+, module ntsync). Both only print a note.
pascal_notes() {
    local version major
    version=$(sed -n 's/.*Kernel Module[^0-9]*\([0-9][0-9]*\)\..*/\1/p' \
        "${EVERCLEAR_NVIDIA_VERSION:-/proc/driver/nvidia/version}" 2>/dev/null | head -n1) || true
    major=${version:-0}
    if ((major == 0)); then
        note 'The NVIDIA driver is not loaded. GTX 10 cards need the 580 branch (on Arch: nvidia-580xx-dkms).'
    elif ((major < 580)); then
        note "NVIDIA driver $major is older than 580, the last branch for GTX 10 cards. vkd3d-proton works best on the newest driver."
    fi
    if [[ $runner == proton && ! -e ${EVERCLEAR_NTSYNC_DEV:-/dev/ntsync} ]]; then
        note 'ntsync is off, so Proton uses its older sync. Load it with: sudo modprobe ntsync (kernel 6.14 or newer).'
    fi
}

# The Proton settings everclear's launcher adds for a GTX 1080. Also used by
# the benchmark's "everclear" runner.
everclear_proton_env() {
    export VKD3D_CONFIG=${VKD3D_CONFIG-pipeline_library_app_cache}
    # vkd3d-proton's own NVIDIA speed hack. It is marked unsafe, so it is opt-in.
    if [[ ${EVERCLEAR_NV_SPEEDHACK:-0} == 1 ]]; then
        VKD3D_CONFIG="${VKD3D_CONFIG:+$VKD3D_CONFIG,}force_static_cbv"
    fi
    # DXVK's DXGI shows an NVIDIA card as AMD unless told otherwise; the layer
    # checks for a GTX 1080 / 1080 Ti by its ids (and its name as a fallback).
    export DXVK_CONFIG="${DXVK_CONFIG:+$DXVK_CONFIG; }dxgi.hideNvidiaGpu = False"
}

matches_hash() {
    local digest
    [[ -f $1 && -r $1 ]] || return 1
    digest=$(sha256sum < "$1") || return 1
    [[ ${digest%% *} == "$2" ]]
}

find_proton() {
    local steam candidate
    # umu-run downloads and keeps the newest GE-Proton for this one value.
    if [[ ${PROTONPATH:-} == GE-Proton ]]; then printf 'GE-Proton\n'; return; fi
    if [[ -n ${PROTONPATH:-} ]]; then
        [[ -f $PROTONPATH/proton && -x $PROTONPATH/proton ]] ||
            die "PROTONPATH must name an installed Proton directory containing executable proton: $PROTONPATH"
        linux_path "$PROTONPATH"
        return
    fi
    for steam in "$HOME/.local/share/Steam" "$HOME/.steam/root" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
        while IFS= read -r candidate; do
            if [[ -f $candidate/proton && -x $candidate/proton ]]; then
                linux_path "$candidate"
                return
            fi
        done < <(printf '%s\n' "$steam"/compatibilitytools.d/GE-Proton* | sort -Vr
                 printf '%s\n' "$steam/steamapps/common/Proton - Experimental")
    done
    die 'Install GE-Proton (or Proton Experimental) and set PROTONPATH to its directory, or set PROTONPATH=GE-Proton to let umu-run download the newest.'
}

# An x86 DLL in the 64-bit search path can have the expected name. Verify
# the DOS header, PE signature, AMD64 machine and PE32+ optional header.
is_x64_pe() {
    local pe
    [[ $(od -An -tx1 -N2 -- "$1" | tr -d '[:space:]') == 4d5a ]] || return 1
    pe=$(od -An -tu4 -j60 -N4 -- "$1" | tr -d '[:space:]') || return 1
    [[ $pe =~ ^[0-9]+$ && $pe -ge 64 ]] || return 1
    [[ $(od -An -tx1 -j"$pe" -N6 -- "$1" | tr -d '[:space:]') == 504500006486 &&
       $(od -An -tx1 -j"$((pe + 24))" -N2 -- "$1" | tr -d '[:space:]') == 0b02 ]]
}

# Plain Wine also ships DLLs with these filenames. Detect the builtin marker
# in the DOS stub so an unconfigured Wine prefix fails with a useful message.
check_wine_dll() {
    local dll=$bin/$1.dll
    # Beside larp.exe, d3d12.dll is the meshemu proxy: the real one is the prefix's.
    [[ $1 != d3d12 && -f $dll ]] || dll=$WINEPREFIX/drive_c/windows/system32/$1.dll
    if [[ ! -f $dll || ! -s $dll || ! -r $dll ]] || ! is_x64_pe "$dll" 2>/dev/null ||
        dd if="$dll" bs=16 skip=4 count=1 status=none | LC_ALL=C grep -aqFx 'Wine builtin DLL'; then
        die "Missing native $1.dll. Configure x64 vkd3d-proton (D3D12, in system32) and DXVK (DXGI) in $WINEPREFIX."
    fi
}

runner_paths() {
    local base
    base=${XDG_DATA_HOME:-$HOME/.local/share}/everclear
    data=$(state_path "${LARP_LINUX_DATA:-${LARP_DATA_DIR:-$base/data}}")
    cache=$(state_path "${LARP_LINUX_CACHE:-${LARP_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/everclear}}")
    runner=${EVERCLEAR_RUNNER:-proton}
    WINEPREFIX=$(state_path "${WINEPREFIX:-$base/$runner}")
    export WINEPREFIX
    [[ $data/ != "$cache/"* && $cache/ != "$data/"* ]] ||
        die 'Choose separate directories for saves and cache.'
    [[ $WINEPREFIX/ != "$cache/"* && $WINEPREFIX/ != "$data/"* &&
       $cache/ != "$WINEPREFIX/"* && $data/ != "$WINEPREFIX/"* ]] ||
        die 'Keep the Wine prefix separate from saves and cache.'
    case $runner in
        proton)
            PROTONPATH=$(find_proton)
            export PROTONPATH GAMEID=${GAMEID:-umu-default}
            command_path=$(type -P umu-run) || die 'Install umu-launcher to provide umu-run.'
            ;;
        wine)
            command_path=$(type -P "${WINE:-wine}") || die 'Install Wine or set WINE to its executable.'
            [[ -d $WINEPREFIX/drive_c && $WINEPREFIX/dosdevices/z: -ef / ]] ||
                die 'Select an initialized 64-bit Wine prefix with a Z: mapping to / using WINEPREFIX.'
            check_wine_dll d3d12
            check_wine_dll d3d12core
            check_wine_dll dxgi
            ;;
        *) die 'EVERCLEAR_RUNNER must be proton or wine.' ;;
    esac
    command_path=$(realpath -s -- "$command_path")
}

preflight() {
    local dxil
    layout
    [[ $(uname -m) == x86_64 ]] || die 'The portable build requires x86-64 Linux.'
    if [[ -r /proc/cpuinfo ]] && ! grep -qw avx2 /proc/cpuinfo; then
        die 'The portable build requires an x86-64-v3 processor with AVX2.'
    fi
    gtx_1080_present ||
        die 'everclear runs only on an NVIDIA GeForce GTX 1080 or GTX 1080 Ti, and none was found.'
    matches_hash "$proxy" "$proxy_sha" ||
        die "Missing or changed meshemu proxy at $proxy. Use the complete everclear package or bash linux/build.sh."
    [[ -d $bin/meshemu ]] || die "Missing $bin/meshemu (the proxy's skip lists and converter)."
    for dxil in "$shaders"/*.dxil; do
        [[ -f $dxil && -s $dxil ]] || die "Missing or empty compiled shaders in $shaders. Extract the full ZIP."
    done
    runner_paths
    if ! matches_hash "$compiler" "$compiler_sha"; then
        [[ ! -e $compiler && ! -L $compiler ]] || die "Unexpected compiler at $compiler. Use a clean everclear folder."
        matches_hash "$WINEPREFIX/drive_c/windows/system32/d3dcompiler_47.dll" "$compiler_sha" ||
            matches_hash "$WINEPREFIX/pfx/drive_c/windows/system32/d3dcompiler_47.dll" "$compiler_sha" ||
            die 'Missing Microsoft shader compiler. Run bash linux/setup.sh --install-compiler.'
    fi
    pascal_notes
}

# Make non-home drives visible inside the Steam runtime container.
expose_paths() {
    local path
    for path in "$@"; do
        case $path in
            /run/media/*) ;; # Removable game libraries, including Steam Deck microSD
            /|/home/*|/usr/*|/run/*|/tmp/*|/nix/*|/etc/*|/dev/*|/sys/*|/proc/*) continue ;;
        esac
        case ":${PRESSURE_VESSEL_FILESYSTEMS_RW:-}:" in *":$path:"*) continue ;; esac
        export PRESSURE_VESSEL_FILESYSTEMS_RW="${PRESSURE_VESSEL_FILESYSTEMS_RW:+$PRESSURE_VESSEL_FILESYSTEMS_RW:}$path"
    done
}
