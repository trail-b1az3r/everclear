// SPDX-License-Identifier: GPL-2.0-only
using AmericasLauncher.Models;

namespace AmericasLauncher;

// The Larpcity binding recorder (Avalonia): the next key or mouse button pressed becomes the binding.
public partial class MainWindow
{
    private static partial Button BindingRecorder(string caption, string hint, Action<string> captured)
    {
        var record = new Button
        {
            Content = caption, ToolTip = hint + " Press a key or mouse button. Esc cancels.",
            Margin = new Thickness(0, 0, 4, 0), Padding = new Thickness(6, 2, 6, 2)
        };
        TopLevel? top = null;

        void Finish(string? token = null)
        {
            record.Content = caption;
            top?.RemoveHandler(InputElement.KeyDownEvent, OnKeyDown);
            top?.RemoveHandler(InputElement.PointerPressedEvent, OnPointerPressed);
            top = null;
            if (token != null) captured(token);
        }

        void OnKeyDown(object? sender, KeyEventArgs e)
        {
            e.Handled = true;
            if (e.Key == Key.Escape) { Finish(); return; }
            var vk = WindowsVirtualKey(e.Key);
            if (vk > 0) Finish(LarpCityBindings.Token(vk));
        }

        void OnPointerPressed(object? sender, PointerPressedEventArgs e)
        {
            e.Handled = true;
            Finish(e.GetCurrentPoint(record).Properties.PointerUpdateKind switch
            {
                PointerUpdateKind.LeftButtonPressed => "MOUSE1",
                PointerUpdateKind.RightButtonPressed => "MOUSE2",
                PointerUpdateKind.MiddleButtonPressed => "MOUSE3",
                PointerUpdateKind.XButton1Pressed => "MOUSE4",
                PointerUpdateKind.XButton2Pressed => "MOUSE5",
                _ => null
            });
        }

        record.Click += (_, _) =>
        {
            if (top != null || TopLevel.GetTopLevel(record) is not { } level) return;
            top = level;
            record.Focus();
            record.Content = "Press input…";
            level.AddHandler(InputElement.KeyDownEvent, OnKeyDown, RoutingStrategies.Tunnel);
            level.AddHandler(InputElement.PointerPressedEvent, OnPointerPressed, RoutingStrategies.Tunnel);
        };
        record.LostFocus += (_, _) => Finish();
        record.Unloaded += (_, _) => Finish();
        return record;
    }

    /// <summary>The Windows virtual-key code controls.ini names the key by, or 0 for a key it has no name for.</summary>
    private static int WindowsVirtualKey(Key key) => key switch
    {
        >= Key.A and <= Key.Z => 'A' + (key - Key.A),
        >= Key.D0 and <= Key.D9 => '0' + (key - Key.D0),
        >= Key.NumPad0 and <= Key.NumPad9 => 0x60 + (key - Key.NumPad0),
        >= Key.F1 and <= Key.F12 => 0x70 + (key - Key.F1),
        Key.Space => 0x20,
        Key.LeftShift => 0xA0, Key.RightShift => 0xA1,
        Key.LeftCtrl => 0xA2, Key.RightCtrl => 0xA3,
        Key.LeftAlt => 0xA4, Key.RightAlt => 0xA5,
        Key.Tab => 0x09, Key.Enter => 0x0D, Key.Back => 0x08, Key.CapsLock => 0x14,
        Key.Up => 0x26, Key.Down => 0x28, Key.Left => 0x25, Key.Right => 0x27,
        Key.Insert => 0x2D, Key.Delete => 0x2E, Key.Home => 0x24, Key.End => 0x23,
        Key.PageUp => 0x21, Key.PageDown => 0x22,
        Key.Multiply => 0x6A, Key.Add => 0x6B, Key.Subtract => 0x6D, Key.Decimal => 0x6E, Key.Divide => 0x6F,
        Key.OemMinus => 0xBD, Key.OemPlus => 0xBB, Key.OemComma => 0xBC, Key.OemPeriod => 0xBE,
        Key.OemQuestion => 0xBF, Key.OemSemicolon => 0xBA, Key.OemOpenBrackets => 0xDB,
        Key.OemCloseBrackets => 0xDD, Key.OemPipe => 0xDC, Key.OemTilde => 0xC0, Key.OemQuotes => 0xDE,
        _ => 0
    };
}
