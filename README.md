# Sulfat Router

<p align="center">
  <img src="assets/sulfat-mark.svg" width="112" alt="Sulfat Router mark">
</p>

<h3 align="center">A lightweight proxy control panel for OpenWrt</h3>
<p align="center">
  <strong>Powered by Hiddify Core</strong> · OpenWrt 23.05+ · multi-architecture (experimental)
</p>

<p align="center">
  <a href="https://github.com/bigabius-source/openwrt/actions/workflows/validate.yml"><img src="https://github.com/bigabius-source/openwrt/actions/workflows/validate.yml/badge.svg?branch=main" alt="Validation"></a>
  <a href="https://github.com/bigabius-source/openwrt/actions/workflows/core-smoke.yml"><img src="https://github.com/bigabius-source/openwrt/actions/workflows/core-smoke.yml/badge.svg?branch=main" alt="Hiddify Core smoke tests"></a>
  <img src="https://img.shields.io/badge/platform-OpenWrt%2023.05%2B-00A67D" alt="OpenWrt 23.05+">
  <img src="https://img.shields.io/badge/architectures-multi--arch-64748b" alt="Multi-architecture experimental">
  <img src="https://img.shields.io/badge/status-experimental-orange" alt="Experimental">
</p>

Sulfat Router is an independent web application for managing proxy connectivity on OpenWrt, built for anyone who needs flexible proxy and traffic-routing controls. Users can configure domain and IP rules to choose which traffic goes direct and which goes through Sulfat. The panel brings subscription management, server selection, DNS options and split-routing controls into one lightweight interface. Sulfat-specific files in this repository are licensed under GNU GPL-3.0-only.

