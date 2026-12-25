# Installation and safety notes

## Requirements

- OpenWrt 23.05 or newer (experimental; check the release's support status).
- A native OpenWrt package architecture with an exact matching Hiddify Core v6.2.1 `.apk` or `.ipk` asset. The current assets cover selected AArch64, ARM, MIPS/MIPSel, RISC-V64 and x86 package architectures—not every OpenWrt architecture. For example, there is no OpenWrt package asset for `powerpc`, `loongarch64`, `arc` or SH targets. Only x86_64 has been tested on Sulfat hardware.
- Root SSH access.
- Working access to Sulfat repository sources (raw GitHub or jsDelivr). On non-x86_64 architectures, the installer also needs access to the Hiddify Core v6.2.1 release metadata and matching package asset. Network filters, DNS, TLS inspection and provider routing can affect these routes differently.
- `uhttpd` with TLS support for the public panel listener. The installer may install `uhttpd`, `libustream-wolfssl20201210` and `px5g-wolfssl` if missing. BusyBox `httpd` may still be used for the private loopback subscription relay.

The installer may install the small `jq` package if it is missing. It does not build or flash router firmware.

## Install

Run the one-line command from the [README](../README.md) as root. Before stopping or replacing an existing runtime, the installer stages the required files separately. On x86_64 it downloads the pinned Hiddify Core v6.2.1 archive in parts from the Sulfat-owned `core-mirror-v6.2.1` branch and validates its pinned SHA-256. On other architectures it selects the exact `.apk` or `.ipk` package using the router's native package architecture. The GitHub Release API supplies only the download URL; the expected SHA-256 for each of the 62 supported OpenWrt package assets is independently pinned in Sulfat's `core-fetch.sh`. The binary is extracted into `/tmp` without installing the Core package onto flash. It then checks the Core version and required CLI commands. Panel files and RU geosite/geoip rule sets are fetched from this Sulfat repository. If staging or validation fails, the previous runtime is left in place.

The installer reads the current LAN IPv4 address from UCI and starts the Sulfat panel on `https://<router-LAN-address>:8088`. It creates a self-signed certificate under `/etc/sulfat/subscriptions/` and protects the login session with an `HttpOnly`, `Secure`, `SameSite=Strict` cookie. The login uses the OpenWrt `rpcd` session API and accepts only `root`; Sulfat does not store the router password. The browser will show a trust warning for the self-signed certificate until you accept or install it as trusted. The installer does not rewrite the router’s existing LuCI/uhttpd configuration or UCI network/firewall configuration. However, if a saved transparent-mode marker exists—or a saved subscription causes the default transparent mode to be enabled—the installer invokes Sulfat's router-mode handler to restore runtime routing rules. This can change active packet routing even though the persistent UCI configuration is not rewritten.

## Runtime and persistence

- Application binaries, panel files, working data and logs are staged under `/tmp/sulfat-router`.
- Saved subscription catalog data and the Sulfat HTTPS certificate/private key are stored under `/etc/sulfat/subscriptions`; the private key is mode `0600` and the directory is mode `0700`.
- The runtime directory in `/tmp` is volatile and is cleared on reboot. The installer requires at least 200000 KiB free in `/tmp` for a clean install and 350000 KiB when an existing runtime is present. These are staging-space thresholds, not a RAM minimum. The x86_64 test device's Core executable is 128.5 MiB; low-memory routers may fail the space gate or run out of memory even if the package architecture matches.
- The enabled `sulfat-router` boot service automatically attempts to restore the panel and Hiddify Core after reboot, even if transparent routing was disabled. It tries raw GitHub and then jsDelivr for the installer; the installer has its own Core and repository-file fallbacks. If all configured routes are unavailable, restoration waits for a later retry or manual recovery.
- Saved subscription data and the transparent-mode preference are stored persistently under `/etc/sulfat`.
- Transparent routing additionally requires `firewall4` + `nft`, `/dev/net/tun`, `modprobe`, and the `nfnetlink_queue` and `nft_queue` kernel modules. The installer does not install target-specific kernel modules. If these capabilities are unavailable, transparent routing cannot run; proxy-only mode may still work.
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
