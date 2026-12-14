#!/usr/bin/env bash
# Network-free launcher and installer checks. Never run a Windows program.
set -euo pipefail
scripts=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
package="$scratch/Everclear & Games"
game="$scratch/Title %1/game/game_scarlett_master.exe"
mkdir -p "$package"/{linux,shader-replace,meshemu} "$(dirname -- "$game")" "$scratch/bin" "$scratch/Proton"
cp "$scripts"/{common,run,setup,build}.sh "$package/linux/"
touch "$package/larp.exe" "$game" "$scratch/Proton/proton"
printf proxy > "$package/d3d12.dll"
# A GTX 1080 Ti in a fake PCI tree.
mkdir -p "$scratch/pci/0000:01:00.0" "$scratch/pci/0000:00:02.0"
printf '0x10de\n' > "$scratch/pci/0000:01:00.0/vendor"
printf '0x1b06\n' > "$scratch/pci/0000:01:00.0/device"
printf '0x8086\n' > "$scratch/pci/0000:00:02.0/vendor"
printf '0x3e92\n' > "$scratch/pci/0000:00:02.0/device"
export EVERCLEAR_PCI_ROOT="$scratch/pci"
chmod +x "$scratch/Proton/proton"
printf shader > "$package/shader-replace/0123456789abcdef.pixel.dxil"
run=$package/linux/run.sh
setup=$package/linux/setup.sh

# Replace only the pins in the test copy. Exercise both real checksum gates.
cab_hash=$(printf cabinet | sha256sum)
dll_hash=$(printf compiler | sha256sum)
sed -i -E "s/^    compiler_sha=.*/    compiler_sha=${dll_hash%% *}/" "$package/linux/common.sh"
proxy_hash=$(printf proxy | sha256sum)
sed -i -E "s/^    proxy_sha=.*/    proxy_sha=${proxy_hash%% *}/" "$package/linux/common.sh"
sed -i -E "/^matches_hash .*sdk.cab/s/[0-9a-f]{64}/${cab_hash%% *}/" "$setup"
cat > "$scratch/bin/curl" <<'STUB'
#!/usr/bin/env bash
set -eu
while [[ $1 != -o ]]; do shift; done
printf %s "${CAB:-cabinet}" > "$2"
echo downloaded >> "$RECORD.curl"
STUB
cat > "$scratch/bin/cabextract" <<'STUB'
#!/usr/bin/env bash
set -eu
[[ $3 == -F && $5 == -d ]]
printf %s "${DLL:-compiler}" > "$6/$4"
echo extracted >> "$RECORD.extract"
STUB
cat > "$scratch/bin/umu-run" <<'STUB'
#!/usr/bin/env bash
set -eu
printf '%s\0' "$@" > "$RECORD"
printf '%s\n' "$PWD" "$WINEDLLOVERRIDES" "$LARP_DATA_DIR" "$LARP_CACHE_DIR" \
    "$LARP_SHADER_REPLACE" "${PRESSURE_VESSEL_FILESYSTEMS_RW:-}" "${PROTONPATH:-}" \
    "$DXVK_CONFIG" "$LARP_SKIP_SHADOW_MESH" > "$RECORD.env"
printf '%s\n' "${LARP_FSR_PATH:-}" "${LARP_DLSS_PATH:-}" "${LARP_MNK_BINDINGS:-}" > "$RECORD.paths"
exit "${STATUS:-0}"
STUB
cp "$scratch/bin/umu-run" "$scratch/bin/wine"
chmod +x "$scratch/bin/"*
export HOME="$scratch/home" PATH="$scratch/bin:/usr/bin:/bin" RECORD="$scratch/args"
export PROTONPATH="$scratch/Proton" EVERCLEAR_RUNNER=proton WINEPREFIX="$scratch/prefix"
export LARP_LINUX_DATA="$scratch/saves" LARP_LINUX_CACHE="$scratch/cache"
export WINEDLLOVERRIDES='test=n' PRESSURE_VESSEL_FILESYSTEMS_RW='/existing'
unset CARGO_TARGET_DIR WINE LARP_GAME_EXE
cd -- "$scratch"

