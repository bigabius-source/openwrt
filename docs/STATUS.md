# Project status

Sulfat Router is an active experimental project. The goal is to provide a small, self-hosted OpenWrt panel around Hiddify Core.

## Current target

| Area | Current state |
|---|---|
| OpenWrt | 25.12+ |
| Architecture | x86_64 only |
| Proxy engine | Hiddify Core v6.2.1 |
| Panel and CGI runtime | Downloaded to `/tmp/sulfat-router`; boot service retries through raw GitHub/jsDelivr |
| Panel authentication | OpenWrt `rpcd` root session, server-side CGI guard, HTTPS-only LAN listener on port 8088 |
| Subscription catalog | Persistent subscription data is stored under `/etc/sulfat/subscriptions` |
| Manual server failover | Implemented: two failed URL-test results switch to `lowest`; two successful results return to the saved manual server. CI smoke tests pass; real-router outage/recovery test remains pending |
| Psiphon maintenance-connectivity mode | Optional automatic fallback integrated through Hiddify Core v6.2.1; three failed pool checks switch to Psiphon, two successful subscription-pool rebuild/Core-config checks return to subscriptions (server reachability is checked again after the switch). CI state-machine checks pass; live Psiphon service and real-router recovery tests remain pending |
| DNS and split-routing controls | Implemented in the panel; behavior still needs device-level validation |
| Transparent router mode | Experimental; not yet fully validated end to end |
| Other architectures | Not currently supported |

## Protocol verification status

- **Project-tested:** VLESS over TCP with REALITY security and Vision flow (`xtls-rprx-vision`) has passed the Sulfat Core parse/build checks.
- **Recognized URI inputs, not blanket compatibility claims:** VLESS, VMess, Trojan, Shadowsocks, TUIC and Hysteria 2 URI schemes are accepted by the input handler. Each URI variant still depends on the bundled Core parser and configuration builder.
- **Not independently verified end to end in Sulfat:** VMess, Trojan, Shadowsocks, Hysteria 2, TUIC, WireGuard, AmneziaWG, SOCKS, HTTP proxy, ShadowTLS, NaiveProxy, Mieru, Psiphon, DNSTT, MasterDNS and Soar. Psiphon has separate Core configuration/build and failover-state-machine smoke checks, but live connectivity to the external Psiphon network and real-router recovery are not certified.

## Important limitations

- The current installer targets OpenWrt 25.12+ on x86_64. Do not assume it works on older releases, other architectures or vendor firmware.
- Transparent routing must be treated as experimental until firewall4/nftables behavior, DNS, IPv4/IPv6, management access and recovery after stop/crash/reboot have all been verified on supported devices.
- The panel uses a root-only OpenWrt `rpcd` session login, server-side protection for browser-facing CGI endpoints, and HTTPS on the LAN listener. Its certificate is self-signed and requires browser trust confirmation. Never expose port 8088 to the public internet.
- The installer and runtime are under active development. Back up the router and keep SSH access available during testing.
- The installer stages and validates all required downloads before replacing the active runtime. Core downloads exclusively from the pinned Sulfat Release mirror. Panel files and the pinned RU geosite/geoip rule sets are served from Sulfat-controlled repository sources; upstream Hiddify Geo is not required at runtime. These routes improve compatibility but do not guarantee reachability on every provider or filtered network.
- A successful CI run validates automated checks, not every real-world router/network combination.

## Before calling a release stable

1. Validate install, update, uninstall and reboot recovery on a clean OpenWrt 25.12.x x86_64 device.
2. Verify proxy-only operation independently from transparent routing.
3. Verify DNS behavior, RU direct routing, manual rules and automatic manual-server failover/recovery by making the primary server unavailable and restoring it.
4. Test firewall reload, Core crash, stop/start and rollback paths.
5. Verify that SSH and LuCI remain reachable throughout.
6. Publish a tagged release with checksums, tested device details and known limitations.
