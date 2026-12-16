# everclear

**VODKA v0.7.6 with PascalVODKA's GTX 10 (Pascal) line, for Linux.** everclear merges
[skuza-oss/vodka](https://github.com/skuza-oss/vodka) v0.7.6 with
[CheatoOfficial/pascalvodka](https://github.com/CheatoOfficial/pascalvodka) (its GTX 1080 /
1080 Ti work: the meshemu mesh-shader proxy, ray-miss lighting, the ambient stand-in and
the Pascal stability fixes) and runs the Windows runtime on Linux through Proton or Wine
with vkd3d-proton. It ships VODKA's **native Linux launcher** (`vodka-launcher`, a Tauri
app) for choosing the game `.exe`, the runner and prefix, preparing shaders and playing.

It runs the title from a copy you own. No game files are included.

## Run it

```bash
bash linux/build-native.sh        # builds the native launcher (needs pnpm, WebKitGTK 4.1)
./launcher/src-tauri/target/release/larp-launcher
```

or from the terminal, with the extracted release:

```bash
bash linux/setup.sh --install-compiler
bash linux/setup.sh --check
bash linux/run.sh "/path/to/your/title"
```

Full steps: [linux/README.md](linux/README.md). When the meshemu proxy (`d3d12.dll` and
`meshemu/`) sits beside `vodka.exe`, `linux/run.sh` loads it (`d3d12=n,b`), sets
`dxgi.hideNvidiaGpu = False` and applies the Pascal profile from `Run-Pascal.cmd`
(`LARP_AMBIENT`, `LARP_SKIP_PIPELINES`, `LARP_HITCH_MS` ...); every value can be overridden
from the environment.

GTX 10 cards need NVIDIA's 580 driver branch (`nvidia-580xx-dkms` on Arch). GE-Proton
settings for the GTX 1080 and a Portal: Revolution benchmark are in
[linux/README.md](linux/README.md#ge-proton-on-the-gtx-1080).

## Americas Launcher for Linux

`launcher-linux/` carries [AmericasLauncher-linux](https://github.com/isaac-btw/AmericasLauncher-linux)
with **everclear** and **PascalVODKA (GTX 10)** added as runners; see
[launcher-linux/README.md](launcher-linux/README.md). VODKA's own native launcher is in `launcher/`.

## Status

This build is merged but **not yet compiled or run here**: CI (`Build everclear`) builds
`vodka.exe`; the merge of upstream v0.7.6 into the Pascal line had to be resolved by hand
(`CHANGELOG.md` 0.9.1). Unlike earlier everclear builds, the card is no longer restricted to
the GTX 1080 / 1080 Ti. Please report what you see, with runner, driver and logs.

## License

GNU GPL v3.0 ([LICENSE](LICENSE)); a derivative of VODKA, PascalVODKA, amer and larp. See
[CREDITS.md](CREDITS.md). Pascal's own README is in [docs/](docs/).