reject() {
    local expected=$1
    shift
    if "$@" > "$scratch/error" 2>&1; then
        printf 'Unexpected success: %s\n' "$*" >&2
        exit 1
    fi
    grep -Fq -- "$expected" "$scratch/error" || { cat "$scratch/error" >&2; exit 1; }
}

reject 'Missing Microsoft shader compiler' bash "$setup" --check
[[ ! -e $RECORD.curl ]]
compiler=$package/d3dcompiler_47.dll
printf private > "$package/D3DCompiler_47.dll"
reject 'Refusing to replace' bash "$setup" --install-compiler
[[ $(cat "$package/D3DCompiler_47.dll") == private && ! -e $compiler ]]
mv "$package/D3DCompiler_47.dll" "$scratch/original"
ln -s "$scratch/absent" "$compiler"
reject 'Refusing to replace' bash "$setup" --install-compiler
[[ -L $compiler && ! -e $scratch/absent ]]
unlink "$compiler"
reject 'cabinet checksum mismatch' env CAB=bad bash "$setup" --install-compiler
[[ ! -e $compiler && ! -e $RECORD.extract ]]
reject 'Compiler checksum mismatch' env DLL=bad bash "$setup" --install-compiler
[[ ! -e $compiler ]]
bash "$setup" --install-compiler
bash "$setup" --install-compiler
[[ $(cat "$compiler") == compiler && $(wc -l < "$RECORD.curl") == 3 ]]
if compgen -G "$package/.everclear-compiler.*" >/dev/null; then exit 1; fi

# Only a GTX 1080 / 1080 Ti, and only with the meshemu proxy beside larp.exe.
printf '0x1b81\n' > "$scratch/pci/0000:01:00.0/device"
reject 'GTX 1080 or GTX 1080 Ti' bash "$setup" --check
printf '0x1b80\n' > "$scratch/pci/0000:01:00.0/device"
bash "$setup" --check
printf other > "$package/d3d12.dll"
reject 'meshemu proxy' bash "$setup" --check
printf proxy > "$package/d3d12.dll"
rmdir "$package/meshemu"
reject 'meshemu' bash "$setup" --check
mkdir "$package/meshemu"

