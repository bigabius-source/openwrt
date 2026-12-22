# Sulfat Router

<p align="center">
  <img src="assets/sulfat-mark.svg" width="112" alt="Sulfat Router mark">
</p>

<h3 align="center">A lightweight proxy control panel for OpenWrt</h3>
<p align="center">
  <strong>Powered by Hiddify Core</strong> · OpenWrt 25.12+ · x86_64
</p>

<p align="center">
  <a href="https://github.com/bigabius-source/openwrt/actions/workflows/validate.yml"><img src="https://github.com/bigabius-source/openwrt/actions/workflows/validate.yml/badge.svg?branch=main" alt="Validation"></a>
  <a href="https://github.com/bigabius-source/openwrt/actions/workflows/core-smoke.yml"><img src="https://github.com/bigabius-source/openwrt/actions/workflows/core-smoke.yml/badge.svg?branch=main" alt="Hiddify Core smoke tests"></a>
  <img src="https://img.shields.io/badge/platform-OpenWrt%2025.12%2B-00A67D" alt="OpenWrt 25.12+">
  <img src="https://img.shields.io/badge/architecture-x86__64-64748b" alt="x86_64">
  <img src="https://img.shields.io/badge/status-experimental-orange" alt="Experimental">
</p>

Sulfat Router is an independent web application for managing proxy connectivity on an OpenWrt router. Sulfat-specific files in this repository are licensed under the GNU General Public License v3.0 (GPL-3.0). It brings subscription management, server selection, DNS options and split-routing controls into one lightweight panel.

Sulfat uses the **official [Hiddify Core](https://github.com/hiddify/hiddify-core)** as its proxy engine. The application and its interface are developed independently.

> **Project status:** experimental. The proxy panel and Core integration are under active development. Transparent router mode has not yet completed end-to-end validation on the target OpenWrt device. Do not treat this build as a production-ready, guaranteed LAN-wide VPN gateway.

## What it aims to provide

- A standalone web panel hosted directly on the router.
- Hiddify Core integration without requiring the Hiddify desktop/mobile application.
- Subscription import, saved subscription management and server selection.
- Server and connection status, diagnostics and logs.
- Separate DNS configuration for direct and proxy traffic.
- Split routing: Russian domains and IP ranges can be sent directly; other traffic can use the selected proxy.
- Manual domain/IP rules for direct and proxy routing.

### Regional routing note

`RU Direct` is intended primarily for users in Russia: Russian domains and IP ranges are routed directly. Examples that add YouTube domains (such as `youtube.com` and `googlevideo.com`) to **Always direct** also apply only when YouTube is reachable directly from the user's Russian network. Outside Russia, or on networks where YouTube needs a proxy, keep those domains in **Always through Sulfat** instead. These are manual routing choices; Sulfat does not infer the user's country automatically.
- A small bootstrap installer that stages the application under `/tmp`.

Features and behavior may change while the project is experimental. See [current implementation and limitations](docs/STATUS.md).

## Quick start

**Supported target:** OpenWrt 25.12 or newer, x86_64.

Connect to the router over SSH and run as root:

```sh
wget -O /tmp/sulfat-router-install.sh https://raw.githubusercontent.com/bigabius-source/openwrt/main/install.sh && sh /tmp/sulfat-router-install.sh
```

The installer first stages the Core and all panel files in a temporary directory, verifies the Core SHA-256 and archive, and only then replaces the active runtime. It tries the official Hiddify release and a pinned Sulfat mirror for Core, and uses raw GitHub with jsDelivr as a fallback for repository files. If staging fails, the existing panel is left in place. Because `/tmp` is cleared on reboot, an enabled boot service tries both raw GitHub and jsDelivr to restore the panel and Core. At least one reachable download route is still required during installation and boot. Saved subscriptions and the transparent-mode preference are kept under `/etc/sulfat`; the panel itself is not stored permanently.

To update the panel/runtime using the dedicated updater:

```sh
wget -O /tmp/sulfat-router-update-panel.sh https://raw.githubusercontent.com/bigabius-source/openwrt/main/update-panel.sh && sh /tmp/sulfat-router-update-panel.sh
```

Read [Installation and safety notes](docs/INSTALLATION.md) before installing. **The current panel has no login/password and uses unencrypted HTTP**, so anyone with access to the LAN may reach it. Keep it on a trusted, isolated LAN and never expose port 8088 to the internet. Keep SSH access available while testing. The installer is designed not to change the LAN address or rewrite network/firewall UCI settings, but you should still keep a router backup.

## Screenshots

Screenshots of the current panel will be added here after the interface is captured from a clean, reproducible test installation. We prefer real application screenshots over mockups.

## Hiddify Core attribution

Sulfat Router is **powered by Hiddify Core**:

- Upstream project: [Hiddify Core](https://github.com/hiddify/hiddify-core)
- Upstream release currently integrated: `v6.1.1` ([Sulfat mirror release and source archive](https://github.com/bigabius-source/openwrt/releases/tag/hiddify-core-v6.1.1))
- Upstream license: [GNU GPL-3.0](licenses/LICENSE-HIDDIFY-CORE-GPL-3.0.txt)
- Third-party attribution and redistribution notes: [THIRD-PARTY-NOTICES](licenses/THIRD-PARTY-NOTICES.md)

Hiddify Core is the work of its original authors. Sulfat is a separate project and is **not affiliated with, sponsored by, or endorsed by Hiddify**. The Hiddify name is used only to identify the upstream component on which this project depends. See [Hiddify Core details](docs/HIDDIFY-CORE.md).

## Documentation

- [Project status, supported platform and known limitations](docs/STATUS.md)
- [Installation, updates and safety notes](docs/INSTALLATION.md)
- [Hiddify Core attribution and licensing](docs/HIDDIFY-CORE.md)
- [Contributing](CONTRIBUTING.md)
- [Security policy](SECURITY.md)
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
