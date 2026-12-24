# Installation and safety notes

## Requirements

- OpenWrt 25.12 or newer.
- x86_64 architecture.
- Root SSH access.
- Working access to at least one supported download route: the official GitHub release or Sulfat's pinned mirror for Core, and raw GitHub or jsDelivr for repository files. Network filters, DNS, TLS inspection and provider routing can affect these routes differently.
- `uhttpd` with TLS support for the public panel listener. The installer may install `uhttpd`, `libustream-wolfssl20201210` and `px5g-wolfssl` if missing. BusyBox `httpd` may still be used for the private loopback subscription relay.

The installer may install the small `jq` package if it is missing. It does not build or flash router firmware.

## Install

Run the one-line command from the [README](../README.md) as root. The installer first preserves the subscription data under /etc/sulfat, stops Sulfat-owned processes, removes the old volatile runtime under /tmp, and only then downloads the replacement. This frees the old runtime's space before the new Core archive and panel files are fetched. It tries the official Hiddify v6.1.1 release first and the pinned Sulfat release asset as a fallback; both must match the same pinned SHA-256. Repository files are fetched from the GitHub Contents API, with raw GitHub and jsDelivr fallbacks. If a download or validation fails after cleanup, the old volatile runtime is already gone: rerun install.sh after network access is restored. Persistent subscription data, the HTTPS certificate and router network/UCI settings remain on disk.

The installer reads the current LAN IPv4 address from UCI and starts the Sulfat panel on `https://<router-LAN-address>:8088`. It creates a self-signed certificate under `/etc/sulfat/subscriptions/` and protects the login session with an `HttpOnly`, `Secure`, `SameSite=Strict` cookie. The login uses the OpenWrt `rpcd` session API and accepts only `root`; Sulfat does not store the router password. The browser will show a trust warning for the self-signed certificate until you accept or install it as trusted. The installer does not rewrite the router’s existing LuCI/uhttpd configuration or change the LAN address/network/firewall UCI settings.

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

Use the dedicated `update-panel.sh` script for a panel refresh intended to preserve a running Core process and temporary state. The full installer performs a runtime reset and should not be treated as a harmless in-place panel refresh.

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