bash "$setup" --check
steam=$HOME/.local/share/Steam
mkdir -p "$steam"/compatibilitytools.d/{GE-Proton11-9,GE-Proton11-17} "$steam/steamapps/common/Proton - Experimental"
for path in "$steam"/compatibilitytools.d/* "$steam/steamapps/common/Proton - Experimental"; do
    cp "$PROTONPATH/proton" "$path/proton"
done
env -u PROTONPATH bash "$run" --print-env --config > "$scratch/discovered"
grep -Fxq "PROTONPATH=$steam/compatibilitytools.d/GE-Proton11-17" "$scratch/discovered"
bash "$run" --print-env "$game" > "$scratch/env"
grep -Fq 'LARP_SHADER_REPLACE=Z:' "$scratch/env"
grep -Fxq 'VKD3D_CONFIG=pipeline_library_app_cache' "$scratch/env"
EVERCLEAR_NV_SPEEDHACK=1 bash "$run" --print-env "$game" > "$scratch/env"
grep -Fxq 'VKD3D_CONFIG=pipeline_library_app_cache,force_static_cbv' "$scratch/env"
PROTONPATH=GE-Proton bash "$run" --print-env --config > "$scratch/env"
grep -Fxq 'PROTONPATH=GE-Proton' "$scratch/env"
# The Pascal notes: driver branch and ntsync. They never stop a launch.
printf 'NVRM version: NVIDIA UNIX x86_64 Kernel Module  575.64.05  Tue Jul 1 2025\n' > "$scratch/nvver"
EVERCLEAR_NVIDIA_VERSION="$scratch/nvver" EVERCLEAR_NTSYNC_DEV="$scratch/absent" \
    bash "$run" --print-env --config > /dev/null 2> "$scratch/notes"
grep -Fq 'driver 575 is older than 580' "$scratch/notes"
grep -Fq 'modprobe ntsync' "$scratch/notes"
printf 'NVRM version: NVIDIA UNIX x86_64 Kernel Module  580.105.08  Wed Oct 29 2025\n' > "$scratch/nvver"
EVERCLEAR_NVIDIA_VERSION="$scratch/nvver" EVERCLEAR_NTSYNC_DEV="$scratch/nvver" \
    bash "$run" --print-env --config > /dev/null 2> "$scratch/notes"
[[ ! -s $scratch/notes ]] || { cat "$scratch/notes"; exit 1; }
reject 'Do not forward --execute' bash "$run" --dry-run "$game" -- --console series-s --execute
reject 'Do not forward --execute' bash "$run" --dry-run "$game" -- --execute=true
reject 'missing or unreadable' bash "$run" "$scratch/absent"
reject 'PROTONPATH' env PROTONPATH="$scratch/absent" bash "$run" --config
reject 'separate directories' env LARP_LINUX_CACHE="$LARP_LINUX_DATA/cache" bash "$setup"
reject 'absolute Linux path' env WINEPREFIX=relative bash "$setup"
truncate -s 0 "$package"/shader-replace/*.dxil
reject 'compiled shaders' bash "$setup"
printf shader > "$package/shader-replace/0123456789abcdef.pixel.dxil"
[[ ! -e $RECORD && ! -e $LARP_LINUX_DATA && ! -e $WINEPREFIX && ! -e $LARP_LINUX_CACHE ]]

bash "$run" --dry-run 'Title %1' -- --console series-s -- --execute 'literal $HOME'
mapfile -d '' -t args < "$RECORD"
[[ ${#args[@]} == 8 && ${args[0]} == "Z:${package//\//\\}\\larp.exe" && ${args[1]} == run ]]
[[ ${args[2]} == "Z:${game//\//\\}" && ${args[3]} == --console && ${args[4]} == series-s ]]
[[ ${args[5]} == -- && ${args[6]} == --execute && ${args[7]} == "literal \$HOME" ]]
grep -Fxq "$LARP_LINUX_DATA" "$RECORD.env"
grep -Fxq 'test=n;d3d12=n,b;d3dcompiler_47=n' "$RECORD.env"
grep -Fxq 'dxgi.hideNvidiaGpu = False' "$RECORD.env"
grep -Fxq far "$RECORD.env"
grep -Fq '/existing' "$RECORD.env"
rc=0
STATUS=17 LARP_GAME_EXE="$game" bash "$run" || rc=$?
[[ $rc == 17 ]]
mapfile -d '' -t args < "$RECORD"
[[ ${#args[@]} == 4 && ${args[3]} == --execute ]]

# Absolute Linux overrides pass through the same Z: mapping as the game.
# The paths need not exist for --print-env. No access to /run/media is needed.
LARP_FSR_PATH='/run/media/deck/External Drive/fsr' LARP_DLSS_PATH='C:\native\dlss' \
    LARP_MNK_BINDINGS="$scratch/my keys.ini" bash "$run" --config
grep -Fxq 'Z:\run\media\deck\External Drive\fsr' "$RECORD.paths"
grep -Fxq 'C:\native\dlss' "$RECORD.paths"
grep -Fxq "Z:${scratch//\//\\}\\my keys.ini" "$RECORD.paths"
grep -Fq '/run/media/deck/External Drive/fsr' "$RECORD.env"

# Also exercise a Linux source checkout with a custom Cargo target directory.
touch "$package/.larp-root"
ln -s "$package" "$scratch/checkout"
reject 'outside the checkout' env LARP_LINUX_DATA="$scratch/checkout/saves" bash "$setup"
export CARGO_TARGET_DIR="$scratch/custom target"
bin=$CARGO_TARGET_DIR/x86_64-pc-windows-msvc/release
mkdir -p "$bin" "$package/target"
mv "$package/larp.exe" "$compiler" "$package/d3d12.dll" "$package/meshemu" "$bin/"
mv "$package/shader-replace" "$package/target/"
bash "$run" --config
mapfile -d '' -t args < "$RECORD"
[[ ${#args[@]} == 2 && ${args[0]} == "Z:${bin//\//\\}\\larp.exe" && ${args[1]} == config ]]

export EVERCLEAR_RUNNER=wine
reject 'initialized 64-bit' bash "$setup"
mkdir -p "$WINEPREFIX"/{drive_c,dosdevices}
ln -s / "$WINEPREFIX/dosdevices/z:"
sys32=$WINEPREFIX/drive_c/windows/system32
mkdir -p "$sys32"
printf '%064dWine builtin DLL' 0 > "$sys32/d3d12.dll"
reject 'Missing native d3d12.dll' bash "$setup"
# Synthetic PE headers only. No executable or vendor DLL is needed.
fake_pe() {
    printf 'MZ%058d\x80\0\0\0%-64sPE\0\0%b%018d\x0b\x02' 0 "$1" "$2" 0
}
fake_pe '' '\x4c\x01' > "$sys32/d3d12.dll"
reject 'Missing native d3d12.dll' bash "$setup"
fake_pe 'Wine builtin DLL' '\x64\x86' > "$sys32/d3d12.dll"
reject 'Missing native d3d12.dll' bash "$setup"
fake_pe '' '\x64\x86' > "$sys32/d3d12.dll"
for dll in d3d12core dxgi; do fake_pe '' '\x64\x86' > "$bin/$dll.dll"; done
bash "$run" --config
grep -Fxq 'test=n;d3d12core,dxgi=n;d3d12=n,b;d3dcompiler_47=n' "$RECORD.env"

# The source helper must check prerequisites without installing a toolchain
# or invoking Cargo. A real build must pass an absolute compiler path.
printf '[toolchain]\nchannel = "1.98.1"\n' > "$package/rust-toolchain.toml"
for tool in cargo-xwin clang-cl llvm-lib lld-link dxc; do
    ln -s /bin/true "$scratch/bin/$tool"
done
cat > "$scratch/bin/rustup" <<'STUB'
#!/usr/bin/env bash
set -eu
[[ $* == 'target list --installed --toolchain 1.98.1' && $RUSTUP_AUTO_INSTALL == 0 ]] || exit 1
echo x86_64-pc-windows-msvc
STUB
cat > "$scratch/bin/cargo" <<'STUB'
#!/usr/bin/env bash
set -eu
[[ $DXC == /* && $RUSTUP_TOOLCHAIN == 1.98.1 ]] || exit 1
printf '%s\n' "$*" > "$RECORD.cargo"
STUB
chmod +x "$scratch/bin/"{rustup,cargo}
unset RUSTUP_TOOLCHAIN DXC
build=$package/linux/build.sh
reject 'Cannot run DXC' env DXC=/bin/false bash "$build" --check-deps
bash "$build" --check-deps
[[ ! -e $RECORD.cargo ]]
mm=$package/third-party/meshemu
mkdir -p "$mm/meshemu/tools"
printf proxy > "$mm/d3d12.dll"
printf 'ambient=6\n' > "$package/ambient-live.txt"
touch "$mm/meshemu/skip.txt" "$mm/meshemu/tools/"{meshemu-conv.exe,dxcompiler.dll,meshemu-conv-licenses.txt}
bash "$build"
[[ -f $bin/d3d12.dll && -f $bin/ambient-live.txt && -f $bin/meshemu/skip.txt && -f $bin/tools/meshemu-conv.exe ]]
grep -Fxq 'xwin build --locked --release --target x86_64-pc-windows-msvc -p larp' "$RECORD.cargo"
echo 'Linux launcher checks passed.'
