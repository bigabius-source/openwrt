# Sulfat for Windows

A new, standalone Windows client. This project is implemented independently and does not reuse the source tree of the existing Hiddify Windows client.

## Current stage

The initial desktop shell is now backed by an independent domain model and a local JSON data store. Subscription sources, server profiles and routing preferences have their own data types. The store writes through a temporary file and replaces the previous file only after the new data is flushed. Data is kept under `%LOCALAPPDATA%\\Sulfat\\data.json`. Subscription parsing, Core lifecycle, DNS and Windows routing are not implemented yet.

## Build

Requires the .NET 8 SDK on Windows:

```powershell
dotnet restore .\Sulfat.Windows.csproj
dotnet publish .\Sulfat.Windows.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o .\publish
```

Output: `publish/Sulfat.exe`.

The application is intentionally not advertised as functional VPN software until the Core service and Windows networking lifecycle are implemented and tested.
