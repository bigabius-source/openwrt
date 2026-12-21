# OpenWrt Router Proxy

Standalone web application for OpenWrt 25.12+ (x86_64), using Hiddify Core as the proxy engine.

## Current development snapshot

The repository now contains an initial runtime bootstrap and a separate dark web panel. This is an **early development build**, not yet a production-ready router replacement.

Implemented in this snapshot:
- runtime bootstrap downloads the Hiddify Core Linux x86_64 musl release and panel files;
- BusyBox HTTP server and CGI endpoints run from `/tmp`, bound to the configured LAN IPv4 address;
- subscription URL entry in the web panel;
- start/stop controls and process/log status;
- live proxy-group/server list, server selection, and latency-test controls through Hiddify Core's local gRPC web API;
- the Core control API is bound to loopback (`127.0.0.1`) and reached only through the authenticated LAN panel;
- initial Core launch is deliberately **proxy-only**. It does not enable transparent router mode or modify firewall, DNS, LAN addressing, UCI, or persistent storage.

Not implemented yet:
- DNS settings and RU/direct routing rules;
- subscription parsing/refresh UI;
- DNS and RU/direct routing rules;
- transparent router mode with verified rollback;
- LAN-only binding and temporary Basic Authentication credentials;
- end-to-end validation on the target router.

## Quick start

Run as root on OpenWrt 25.12+ x86_64:

```sh
wget -O /tmp/sulfat-router-install.sh https://raw.githubusercontent.com/bigabius-source/openwrt/main/install.sh && sh /tmp/sulfat-router-install.sh
```

Then open:

```
http://192.168.80.100:8088
```

Change the address to the router's current LAN address if it differs. The bootstrap checks the platform, downloads the official Hiddify Core `v6.1.1` musl x86_64 archive, and places the runtime under `/tmp/sulfat-router`.

## Runtime and persistence

- OpenWrt 25.12 or newer, x86_64 only.
- Hiddify Core Linux x86_64 musl build.
- Panel, core, work files, subscription and logs are stored under `/tmp/sulfat-router`.
- No APK/IPK is installed and no UCI configuration is written.
- Reboot clears the runtime application and all entered settings.

## Safety

The panel starts the normal `hiddify-core run` process so subscription URLs can use Core's own update behavior. A separate `grpcweb --connect` control process attaches to the Core gRPC listener on loopback and exposes server groups/selection only through the authenticated panel. The Core gRPC and control HTTP ports are not bound to LAN. The first snapshot starts Core without `--router`. Do not treat this as transparent LAN-wide proxying. Router mode will be introduced only after firewall4/nftables behavior, DNS handling, management access, and rollback are tested on the target OpenWrt release.

The panel binds to the LAN IPv4 address read from `network.lan.ipaddr` and requires a temporary Basic Authentication login generated on each install. The installer prints the credentials and also stores them in `/tmp/sulfat-router/access.txt` (mode `0600`). The password is lost on reboot. Basic Authentication over HTTP is not encrypted: use this only on a trusted LAN, never expose port 8088 to the internet, and do not use it over an untrusted network.

## Project separation

This is the dedicated repository for the new standalone application. It is separate from the earlier Sulfat package repository.
