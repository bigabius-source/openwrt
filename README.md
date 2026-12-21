# Sulfat Router for OpenWrt

Standalone Sulfat web application for OpenWrt 25.12+ (x86_64), using Hiddify Core as the proxy engine.

## Current development snapshot

The repository contains a standalone runtime bootstrap and a responsive, section-based web panel. This remains a development build until transparent routing is fully validated on the target router.

Implemented in this snapshot:
- runtime bootstrap downloads the Hiddify Core Linux x86_64 musl release and panel files;
- Web server uses the BusyBox `httpd` applet when available, otherwise the already-installed OpenWrt `uhttpd`; CGI endpoints and its temporary auth configuration run from `/tmp`, bound to the configured LAN IPv4 address. The installer does not install packages;
- subscription URL entry in the web panel, restored from `/tmp` after a panel reload;
- responsive panel navigation with Overview, Connection, DNS & Routes, Servers, and System/Logs sections; panel assets are self-hosted with no external font/CDN dependency;
- restoration of the last successfully applied DNS and manual route lists from the temporary Core settings file after a page reload;
- panel-only updater (`update-panel.sh`) that refreshes the web UI without stopping Core or deleting subscription, credentials, settings, or logs;
- start/stop controls, process/log status, and a manual subscription refresh/restart action;
- live proxy-group/server list, server selection, and latency-test controls through Hiddify Core's local gRPC web API;
- separate remote DNS (through the selected proxy) and direct DNS settings;
- RU Direct rules for Russian domains and IP ranges, plus manual domain/IP overrides for direct and proxy routing;
- subscription and settings are parsed/built by Hiddify Core before replacing the active profile; invalid settings leave the current Core process untouched, and a new Core process that fails its startup check triggers restoration of the previous profile;
- the Core control API is bound to loopback (`127.0.0.1`) and reached only through the authenticated LAN panel;
- read-only router-mode prerequisite check for nftables, firewall4, iproute2, TUN and both queue modules;
- guarded experimental router-mode controller: starts Hiddify Core with `--router`, hides `fw4` from the Core process PATH to prevent its OpenWrt integration from writing `/etc/nftables.d`, and manages the three required firewall4 TUN-accept rules dynamically in kernel memory with a watchdog that restores them after a firewall reload;
- initial Core launch is deliberately **proxy-only**. It does not enable transparent router mode or modify firewall, DNS, LAN addressing, UCI, or persistent storage.

Not implemented yet:
- end-to-end validation of transparent router mode on the target OpenWrt 25.12.2 device, including SSH/LuCI reachability, port forwards, IPv4/IPv6, DNS, RU Direct, and stop/crash recovery.

The transparent-mode toggle is deliberately separate from the normal proxy start button. It checks `/dev/net/tun`, `nfnetlink_queue`, `nft_queue`, `nftables`, and firewall4 before starting. It refuses to run if the upstream persistent include file or `inet sing-box` table already exists, or if sing-tun's route table 2022 / rule priorities 9000–9010 / fallback priority 32768 are occupied. Those routing identifiers are reserved while Sulfat runs; the watchdog also removes residual `inet sing-box`, table 2022 routes, and those policy rules if Core exits unexpectedly. The router-mode controller has not yet been validated on the target router; treat it as an experimental prototype, not as a guaranteed working VPN gateway. The temporary firewall4 rules are reinserted by a watchdog after `fw4 reload` and removed when the mode is stopped or Core exits.

## Quick start

Run as root on OpenWrt 25.12+ x86_64:

```sh
wget -O /tmp/sulfat-router-install.sh https://raw.githubusercontent.com/bigabius-source/openwrt/main/install.sh && sh /tmp/sulfat-router-install.sh
```

The installer prints the panel URL and temporary login/password after startup. It reads the existing LAN IPv4 address; it does not change it. The bootstrap downloads the official Hiddify Core `v6.1.1` musl x86_64 archive and places the runtime under `/tmp/sulfat-router`. For a panel-only refresh that must preserve an active Core process and its temporary data, use `update-panel.sh` instead of rerunning the full installer:

```sh
wget -O /tmp/sulfat-router-update-panel.sh https://raw.githubusercontent.com/bigabius-source/openwrt/main/update-panel.sh && sh /tmp/sulfat-router-update-panel.sh
``` For a panel-only refresh that must preserve an active Core process and its temporary data, use `update-panel.sh` instead of rerunning the full installer:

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
