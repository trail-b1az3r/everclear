# everclear

**AMER for the GTX 1080 and GTX 1080 Ti, on Linux.** everclear is a fork of
[MorizBrasco/amer](https://github.com/MorizBrasco/amer) (itself a fork of
[larpcity/larp](https://github.com/larpcity/larp), an Xbox Series compatibility layer)
that carries the GTX 10 (Pascal) support of
[CheatoOfficial/pascalvodka](https://github.com/CheatoOfficial/pascalvodka) and runs
on Linux through Proton or Wine with vkd3d-proton.

It runs the title from a copy you own. No game files are included.

## What it supports

- **Cards:** NVIDIA GeForce **GTX 1080** and **GTX 1080 Ti** only. Any other card is
  refused at startup (and by `linux/setup.sh --check`). Use amer or LarpCity's builds
  for other cards.
- **OS:** x86-64 Linux with an AVX2 CPU, the NVIDIA proprietary driver, and
  GE-Proton / Proton Experimental through umu-launcher (or a Wine prefix with
  vkd3d-proton and DXVK).

### Why Proton and not a native Linux binary

The layer is a D3D12 renderer (about 170,000 lines in `larp-gpu`) with a Windows PE
loader and Windows HLE underneath. A truly native Linux build would mean rewriting the
GPU backend for Vulkan and the loader for Linux, so everclear does what PascalVODKA and
LarpCity do on Linux: it builds the Windows `larp.exe` and runs it through Proton, where
vkd3d-proton turns D3D12 into Vulkan on your card.

## What is different from amer

Ported from PascalVODKA (commits `e99ea69`, `c9ea157`, `10a254a`):

- **Mesh-shader emulation (meshemu):** Pascal has no mesh shaders. The meshemu proxy
  `d3d12.dll` (from cicicitroen's pascal-gtx10 pack) sits beside `larp.exe` and turns
  the title's mesh draws into vertex draws, with corner batches and the pack's skip lists.
- **Ray misses instead of dropped passes:** Pascal has no DXR 1.1. The substituted
  ray-query sites miss (`LARP_RT_MISS`, set automatically on these cards), and the
  local-light shadow passes use miss forms (`shader-replace/rt-miss/`), so their passes
  still run. `LARP_SOFT_RT=1` keeps each program's BVH walk on the shader cores instead.
- **Ambient stand-in** for the indirect light the misses leave, tuned live in
  `ambient-live.txt`.
- **Pascal stability fixes:** the TEX LAYOUT hang skip, NaN scrub (`LARP_NAN_SCRUB`),
  `LARP_LEAVE_OUT`, `LARP_ASYNC_MESH`, the far-cascade shadow skip, `LARP_HITCH_MS`.
- **The startup checks** allow a GTX 1080 / 1080 Ti without mesh shaders (with the
  proxy present), barycentrics or DXR, and refuse every other card.

## Get it running

Download `everclear-linux.tar.gz` from this repository's Actions (the **Build
everclear** workflow) or build it yourself (below), then follow
[linux/README.md](linux/README.md). In short:

```bash
tar -xzf everclear-linux.tar.gz && cd everclear
bash linux/setup.sh --install-compiler
bash linux/setup.sh --check
bash linux/run.sh "/path/to/your/title"
```

GTX 10 cards need NVIDIA's 580 driver branch (`nvidia-580xx-dkms` on Arch). The GE-Proton
settings that matter for the GTX 1080, and a Portal: Revolution benchmark for comparing them,
are in [linux/README.md](linux/README.md#ge-proton-on-the-gtx-1080).

## Building from source

On Windows (what the CI does): Rust 1.98.1, MSVC and the Windows SDK (its `dxc.exe`
compiles the shader replacements).

```powershell
$env:RUSTFLAGS = "-C target-cpu=x86-64-v3"
cargo build --release --bin larp
```

On Linux, `bash linux/build.sh` cross-builds with cargo-xwin and the Linux DXC; see
[linux/README.md](linux/README.md).

## Status

The code compiles; it has **not been run on a GTX 1080 or 1080 Ti yet**. The meshemu
proxy has been used on Windows by PascalVODKA; using it under Proton (loaded as
`d3d12=n,b` and forwarding to vkd3d-proton) is untested. Please report what you see,
with the runner, driver and terminal output.

## License

GNU GPL v3.0 ([LICENSE](LICENSE)). A modified derivative of amer, larp, VODKA and
PascalVODKA; see [CREDITS.md](CREDITS.md). amer's own README is kept in
[docs/amer-README.md](docs/amer-README.md).
