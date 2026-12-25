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
- otherwise, Sulfat relaunches the requested operation through the standard Windows UAC flow;
- cancelling the UAC prompt cancels that privileged operation, not ordinary application use.

Do not set the whole application manifest to require administrator privileges. The reusable elevation helper is in `Core/WindowsPrivilege.cs`; privileged operation handlers must call it at the point where elevation is required and handle all three results.

## Current stage

The desktop shell includes a local subscription source manager:
- add a source with a display name and HTTP(S) URL;
- validate URL format and reject duplicate source URLs;
- download subscription content over HTTP(S), with a 30-second timeout and a 5 MiB response limit;
- decode common Base64 subscription payloads;
- import VLESS, VMess, Trojan, Shadowsocks, Hysteria2 and TUIC URI links;
- replace profiles belonging to a source only after its response has been downloaded and parsed successfully;
- browse imported server profiles, select one as the active profile, and show that selection on the dashboard;
- generate a sing-box outbound object for supported VLESS, VMess, Trojan, Shadowsocks, Hysteria2 and TUIC profiles;
- validate a selected profile from the server manager without launching the core or changing system networking;
- use a custom Sulfat application icon in Explorer, the taskbar and the window;
- create a Sulfat.lnk desktop shortcut automatically on first launch (without overwriting an existing shortcut);
- retain previously imported profiles when a source update fails;
- persist sources and imported profile records in %LOCALAPPDATA%\Sulfat\data.json.

A refresh of all sources reports per-source errors. Changes are saved atomically; if saving fails, the in-memory profile list and source metadata are rolled back.

## Not implemented yet

This is not yet a functional VPN client. In particular:
- the sing-box generator currently creates an outbound object only; it does not create inbounds or a complete runnable configuration;
- unsupported transport variants and provider-specific subscription formats may be rejected or skipped;
- no core binary is bundled, verified, updated or launched;
- no VPN tunnel, DNS integration, Windows service, firewall changes, or traffic routing is implemented;
- no privileged operation currently invokes the elevation helper; UAC behavior will become active as networking and system integration are implemented;
- the Connect action remains unavailable until the core lifecycle and routing components are implemented and tested.

## Build

Requires the .NET 8 SDK on the build machine. The target Windows PC does not need the .NET Runtime.

powershell -ExecutionPolicy Bypass -File .\Assets\Prepare-Icon.ps1
dotnet restore .\Sulfat.Windows.csproj
dotnet publish .\Sulfat.Windows.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=false -o .\publish

Output: the complete publish directory. Run publish\Sulfat.exe and keep all files in that directory together.
