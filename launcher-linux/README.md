# Americas Launcher for Linux (everclear edition)

A copy of [isaac-btw/AmericasLauncher-linux](https://github.com/isaac-btw/AmericasLauncher-linux)
(Avalonia / .NET, GPL-3.0; maintained there by crypticcfrost and contributors), carried here with two
extra runners in `src/AmericasLauncher/Data/runners.json`:

- **everclear**: this repository (VODKA v0.7.6 + the PascalVODKA GTX 10 line).
- **PascalVODKA (GTX 10)**: [CheatoOfficial/pascalvodka](https://github.com/CheatoOfficial/pascalvodka).

Each is built from source with cargo-xwin (as the launcher does for every runner), the meshemu proxy
(`third-party/meshemu`) is copied beside `vodka.exe`, and the runner's **Recommended settings** carry the
Pascal profile from `Run-Pascal.cmd` plus `WINEDLLOVERRIDES=d3d12=n,b` and
`DXVK_CONFIG=dxgi.hideNvidiaGpu = False`. Apply them on the runner's page, pick your game `.exe`, then Play
(umu-launcher + GE-Proton, in the launcher's own prefix). Your own copy of the title is required.

```bash
dotnet run --project launcher-linux/src/AmericasLauncher.Linux
bash launcher-linux/packaging/linux/build.sh 1.0.0   # tar.gz and AppImage in launcher-linux/dist
```

Both get the Vodka runner's features: the Vodka console (Series S/X) and resolution buttons, the Runtime page
(SHA-256-checked downloads into their own folder), the local shader folder, the data/cache/mods folders and the shader
fix before a build (`RunnerService.IsVodkaFamily`).

Not compiled or run in this repository's CI yet. For the VODKA-native Tauri launcher see `launcher/`.
