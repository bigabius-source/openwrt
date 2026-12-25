# Sulfat for Windows

A new, standalone Windows client. This project is implemented independently and does not reuse the source tree of the existing Hiddify Windows client.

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
- create a `Sulfat.lnk` desktop shortcut automatically on first launch (without overwriting an existing shortcut);
- retain previously imported profiles when a source update fails;
- persist sources and imported profile records in `%LOCALAPPDATA%\\Sulfat\\data.json`.

A refresh of all sources reports per-source errors. Changes are saved atomically; if saving fails, the in-memory profile list and source metadata are rolled back.

## Not implemented yet

This is not yet a functional VPN client. In particular:
- the sing-box generator currently creates an outbound object only; it does not create inbounds or a complete runnable configuration;
- unsupported transport variants and provider-specific subscription formats may be rejected or skipped;
- no core binary is bundled, verified, updated or launched;
- no VPN tunnel, DNS integration, Windows service, firewall changes, or traffic routing is implemented;
- the Connect action remains unavailable until the core lifecycle and routing components are implemented and tested.

## Build

Requires the .NET 8 SDK on Windows:

```powershell
powershell -ExecutionPolicy Bypass -File .\\Assets\\Prepare-Icon.ps1
dotnet restore .\\Sulfat.Windows.csproj
dotnet publish .\\Sulfat.Windows.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o .\\publish
```

Output: `publish/Sulfat.exe`.
