# Sulfat for Windows

A new, standalone Windows client. This project is implemented independently and does not reuse the source tree of the existing Hiddify Windows client.

## Current stage

The desktop shell includes a local subscription source manager:
- add a source with a display name and HTTP(S) URL;
- validate URL format and reject duplicate source URLs;
- list saved sources and delete a selected source with confirmation;
- persist changes in `%LOCALAPPDATA%\\Sulfat\\data.json`.

Writes use a temporary file and replace the previous data file only after the new content is flushed. If saving a change fails, the in-memory operation is rolled back.

This stage stores subscription source URLs only. It does not download subscription contents, parse server profiles, start a VPN core, configure DNS, or change Windows routing. The Connect action remains unavailable until those components are implemented and tested.

## Build

Requires the .NET 8 SDK on Windows:

```powershell
dotnet restore .\\Sulfat.Windows.csproj
dotnet publish .\\Sulfat.Windows.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o .\\publish
```

Output: `publish/Sulfat.exe`.
