using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Security.Principal;

namespace Sulfat.Windows.Core;

public enum ElevationResult
{
    AlreadyElevated,
    Relaunched,
    Cancelled
}

/// <summary>
/// Keeps the desktop app unelevated by default and requests UAC only when a
/// specific system operation needs administrator rights.
/// </summary>
public static class WindowsPrivilege
{
    public static bool IsElevated
    {
        get
        {
            using var identity = WindowsIdentity.GetCurrent();
            return new WindowsPrincipal(identity).IsInRole(WindowsBuiltInRole.Administrator);
        }
    }

    /// <summary>
    /// Continue in the current process when it is already elevated; otherwise
    /// relaunch the same executable with the supplied operation arguments and
    /// trigger the standard Windows UAC consent/credential prompt.
    /// The caller should stop the current operation after Relaunched or Cancelled.
    /// </summary>
    public static ElevationResult RelaunchIfNeeded(IEnumerable<string> arguments)
    {
        if (IsElevated)
            return ElevationResult.AlreadyElevated;

        var executablePath = Environment.ProcessPath;
        if (string.IsNullOrWhiteSpace(executablePath))
            throw new InvalidOperationException("Не удалось определить путь к Sulfat.exe.");

        var startInfo = new ProcessStartInfo
        {
            FileName = executablePath,
            WorkingDirectory = Path.GetDirectoryName(executablePath) ?? Environment.CurrentDirectory,
            UseShellExecute = true,
            Verb = "runas"
        };

        foreach (var argument in arguments)
            startInfo.ArgumentList.Add(argument);

        try
        {
            Process.Start(startInfo);
            return ElevationResult.Relaunched;
        }
        catch (Win32Exception ex) when (ex.NativeErrorCode == 1223)
        {
            return ElevationResult.Cancelled;
        }
    }
}
