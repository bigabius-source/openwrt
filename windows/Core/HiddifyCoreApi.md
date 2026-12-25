# Hiddify Core 6.2.1 integration contract

Sulfat Windows uses the official Hiddify Core **v6.2.1** release. Do not generate a second, standalone sing-box runtime configuration for production connections.

## Runtime files

The official Windows release asset is:

- Release: https://github.com/hiddify/hiddify-core/releases/tag/v6.2.1
- Asset: `hiddify-lib-windows-amd64.tar.gz`
- SHA-256: `ac8a029bc76f9b753e758e910ea4e7e485b98aa1cd6b63e253b359449d32636f`

The Windows Actions workflow downloads this exact asset, checks its SHA-256, and places the required native runtime files beside `Sulfat.exe`. No runtime download is performed on the user's PC.

## Control plane

The Core's control interface is **gRPC**, not a public HTTP/REST API. The frontend Core listens on loopback only. Use the versioned protobuf contract from the `v6.2.1` tag:

- `v2/hcore/hcore_service.proto`
- `v2/hcore/hcore.proto`
- `v2/hcommon/common.proto`
- `v2/hcore/adminbgservice/admin_bg_service.proto`
- `v2/hcore/adminbgservice/admin_bg.proto`

The desktop frontend initializes the native `hiddify-core.dll` with its exported `setup` function, then obtains the server certificate using `GetServerPublicKey`, registers a client certificate using `AddGrpcClientPublicKey`, and connects to the loopback gRPC endpoint using mutual TLS. Pin the server certificate; do not downgrade to insecure gRPC or expose the listener to the LAN.

## Core API responsibilities

Use the Core API as the authority for:

- `Parse`: parse and validate share links, subscription bodies and supported config formats;
- `Start`, `Stop`, `Restart`, `HotReload`: connection lifecycle;
- `CoreInfoListener`, `OutboundsInfo`, `GetSystemInfoStream`, `LogListener`: live state, server groups, traffic and diagnostics;
- `SelectOutbound`, `UrlTest`, `UrlTestActive`: server selection and latency tests;
- `ChangeHiddifySettings`: pass the client's routing, DNS and inbound options.

Do not reimplement Hiddify's link parser or protocol-to-sing-box conversion in Sulfat.

## Windows elevation

Use the Core's own privilege decision and background-service flow:

1. Ask `NeedAdminBgService` whether this connection requires the elevated service.
2. If it does, call `EnsureAdminBgService` and observe its progress stream.
3. Attach to the returned service endpoint and use the `HiddifyAdminBG` API for status, start/reload/restart/stop.
4. If the current process is already elevated and the Core says the service is unnecessary, do not request UAC again.

The admin background service is the supported path for TUN and other privileged Windows networking. Do not install an unrelated Sulfat service or elevate the whole UI process by default.

## Implementation order

1. Bundle and verify the pinned native runtime.
2. Add the v6.2.1 protobuf client and mTLS frontend bootstrap.
3. Move profile validation/import authority to `Core.Parse`.
4. Implement Core status, logs, outbound selection and connection lifecycle.
5. Wire `NeedAdminBgService` / `EnsureAdminBgService` for TUN.
6. Only then enable the Connect button and test on Windows 10/11 x64.

This document records the integration contract; it does not claim that gRPC, TUN or a live VPN connection is already wired into the Sulfat UI.
