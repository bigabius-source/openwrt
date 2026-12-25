# Sulfat for Windows

A new, standalone Windows client. This project is implemented independently and does not reuse the source tree of the existing Hiddify Windows client.

## Windows build and deployment

The current target is **Windows x64 (win-x64)**. The application is published as a self-contained .NET 8 desktop application folder:
- .NET 8 runtime files are included, so the target PC does not need a separately installed .NET Runtime;
- Sulfat.exe and its required DLL/native runtime files are kept together in the application folder;
- native libraries are not bundled for extraction from a single-file executable, so the app does not unpack its runtime into %TEMP%;
- application data is stored separately in %LOCALAPPDATA%\Sulfat\data.json;
- the GitHub Actions artifact contains the published application folder; it is not an installer or a portable ZIP package.

Keep the published files together when moving or installing the application. Do not copy only Sulfat.exe.

## Windows administrator permissions

Sulfat must run normally without requesting administrator rights for everyday UI, subscription, and profile-management tasks. Privileged networking or system-wide operations will request elevation only when they are actually needed:
- if Sulfat is already running with an elevated administrator token, the operation continues without a second UAC prompt;
- otherwise, Hiddify Core installs/starts its own Windows admin background service through the bundled `HiddifyAdmin.exe` and the standard UAC prompt;
- the service is Hiddify's own `HiddifyAdminBG`, not a separate Sulfat service; cancelling UAC cancels the VPN connection, not ordinary application use.

Do not set the whole application manifest to require administrator privileges. The reusable elevation helper is in `Core/WindowsPrivilege.cs`; privileged operation handlers must call it at the point where elevation is required and handle all three results.

## Hiddify Core runtime

The Windows build now pins **Hiddify Core 6.2.1** from the official release asset `hiddify-lib-windows-amd64.tar.gz`. GitHub Actions verifies the archive SHA-256 before extracting the native runtime files into the application folder. The core is not downloaded dynamically by the installed app.

The integration target is Hiddify Core's versioned gRPC API (mTLS on loopback), not a separately generated upstream sing-box configuration. The Core owns profile parsing, protocol support, configuration generation and connection lifecycle. Its Windows admin background service is used for operations that require elevation.

## Current stage

The desktop shell includes a local subscription source manager:
- add a source with a display name and HTTP(S) URL;
- validate URL format and reject duplicate source URLs;
- download subscription content over HTTP(S), with a 30-second timeout and a 5 MiB response limit;
- decode common Base64 subscription payloads;
- import VLESS, VMess, Trojan, Shadowsocks, Hysteria2 and TUIC URI links;
- replace profiles belonging to a source only after its response has been downloaded and parsed successfully;
- browse imported server profiles, select one as the active profile, and show that selection on the dashboard;
- use Hiddify Core 6.2.1 as the authoritative parser for the selected profile after the local Core API starts; the legacy URI parser remains only for displaying imported server metadata;
- start the VPN from the dashboard through `Core.Parse`, `NeedAdminBgService` and `EnsureAdminBgService`; when required, the bundled Hiddify admin background service receives the parsed profile and TUN settings, and Sulfat verifies its gRPC status;
- stop a VPN connection through the Hiddify admin background service; when the current process is already elevated and the service is not required, use the foreground Core lifecycle;
- validate a selected profile from the server manager without launching the core or changing system networking;
- use a custom Sulfat application icon in Explorer, the taskbar and the window;
- create a Sulfat.lnk desktop shortcut automatically on first launch (without overwriting an existing shortcut);
- retain previously imported profiles when a source update fails;
- persist sources and imported profile records in %LOCALAPPDATA%\Sulfat\data.json.

A refresh of all sources reports per-source errors. Changes are saved atomically; if saving fails, the in-memory profile list and source metadata are rolled back.

## Not implemented yet

This is not yet a functional VPN client. In particular:
- the old standalone sing-box config-generation path has been removed; the app must use Hiddify Core's parser and gRPC lifecycle API;
- unsupported transport variants and provider-specific subscription formats may be rejected or skipped;
- Hiddify Core 6.2.1 is bundled and its release archive is SHA-256 verified; startup initializes the native Core frontend, authenticates to its loopback gRPC API with mTLS, verifies the reported Core version and validates the selected profile with `Core.Parse`;
- the dashboard Connect/Disconnect action is wired to the Core and admin background-service lifecycle; it uses the service when TUN needs elevation, or starts TUN in the foreground Core if the app is already elevated; CI verifies compilation and the complete native runtime bundle, but an actual VPN/TUN connection still needs testing on Windows 10/11 x64;
- the dashboard monitors the admin service while connected and reports a stopped/unresponsive service; automatic recovery/reconnection and live traffic statistics are not implemented yet;
- DNS and routing settings still use explicit initial Hiddify defaults; their dedicated Sulfat UI and the full mapping of Sulfat routing modes are not implemented;
- firewall/kill-switch options and safe recovery behavior have not been exposed or tested in Sulfat yet.

## Build

Requires the .NET 8 SDK on the build machine. The target Windows PC does not need the .NET Runtime.

powershell -ExecutionPolicy Bypass -File .\Assets\Prepare-Icon.ps1
dotnet restore .\Sulfat.Windows.csproj
dotnet publish .\Sulfat.Windows.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=false -o .\publish

Output: the complete publish directory. Run publish\Sulfat.exe and keep all files in that directory together.
