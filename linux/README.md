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

## GE-Proton on the GTX 1080

- **Driver:** NVIDIA's 590 driver dropped GTX 10 cards, so the 580 branch is the last one
  for them. On Arch that is `nvidia-580xx-dkms` from the AUR (`yay -S nvidia-580xx-dkms`, after
  removing `nvidia`, `nvidia-lts` or `nvidia-dkms`). The launcher notes a missing or older driver.
- **Which Proton:** `run.sh` takes the newest `GE-Proton*` in Steam's `compatibilitytools.d`.
  `PROTONPATH=GE-Proton` has umu-run download and use the newest GE-Proton instead, and
  `PROTONPATH=/path/to/GE-Protonxx-yy` pins one.
- **Newer isn't always faster here:** vkd3d-proton (D3D12 in GE-Proton) recommends NVIDIA's
  595 drivers or newer, which GTX 10 cards can't get. Compare GE-Proton with Proton 10 using the
  Portal: Revolution script below, and pin a GE-Proton version with `PROTONPATH` if an older one is faster.
- **ntsync:** GE-Proton uses it by itself when the kernel has it (6.14 or newer). Load it with
  `sudo modprobe ntsync`, and at every boot with
  `echo ntsync | sudo tee /etc/modules-load.d/ntsync.conf`. `PROTON_NO_NTSYNC=1` turns it off
  for a comparison. The launcher notes when `/dev/ntsync` is missing.
- **Wayland:** `PROTON_ENABLE_WAYLAND=1` uses Wine's Wayland driver instead of XWayland.
- **NVIDIA speed hack:** `EVERCLEAR_NV_SPEEDHACK=1` adds vkd3d-proton's `force_static_cbv`. Its
  authors call it unsafe and say the gain may be small or none, so it is off by default.
- **Shader cache:** players report NVIDIA's driver clearing its shader cache, which brings back
  stutter. Their fix, not documented by NVIDIA, is setting `__GL_SHADER_DISK_CACHE_SIZE=10737418240`
  and `__GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1` for every program (in `/etc/environment`), since
  NVIDIA says a size set for one program is undone by the next one that runs without it.

## Benchmark with Portal: Revolution

`linux/bench-portal.sh` times Portal: Revolution (Steam app 601360) four ways on the GTX 1080
and logs frame times with MangoHud:

- **native:** the game's Linux build, started by Steam with no Proton.
- **ge:** the newest GE-Proton in Steam's `compatibilitytools.d` (or `EVERCLEAR_GE_PROTON`).
- **proton10:** Valve's Proton 10.0 from Steam's Tools (or `EVERCLEAR_PROTON10`).
- **everclear:** GE-Proton with everclear's launcher settings (`DXVK_CONFIG`, `VKD3D_CONFIG`,
  and `force_static_cbv` when `EVERCLEAR_NV_SPEEDHACK=1`). everclear itself runs Xbox titles,
  so this runner measures its Proton settings, not the larp layer.

1. Install MangoHud (`sudo pacman -S mangohud`) and Proton 10.0 (Steam: Library > Tools).
2. In Steam, set the game to any Proton (Properties > Compatibility) and its launch options to
   `/full/path/to/everclear/linux/bench-wrap.sh %command%`. During a benchmark the wrapper swaps
   in each runner's Proton and gives each its own prefix under
   `~/.local/share/everclear/bench-prefixes`; outside one it starts the game unchanged.
3. For repeatable runs, record a demo once: in the game's console, `record bench`, play about
   two minutes, then `stop`. (These are Source engine console commands; check that Strata
   Source keeps them.)
4. Run it from a terminal with Steam open:

```bash
bash linux/bench-portal.sh -- +timedemo bench
bash linux/bench-portal.sh --runners ge,proton10 --runs 5 -- +timedemo bench
```

The Proton runners go first. Before the native runs the script stops and asks you to turn off
Compatibility in Steam; type `s` to skip them. The developers removed the native Linux build in
August 2025, so Steam may have no Linux files for the current version; the script then skips
native and says so. Each run waits `--warmup` seconds (45) for loading, logs `--duration`
seconds (60), then closes the game. It prints the average fps, the 1% and 0.1% lows and the
Proton each run used, then the median per runner, and keeps `results.tsv` and the MangoHud logs
in `~/.local/share/everclear/bench/`.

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
and `bash linux/tests/bench.sh` test the scripts offline.

Credits: the scripts are adapted from PascalVODKA's, which come from XiRIseven (#204) and
LarpCity.
