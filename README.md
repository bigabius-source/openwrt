# Sulfat Router for OpenWrt

Standalone Sulfat web application for OpenWrt 25.12+ (x86_64), using Hiddify Core as the proxy engine.

## Current development snapshot

The repository now contains an initial runtime bootstrap and a separate dark web panel. This is an **early development build**, not yet a production-ready router replacement.

Implemented in this snapshot:
- runtime bootstrap downloads the Hiddify Core Linux x86_64 musl release and panel files;
- Web server uses the BusyBox `httpd` applet when available, otherwise the already-installed OpenWrt `uhttpd`; CGI endpoints and its temporary auth configuration run from `/tmp`, bound to the configured LAN IPv4 address. The installer does not install packages;
- subscription URL entry in the web panel, restored from `/tmp` after a panel reload;
- start/stop controls, process/log status, and a manual subscription refresh/restart action;
- live proxy-group/server list, server selection, and latency-test controls through Hiddify Core's local gRPC web API;
- separate remote DNS (through the selected proxy) and direct DNS settings;
- RU Direct rules for Russian domains and IP ranges, plus manual domain/IP overrides for direct and proxy routing;
- subscription and settings are parsed/built by Hiddify Core before replacing the active profile; invalid settings leave the current Core process untouched, and a new Core process that fails its startup check triggers restoration of the previous profile;
- the Core control API is bound to loopback (`127.0.0.1`) and reached only through the authenticated LAN panel;
- read-only router-mode prerequisite check for nftables, firewall4, iproute2, TUN and both queue modules;
- dual-stack router mode uses Hiddify Core `router-mode`, routes IPv4 and IPv6 through the TUN, and requires `ipv6-mode=prefer_ipv4`; the server derives `route-exclude-address` only from actual WireGuard peer endpoints after verifying their system route does not loop through `wg*`, `tun*`, or Sulfat interfaces; startup fails closed if no active endpoint or independent route exists; the watchdog rechecks the endpoint set and gracefully stops router mode if a peer roams or the route begins looping through a tunnel;
- before starting router mode, Sulfat snapshots the exact IPv4/IPv6 forwarding and IPv6 `accept_ra` sysctls Hiddify Core may change; on stop or watchdog-observed process exit it restores only values still matching Core’s set values, and retains the snapshot/state if Core cannot stop gracefully;
- initial Core launch is deliberately **proxy-only**. It does not enable transparent router mode or modify firewall, DNS, LAN addressing, UCI, or persistent storage.

Not implemented yet:
- IPv4-only transparent routing with IPv6 left outside Sulfat; the UI option remains disabled.
- end-to-end validation of dual-stack transparent routing on the target OpenWrt 25.12.2 device, including SSH/LuCI reachability, port forwards, IPv4/IPv6, DNS, RU Direct, WireGuard continuity, and stop/crash recovery.

The dual-stack transparent mode is implemented behind an explicit mode selector, but is not yet approved for production use until it passes the target-router acceptance test. Hiddify Core enables and restores IPv4/IPv6 forwarding as part of its router-mode lifecycle. Sulfat excludes only the real WireGuard peer endpoint IPs from the TUN, and rejects startup when the endpoint or its independent route cannot be proven. The watchdog removes only Sulfat-tagged temporary firewall4 rules; it never flushes route tables, deletes policy rules, or deletes the Core-owned nftables table. The IPv4-only mode remains disabled until a separate backend can preserve IPv6 direct routing safely.

## Quick start

Run as root on OpenWrt 25.12+ x86_64:

```sh
wget -O /tmp/sulfat-router-install.sh https://raw.githubusercontent.com/bigabius-source/openwrt/main/install.sh && sh /tmp/sulfat-router-install.sh
```

The installer prints the panel URL and temporary login/password after startup. It reads the existing LAN IPv4 address; it does not change it. The bootstrap downloads the official Hiddify Core `v6.1.1` musl x86_64 archive and places the runtime under `/tmp/sulfat-router`.

## Runtime and persistence

- OpenWrt 25.12 or newer, x86_64 only.
- Hiddify Core Linux x86_64 musl build.
- Panel, core, work files, subscription and logs are stored under `/tmp/sulfat-router`.
- No APK/IPK is installed and no UCI configuration is written.
- Reboot clears the runtime application and all entered settings.

## Safety

The panel writes a temporary Hiddify settings file containing the chosen DNS servers and ordered route rules, then runs `hiddify-core parse` and `hiddify-core build` to validate the subscription and settings before it stops/replaces an existing Core process. The normal `hiddify-core run` process then receives a loopback subscription URL and the settings file. The loopback relay fetches the upstream URL and sets `profile-update-interval: 8`, so URL subscriptions refresh every eight hours without storing data persistently. A separate `grpcweb --connect` control process attaches to the Core gRPC listener on loopback and exposes server groups/selection only through the authenticated panel. The Core gRPC and control HTTP ports are not bound to LAN. RU Direct uses the Hiddify geo rule sets for Russian domains and IP ranges. Manual proxy rules have priority over RU Direct; manual direct rules follow RU Direct. All other traffic uses the selected proxy as the final outbound. The first snapshot starts Core without `--router`. Do not treat this as transparent LAN-wide proxying. Router mode will be introduced only after firewall4/nftables behavior, DNS handling, management access, and rollback are tested on the target OpenWrt release.

The panel binds to the LAN IPv4 address read from `network.lan.ipaddr` and requires a temporary Basic Authentication login generated on each install. It uses BusyBox `httpd` if available, falling back to the existing `uhttpd` binary; if neither is present, the installer stops with a clear error instead of installing anything. The installer prints the credentials and also stores them in `/tmp/sulfat-router/access.txt` (mode `0600`). The password is lost on reboot. Basic Authentication over HTTP is not encrypted: use this only on a trusted LAN, never expose port 8088 to the internet, and do not use it over an untrusted network.

## Project separation

This is the dedicated repository for the new standalone application. It is separate from the earlier Sulfat package repository.
