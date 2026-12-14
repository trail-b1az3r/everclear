# everclear on Linux

everclear runs the Windows `larp.exe` through Proton (via umu-launcher) or a Wine
prefix, with vkd3d-proton for D3D12. It runs only on an **NVIDIA GeForce GTX 1080 or
GTX 1080 Ti**, with the NVIDIA proprietary driver.

## What you need

- x86-64 CPU with AVX2, the NVIDIA driver, and a working 64-bit Vulkan
  (`vulkaninfo --summary` should list the GTX 1080 / 1080 Ti).
- Bash, coreutils, curl, cabextract and umu-launcher (on Arch: `umu-launcher` from the
  AUR, e.g. `yay -S umu-launcher`).
- GE-Proton or Proton Experimental. The scripts look in the usual Steam folders; set
  `PROTONPATH` to pick one.
- Your own copy of the title (`game_scarlett_master.exe`).

## Run it

From the extracted `everclear` folder (or a source checkout after `linux/build.sh`):

```bash
bash linux/setup.sh --install-compiler   # once: Microsoft's d3dcompiler_47.dll, checksum-verified
bash linux/setup.sh --check              # card, proxy, shaders and runner
bash linux/run.sh --dry-run "/path/to/title"
bash linux/run.sh "/path/to/title"       # only this one starts the game
```

`--install-compiler` downloads the x64 shader compiler from Microsoft's Windows SDK;
review the Windows SDK license for your use first. Put larp options after `--`, for
example `bash linux/run.sh "/path/to/title" -- --console series-s`.
`bash linux/run.sh --print-env "/path/to/title"` shows what would run without starting
anything.

## What the scripts set up

- **The meshemu proxy:** `d3d12.dll` beside `larp.exe` (checked by its SHA-256) is loaded
  with `WINEDLLOVERRIDES=d3d12=n,b` and forwards to the prefix's vkd3d-proton. Its
  `meshemu/` folder (skip lists and the converter) must stay beside it.
- **The card check:** DXVK reports NVIDIA cards as AMD by default, so the scripts set
  `DXVK_CONFIG="dxgi.hideNvidiaGpu = False"`; the layer checks the PCI ids and falls
  back to the card's name.
- **The Pascal profile** (from PascalVODKA's `Run-Pascal.cmd`): `LARP_AMBIENT=0.8`,
  `LARP_AMBIENT_ASIDE=1`, `LARP_SKIP_SHADOW_MESH=far` and `LARP_AMBIENT_LIVE` pointing at
  `ambient-live.txt` (edit it while the game runs). Set any of them yourself to override.
- Ray tracing is off on these cards; the layer makes the ray sites miss by itself. If
  night scenes go black around lights, look for `passed over` in the log: a missing
  `shader-replace/rt-miss/` file drops its pass.

## Paths

Saves go to `~/.local/share/everclear/data`, the prefix to `~/.local/share/everclear/proton`
(or `wine`), and the cache to `~/.cache/everclear`. Override with `LARP_LINUX_DATA`,
`LARP_LINUX_CACHE` and `WINEPREFIX` (absolute paths). `LARP_GAME_EXE` remembers the game.

## Plain Wine instead of Proton

```bash
export EVERCLEAR_RUNNER=wine WINEPREFIX="$HOME/.local/share/everclear/wine"
```

The prefix needs x64 vkd3d-proton (`d3d12.dll`, `d3d12core.dll`) in `system32` and DXVK's
`dxgi.dll` (in `system32` or beside `larp.exe`). Do not put vkd3d-proton's `d3d12.dll`
beside `larp.exe`: that place is the proxy's.

## Build from source on Linux

`bash linux/build.sh` cross-builds `larp.exe` with
[cargo-xwin](https://github.com/rust-cross/cargo-xwin), LLVM (`clang-cl`, `llvm-lib`,
`lld-link`) and the Linux [DirectX Shader Compiler](https://github.com/microsoft/DirectXShaderCompiler/releases)
(`DXC=/path/to/dxc`). cargo-xwin downloads Microsoft's SDK and CRT on first use, under
Microsoft's license terms; review them first. It needs the Rust target:
`rustup toolchain install 1.98.1 --profile minimal --target x86_64-pc-windows-msvc`.

```bash
bash linux/build.sh --check-deps
bash linux/build.sh
```

The output goes to `target/x86_64-pc-windows-msvc/release/` (with the proxy, `meshemu/`
and `ambient-live.txt` copied beside `larp.exe`) and the shaders to `target/shader-replace/`.
Run the same setup and run commands from the checkout root. `bash linux/tests/launcher.sh`
tests the scripts offline.

Credits: the scripts are adapted from PascalVODKA's, which come from XiRIseven (#204) and
LarpCity.
