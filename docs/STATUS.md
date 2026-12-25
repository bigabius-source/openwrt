# Project status

Sulfat Router is an active experimental project. The goal is to provide a small, self-hosted OpenWrt panel around Hiddify Core.

## Current target

| Area | Current state |
|---|---|
| OpenWrt | 23.05+ (experimental; legacy releases may be end-of-life) |
| Architecture | Native OpenWrt package architectures with a matching pinned Hiddify Core asset; only x86_64 has been tested on physical Sulfat hardware |
| Proxy engine | Hiddify Core v6.2.1 |
| Panel and CGI runtime | Downloaded to `/tmp/sulfat-router`; boot service retries through raw GitHub/jsDelivr |
| Panel authentication | OpenWrt `rpcd` root session, server-side CGI guard, HTTPS-only LAN listener on port 8088 |
| Subscription catalog | Persistent subscription data is stored under `/etc/sulfat/subscriptions` |
| Manual server failover | Implemented: two failed URL-test results switch to `lowest`; two successful results return to the saved manual server. CI smoke tests pass; repeated real-router installation and runtime testing has also been performed. Individual outage/recovery scenarios should be recorded separately rather than described as wholly untested |
| Psiphon maintenance-connectivity mode | Optional automatic fallback integrated through Hiddify Core v6.2.1; three failed pool checks switch to Psiphon, two successful subscription-pool rebuild/Core-config checks return to subscriptions (server reachability is checked again after the switch). CI state-machine checks and repeated real-router development tests have been performed. When both subscription servers and Psiphon are unavailable, direct WAN egress has been observed (fail-open). A dedicated end-to-end Psiphon health probe is still absent |
| DNS and split-routing controls | Implemented in the panel; behavior still needs device-level validation |
| Transparent router mode | Experimental; not yet fully validated end to end |
| Other architectures | Architecture-aware package selection and staging added; not yet validated on physical ARM/MIPS/RISC-V routers |

## Protocol verification status

- **Project-tested:** VLESS over TCP with REALITY security and Vision flow (`xtls-rprx-vision`) has passed the Sulfat Core parse/build checks.
- **Recognized URI inputs, not blanket compatibility claims:** VLESS, VMess, Trojan, Shadowsocks, TUIC and Hysteria 2 URI schemes are accepted by the input handler. Each URI variant still depends on the bundled Core parser and configuration builder.
- **Not independently verified end to end in Sulfat:** VMess, Trojan, Shadowsocks, Hysteria 2, TUIC, WireGuard, AmneziaWG, SOCKS, HTTP proxy, ShadowTLS, NaiveProxy, Mieru, Psiphon, DNSTT, MasterDNS and Soar. Psiphon has separate Core configuration/build and failover-state-machine smoke checks, but live connectivity to the external Psiphon network and real-router recovery are not certified.

## Important limitations

- The test branch detects the OpenWrt package manager and native package architecture. x86_64 uses the Sulfat-owned mirror; other architectures select exact v6.2.1 `.apk`/`.ipk` assets. Their 62 package SHA-256 values are pinned independently in `core-fetch.sh`; the release API supplies the download URL only. Only x86_64 has been exercised on physical Sulfat hardware; ARM, MIPS, RISC-V and other targets remain experimental until device tests are completed.
- Transparent router mode requires `firewall4` and `nftables` plus the TUN/NFQUEUE kernel capabilities checked at runtime. On a platform without `firewall4`/`nftables`, installation leaves Sulfat in proxy-only mode and does not enable transparent routing. This does not certify every vendor firmware or firewall variant.
- Transparent routing remains experimental. It has been repeatedly exercised on the target router during development, but not every firewall4/nftables, DNS, IPv4/IPv6, management-access and stop/crash/reboot permutation is documented as a reproducible test. Total loss of both subscription servers and Psiphon is known to fail open, with traffic going directly to WAN.
- The panel uses a root-only OpenWrt `rpcd` session login, server-side protection for browser-facing CGI endpoints, and HTTPS on the LAN listener. Its certificate is self-signed and requires browser trust confirmation. Never expose port 8088 to the public internet.
- The installer and runtime are under active development. Back up the router and keep SSH access available during testing.
- The installer stages and validates all required downloads before replacing the active runtime. x86_64 Core downloads use the pinned Sulfat mirror; other architectures use independently pinned per-asset SHA-256 values stored in Sulfat. Panel files and RU rule sets are served from Sulfat-controlled sources. These routes improve compatibility but do not guarantee reachability on every provider or filtered network. Free `/tmp` thresholds are 200000 KiB for a clean install and 350000 KiB when an existing runtime is present; these are staging-space gates, not a guarantee that a router has enough RAM to run Core.
- A successful CI run validates automated checks, not every real-world router/network combination. The project has also undergone repeated hands-on installation, update and runtime testing on a real OpenWrt router; lack of a consolidated per-run test log must not be confused with lack of real-device testing.

## Before calling a release stable

1. Validate install, update, uninstall and reboot recovery on a clean OpenWrt 25.12.x x86_64 device.
2. Verify proxy-only operation independently from transparent routing.
3. Verify DNS behavior, RU direct routing, manual rules and automatic manual-server failover/recovery by making the primary server unavailable and restoring it.
4. Test firewall reload, Core crash, stop/start and rollback paths.
5. Verify that SSH and LuCI remain reachable throughout.
6. Publish a tagged release with checksums, tested device details and known limitations.
