# Sulfat for Windows

A new, standalone Windows client. This project is implemented independently and does not reuse the source tree of the existing Hiddify Windows client.

## Current stage

The first commit establishes a native WPF desktop shell and a single-file x64 publish target. The dashboard is a UI foundation; connection, subscription parsing, core lifecycle, DNS and Windows routing are not implemented yet.

## Build

Requires the .NET 8 SDK on Windows:

```powershell
dotnet restore .\Sulfat.Windows.csproj
dotnet publish .\Sulfat.Windows.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o .\publish
```

Output: `publish/Sulfat.exe`.

The application is intentionally not advertised as functional VPN software until the Core service and Windows networking lifecycle are implemented and tested.
