// SPDX-License-Identifier: GPL-2.0-only
using Avalonia;

namespace AmericasLauncher;

internal static class Program
{
    [STAThread]
    public static int Main(string[] args)
    {
        // Started by the self-updater: wait for the old version to exit, then delete the files it left behind.
        Services.LauncherUpdateService.FinishUpdate(args);
        return BuildAvaloniaApp().StartWithClassicDesktopLifetime(args);
    }

    public static AppBuilder BuildAvaloniaApp() =>
        AppBuilder.Configure<App>().UsePlatformDetect().LogToTrace()
            // Drop-downs and menus are drawn inside the window: native popup windows misplace, overlap and stay open on XWayland.
            .With(new X11PlatformOptions { OverlayPopups = true })
            // Segoe UI like the Windows build; else Selawik, its open metric-compatible stand-in.
            .With(new FontManagerOptions { DefaultFamilyName = UiFont });

    public const string UiFont = "Segoe UI, avares://AmericasLauncher/assets/fonts#Selawik";
}
