# Installation and safety notes

## Platform selection

Two installer tracks are documented:

- **Main branch (`main`) — device-tested target:** OpenWrt 25.12+ on x86_64. Use the main-branch command in the [README](../README.md) for the established target.
- **Universal test branch (`test/universal-openwrt-platform`) — experimental:** OpenWrt 23.05+ with architecture/package selection for APK or OPKG. [Universal installer script](https://raw.githubusercontent.com/bigabius-source/openwrt/test/universal-openwrt-platform/install.sh). This branch has been physically tested on OpenWrt 25.12.2 x86_64 only. Other architecture packages are pinned and audited, but are not hardware-validated.

The universal installer checks platform identity and selected capabilities. Transparent router mode requires compatible `firewall4` and `nftables`, plus usable TUN and NFQUEUE support. When those router-mode capabilities are absent, installation may be limited to proxy-only mode. A supported CPU package name alone does not guarantee that the Core can run correctly with the device's kernel, libc, storage, RAM or vendor modifications.

## Requirements

For the **main-branch installer**:

- OpenWrt 25.12 or newer.
- x86_64 architecture.

For the **universal test installer**, see the platform-selection notes above; the minimum release gate is OpenWrt 23.05+, subject to package and runtime compatibility.
- Root SSH access.
- Working access to at least one Sulfat-controlled download route: the pinned Core release mirror and the Sulfat repository's raw GitHub/jsDelivr copies. Network filters, DNS, TLS inspection and provider routing can affect these routes differently.
- `uhttpd` with TLS support for the public panel listener. The installer may install `uhttpd`, `libustream-wolfssl20201210` and `px5g-wolfssl` if missing. BusyBox `httpd` may still be used for the private loopback subscription relay.

The installer may install the small `jq` package if it is missing. It does not build or flash router firmware.

## Install

Run the command for the intended installer track from the [README](../README.md) as root. Do not substitute the test-branch installer for the main-branch installer unless you intend to test the experimental multi-architecture path. Before stopping or replacing an existing runtime, the installer downloads required files into a separate staging directory. It downloads the pinned Hiddify Core v6.2.1 archive in 8 MiB parts from the Sulfat-owned `core-mirror-v6.2.1` branch through raw GitHub, with jsDelivr as a fallback. The installer validates the manifest version and pinned SHA-256, checks the tar archive, then checks the Core version and required CLI commands. Panel files and RU geosite/geoip rule sets are fetched from this Sulfat repository; repository-file mirrors use raw GitHub and jsDelivr. If staging or validation fails, the previous runtime is left in place.

The installer reads the current LAN IPv4 address from UCI and starts the Sulfat panel on `https://<router-LAN-address>:8088`. It creates a self-signed certificate under `/etc/sulfat/subscriptions/` and protects the login session with an `HttpOnly`, `Secure`, `SameSite=Strict` cookie. The login uses the OpenWrt `rpcd` session API and accepts only `root`; Sulfat does not store the router password. The browser will show a trust warning for the self-signed certificate until you accept or install it as trusted. The installer does not rewrite the router’s existing LuCI/uhttpd configuration or UCI network/firewall configuration. However, if a saved transparent-mode marker exists—or a saved subscription causes the default transparent mode to be enabled—the installer invokes Sulfat's router-mode handler to restore runtime routing rules. This can change active packet routing even though the persistent UCI configuration is not rewritten.

## Runtime and persistence

- Application binaries, panel files, working data and logs are staged under `/tmp/sulfat-router`.
- Saved subscription catalog data and the Sulfat HTTPS certificate/private key are stored under `/etc/sulfat/subscriptions`; the private key is mode `0600` and the directory is mode `0700`.
- The runtime directory in `/tmp` is volatile and is cleared on reboot.
- The enabled `sulfat-router` boot service automatically attempts to restore the panel and Hiddify Core after reboot, even if transparent routing was disabled. It tries raw GitHub and then jsDelivr for the installer; the installer has its own Core and repository-file fallbacks. If all configured routes are unavailable, restoration waits for a later retry or manual recovery.
- Saved subscription data and the transparent-mode preference are stored persistently under `/etc/sulfat`.
- Transparent routing is restored only if it was enabled before reboot. This behavior is experimental and must be tested on the target device.

**In short:** after a normal installation, you should not need to run the install command manually after every reboot. The panel is re-created by a boot-time download, not stored as a permanent package. Automatic recovery depends on at least one configured download route being reachable; no installer can guarantee access through every ISP, DNS setup, firewall or regional network restriction.
- Keep a known-good router backup and a way to access the device over SSH.

## Network exposure

The public panel listener is HTTPS-only and bound to the router's LAN IPv4 address on port `8088`. All browser-facing CGI endpoints require a valid `rpcd` session for `root`. The login and session are checked server-side; hiding the page in JavaScript is not the security boundary. The subscription relay and Core API remain bound to loopback. The self-signed certificate encrypts traffic but is not automatically trusted by browsers. Never forward port 8088 to the internet or expose it through a public reverse proxy.

The local Core control endpoints are intended to remain bound to loopback. Do not change them to listen on all interfaces.

## Updating

Use the dedicated `update-panel.sh` script for a panel refresh intended to preserve a running Core process and temporary state. The updater stages and validates the new files before switching the panel; allow approximately **5 minutes** for the operation. Keep the panel page open, do not power off the router, and wait for its completion message before reloading. The full installer performs a runtime reset and should not be treated as a harmless in-place panel refresh.

After installation or a panel update, LuCI exposes a **Services → Sulfat** shortcut that opens the HTTPS panel on port `8088`. This is only a navigation entry; it does not add firewall rules or alter network configuration.

## Recovery

Before experimenting with transparent routing:
- Keep SSH open in a separate terminal.
- Save a router configuration backup.
- Know how to disable the Sulfat boot hook and restore network access locally.
- Do not test remotely on a router whose only management path depends on the tunnel being tested.

## Reporting a problem

Include:
- OpenWrt release and target architecture.
- Sulfat commit or release.
- The exact action that failed.
- Relevant diagnostic output with subscription links, credentials, tokens and private addresses redacted.
