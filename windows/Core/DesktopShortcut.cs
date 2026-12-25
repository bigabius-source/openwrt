using System.IO;
using System.Diagnostics;
using System.Runtime.InteropServices;

namespace Sulfat.Windows.Core;

public static class DesktopShortcut
{
    public static void EnsureCreated()
    {
        try
        {
            var executable = Environment.ProcessPath;
            if (string.IsNullOrWhiteSpace(executable) || !File.Exists(executable))
                return;

            var desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
            if (string.IsNullOrWhiteSpace(desktop) || !Directory.Exists(desktop))
                return;

            var shortcutPath = Path.Combine(desktop, "Sulfat.lnk");
            if (File.Exists(shortcutPath))
                return;

            var shellType = Type.GetTypeFromProgID("WScript.Shell");
            if (shellType is null)
                return;

            object? shell = null;
            object? shortcut = null;
            try
            {
                shell = Activator.CreateInstance(shellType);
                if (shell is null)
                    return;

                dynamic shellObject = shell;
                shortcut = shellObject.CreateShortcut(shortcutPath);
                dynamic shortcutObject = shortcut;
                shortcutObject.TargetPath = executable;
                shortcutObject.WorkingDirectory = Path.GetDirectoryName(executable) ?? "";
                shortcutObject.Description = "Sulfat — VPN client";
                shortcutObject.IconLocation = executable + ",0";
                shortcutObject.WindowStyle = 1;
                shortcutObject.Save();
            }
            finally
            {
                if (shortcut is not null && Marshal.IsComObject(shortcut))
                    Marshal.FinalReleaseComObject(shortcut);
                if (shell is not null && Marshal.IsComObject(shell))
                    Marshal.FinalReleaseComObject(shell);
            }
        }
        catch
        {
            // Shortcut creation is best-effort and must never prevent the app from starting.
        }
    }
}