Sulfat uses the **official [Hiddify Core](https://github.com/hiddify/hiddify-core)** as its proxy engine. The application and its interface are developed independently.

**Development:** Sulfat Router is built and maintained by its human project owner with development assistance from **ChatGPT (OpenAI GPT-6)**. See [AI assistance and project authorship](docs/AI-ASSISTANCE.md) for details.

> **Project status:** experimental. The proxy panel and Core integration are under active development. Transparent router mode has been tested on the target OpenWrt device. Do not treat this build as a production-ready, guaranteed LAN-wide VPN gateway.

## Features

### Proxy protocols and subscription formats

Sulfat delegates subscription parsing and proxy configuration generation to the bundled Hiddify Core. The project distinguishes formats accepted by the input handler from protocol combinations that have actually been tested in Sulfat.

**Verified in Sulfat integration checks**

- **VLESS over TCP with REALITY security and Vision flow** (`xtls-rprx-vision`). This combination has been exercised through the project's Core parse/build checks. This does not certify every VLESS transport or every server-side configuration.

**Recognized subscription URI schemes**

The input handler accepts these URI schemes:

- **VLESS** — `vless://`
- **VMess** — `vmess://`
- **Trojan** — `trojan://`
- **Shadowsocks** — `ss://`
- **TUIC** — `tuic://`
- **Hysteria 2** — `hy2://` and `hysteria2://`

Acceptance by the input handler only means that Sulfat recognizes the link format. It is not proof that a particular URI variant parses, builds or connects successfully.

**Not yet separately verified in Sulfat**

The following Core protocol and feature families have not each been independently validated end to end by the Sulfat project: VMess, Trojan, Shadowsocks, Hysteria 2, TUIC, WireGuard, AmneziaWG, SOCKS, HTTP proxy, ShadowTLS, NaiveProxy, Mieru, Psiphon, DNSTT, MasterDNS and Soar. Their presence in the Core build or upstream documentation must not be read as a Sulfat compatibility guarantee.

Sulfat accepts **HTTP/HTTPS subscription URLs**, the **Hiddify** `hiddify://` profile-link format, and individual proxy URIs: `vless://`, `vmess://`, `trojan://`, `ss://`, `tuic://`, `hy2://` and `hysteria2://`. HTTP/HTTPS are delivery methods, not proxy protocols. Individual proxy URIs are passed directly to Hiddify Core; they are not downloaded as subscription URLs. A URI is accepted only when the bundled Core can parse it.

### Server selection

- **Lowest latency** — selects the server with the lowest measured delay (automatic selection).
- **Round-robin** — distributes new connections across the available servers in turn.
- **Manual + backup** — lets the user choose a primary server, while a health watcher protects it automatically. Sulfat requests a Core URL test every 60 seconds; after two consecutive failed measurements it switches the selector to **Lowest latency**. After two consecutive successful measurements, it returns to the chosen primary.
- The active failover state is stored under `/etc/sulfat`, so a backup selection survives panel updates, Core restarts and router reboots. The primary remains the user's saved manual choice.

The selected policy is stored persistently and reapplied when the Core connection starts. Manual mode now includes automatic backup; it no longer pins an unavailable server indefinitely.

### Maintenance connectivity (Psiphon)

Sulfat includes an optional maintenance-connectivity path based on the Psiphon outbound already embedded in Hiddify Core. Its role is to help preserve access to subscription endpoints and Sulfat-controlled panel/Core update sources when the configured subscription server pool is unavailable.

In automatic mode, the watcher checks the subscription pool and switches the existing router-mode runtime to the standalone Psiphon outbound only after three consecutive failed health checks. It returns to the subscription pool after two consecutive successful pool-rebuild/Core-config checks; actual server reachability is checked again after the switch. This is a connectivity fallback, not a separate updater and not a guarantee that updates will always be reachable. While standalone mode is active, Psiphon is the active outbound for router mode; it is not restricted to updater requests. The updater runs on the router itself, so whether its own download requests traverse the Core TUN still requires device-level verification.

The bundled Psiphon tunnel supports TCP only; UDP traffic is not carried through it. Performance and availability depend on the Psiphon network and local connectivity. The feature is optional and disabled unless selected by the user. Its live connectivity and recovery behavior remain subject to device-level testing.

**Component and legal notices:** Sulfat does not ship a separate Psiphon executable. The Psiphon tunnel core is a dependency embedded in Hiddify Core v6.2.1. The exact upstream module revision, source archive, GPL-3.0 notice, service terms and operational limitations are documented in [Psiphon component and maintenance-connectivity notes](docs/PSIPHON.md). Use of the Psiphon network is subject to Psiphon's current terms and applicable local law; the software license does not grant rights to use the hosted service beyond those terms.

### Routing and DNS

- Transparent router mode for routing client traffic through the proxy engine.
- Split routing with editable domain and IP rules: selected destinations can bypass the proxy or use the selected proxy.
- Separate DNS configuration for direct and proxy traffic.
- A shared server pool assembled from saved subscription profiles, with duplicate server entries deduplicated.
- Server and connection status, diagnostics and logs.

### Runtime footprint and tested hardware

The following figures are a real-device snapshot collected on **24 December 2026** from the test router described below. They describe the deployed files, not a theoretical minimum or a universal requirement.

| Component | Measured size | Location |
|---|---:|---|
| **Hiddify Core executable** | **128.5 MiB** | `/tmp/sulfat-router/hiddify-core` |
| Complete Sulfat runtime directory | **132.8 MiB** | `/tmp/sulfat-router` |
| Persistent Sulfat data directory | **192 KiB** | `/etc/sulfat` |

The runtime-directory total includes the Hiddify Core executable, panel assets, scripts, logs and working data. Hiddify Core accounts for approximately **96.8%** of that measured runtime footprint.

```mermaid
pie showData
    title Measured Sulfat runtime footprint (132.8 MiB)
    "Hiddify Core — 128.5 MiB" : 128.5
    "Panel, scripts, logs and working data — approx. 4.3 MiB" : 4.3
```

The runtime is staged under `/tmp` (a tmpfs on the test device), while saved application data is kept under `/etc/sulfat`. These locations have different storage characteristics: the runtime figure is temporary-storage usage, not permanent flash usage. Actual sizes can vary by version, logs, subscriptions and runtime state.

#### Test device

| Hardware / software | Observed configuration |
|---|---|
| Device | Intel CRESCENTBAY mini PC |
| CPU | Intel Celeron 3215U @ 1.70 GHz, 2 logical CPUs |
| RAM | 4 GB installed class (3.95 GiB reported by Linux) |
| OpenWrt | 25.12.2, revision `r32802-f505120278` |
| Kernel | Linux 6.12.74 |
| Target | x86_64 |
| Root filesystem | ext4, 122.3 MiB mounted at `/` |
| Swap | None |

Sulfat was running during the measurement together with other router software and OpenWrt services. The figures above are an observed deployment snapshot; they are not an isolated benchmark, a minimum-hardware guarantee or a claim that the same workload fits within 256 MiB of RAM.

### Persistence and reboot recovery

Sulfat keeps its user configuration and subscription data in persistent storage under `/etc/sulfat`, rather than relying on the temporary runtime directory. After a router reboot, the boot service recreates the panel and Core runtime, reloads the saved subscription profiles and settings, and reapplies the stored server-selection policy and transparent-mode preference. This restores the saved Sulfat configuration instead of requiring the user to configure it again. Since the runtime is staged under `/tmp`, a reachable GitHub download route (raw GitHub or jsDelivr) is required during boot recovery.

See [current implementation and limitations](docs/STATUS.md) for platform requirements and operational caveats.

## Quick start

### Universal installer (experimental)

A multi-architecture installer is available on the dedicated [`test/universal-openwrt-platform` branch](https://github.com/bigabius-source/openwrt/tree/test/universal-openwrt-platform). It detects the OpenWrt release, CPU/package architecture and package manager (APK or OPKG), checks platform capabilities and selects a pinned Hiddify Core package for supported architecture names. The branch is experimental: x86_64 on OpenWrt 25.12.2 has been installed and tested on a real router, including restoration of saved subscriptions/profile and working transparent routing. Other architecture families have passed package-matrix and upstream SHA-256 metadata audits, but have **not** been run on physical devices. Do not interpret package availability as an end-to-end compatibility guarantee.

Run the universal test-branch installer as root:

```sh
wget -O /tmp/sulfat-router-install.sh https://raw.githubusercontent.com/bigabius-source/openwrt/test/universal-openwrt-platform/install.sh && SULFAT_REPO_BRANCH=test/universal-openwrt-platform sh /tmp/sulfat-router-install.sh
```

The installer currently considers OpenWrt 23.05+; transparent router mode additionally requires compatible `firewall4`/`nftables`, TUN and NFQUEUE support. Devices without the required transparent-routing capabilities may be limited to proxy-only operation. RAM, writable temporary storage, kernel configuration, target-specific package ABI and Core runtime performance must also be suitable. See [platform compatibility and test status](docs/STATUS.md#platform-compatibility) and [installation requirements](docs/INSTALLATION.md#platform-selection).

### Current main-branch installer (tested target)

**Supported and device-tested target for the main branch:** OpenWrt 25.12 or newer, x86_64. This is the established main-branch install link and remains available below the experimental universal installer.

**Web panel:** after installation, open `https://<router-address>:8088` in a browser, or use **LuCI → Services → Sulfat**. The LuCI shortcut opens the same HTTPS panel; it does not change router networking. Replace `<router-address>` with the router's LAN IP address or hostname. Sign in as `root` with the router's actual OpenWrt password. A configured root password is required; passwordless login is not supported. The installer creates a self-signed HTTPS certificate, so the browser will show a certificate warning until you trust that certificate.

Connect to the router over SSH and run as root:

```sh
wget -O /tmp/sulfat-router-install.sh https://raw.githubusercontent.com/bigabius-source/openwrt/main/install.sh && sh /tmp/sulfat-router-install.sh
```

The installer downloads Hiddify Core v6.2.1 from the Sulfat-owned split mirror branch (`core-mirror-v6.2.1`) using raw GitHub with a jsDelivr fallback, verifies the pinned SHA-256 checksum and archive structure, and stages the Core and panel files before replacing the active runtime. It fetches panel files only from this repository, trying the GitHub Contents API first, then raw GitHub and jsDelivr mirrors of the same Sulfat repository. It does not contact Hiddify during installation or normal operation. The RU Direct geosite and geoip rule sets are vendored in this repository, pinned by SHA-256, and served from an immutable Sulfat commit; the router does not download them from Hiddify Geo. The optional Core-mirroring workflow contacts upstream only when maintainers intentionally refresh the bundled Core release. If staging fails, the existing panel is left in place. Because `/tmp` is cleared on reboot, the enabled boot service downloads the installer, panel and Core again from Sulfat-owned sources; at least one reachable GitHub delivery route is required during installation and boot. Saved subscriptions and the transparent-mode preference are kept under `/etc/sulfat`; the panel itself is not stored permanently.

To update the panel/runtime using the dedicated updater. The update is staged before the panel files are switched; allow approximately **5 minutes**. Keep the page open, do not power off the router, and wait for the completion message:

```sh
wget -O /tmp/sulfat-router-update-panel.sh https://raw.githubusercontent.com/bigabius-source/openwrt/main/update-panel.sh && sh /tmp/sulfat-router-update-panel.sh
```

Read [Installation and safety notes](docs/INSTALLATION.md) before installing. The panel uses a login gate backed by OpenWrt's `rpcd` session API: only `root` is accepted, and the password is checked against the router's real account. The password is not saved by Sulfat. The panel uses HTTPS on port 8088 and protects all browser-facing CGI endpoints; the private Core relay remains bound to loopback. The self-signed certificate encrypts the connection but requires a one-time browser trust exception. Never expose port 8088 to the internet. Keep SSH access available while testing and keep a router backup.

## Screenshots

Screenshots of the current panel will be added here after the interface is captured from a clean, reproducible test installation. We prefer real application screenshots over mockups.

## Hiddify Core attribution

Sulfat Router is **powered by Hiddify Core**:

- Upstream project: [Hiddify Core](https://github.com/hiddify/hiddify-core)
- Upstream release currently integrated: `v6.2.1` ([Sulfat mirror release](https://github.com/bigabius-source/openwrt/releases/tag/hiddify-core-v6.2.1)). The binary, matching upstream source archive, license and checksums are published together; see [Hiddify Core details](docs/HIDDIFY-CORE.md).
- Upstream license: [GNU GPL-3.0](licenses/LICENSE-HIDDIFY-CORE-GPL-3.0.txt)
- Third-party attribution and redistribution notes: [THIRD-PARTY-NOTICES](licenses/THIRD-PARTY-NOTICES.md)

Hiddify Core is the work of its original authors. Sulfat is a separate project and is **not affiliated with, sponsored by, or endorsed by Hiddify**. The Hiddify name is used only to identify the upstream component on which this project depends. See [Hiddify Core details](docs/HIDDIFY-CORE.md).

## Documentation

- [Project status, platform compatibility matrix and known limitations](docs/STATUS.md)
- [Installation, updates and safety notes](docs/INSTALLATION.md)
- [Hiddify Core attribution and licensing](docs/HIDDIFY-CORE.md)
- [Psiphon component, maintenance-connectivity behavior and legal notices](docs/PSIPHON.md)
- [Contributing](CONTRIBUTING.md)
- [Security policy](SECURITY.md)
- [Security design and audit rationale](docs/SECURITY-DESIGN.md)
- [Third-party notices](licenses/THIRD-PARTY-NOTICES.md)
- [AI assistance and project authorship](docs/AI-ASSISTANCE.md)

## Support and feedback

Bug reports and feature requests are welcome through [GitHub Issues](https://github.com/bigabius-source/openwrt/issues). Please include the OpenWrt version, architecture, Sulfat revision and relevant **redacted** diagnostics. Never post subscription URLs, credentials, access tokens, public IPs you want to keep private, or unredacted logs.

## License

Sulfat-specific files in this repository are licensed under **GNU GPL-3.0-only**; see the [LICENSE](LICENSE). Hiddify Core and other third-party components remain under their own respective licenses. The Hiddify Core license is included separately at [LICENSE-HIDDIFY-CORE-GPL-3.0.txt](licenses/LICENSE-HIDDIFY-CORE-GPL-3.0.txt). See [third-party notices](licenses/THIRD-PARTY-NOTICES.md).

---

<p align="center">
  <sub>Independent project · Built for OpenWrt · Powered by Hiddify Core</sub>
</p>
