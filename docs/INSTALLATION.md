# Installation and safety notes

## Requirements

- OpenWrt 25.12 or newer.
- x86_64 architecture.
- Root SSH access.
- Working network access to GitHub release assets and raw GitHub files.
- An existing web server binary supported by the installer (BusyBox `httpd` or `uhttpd`).

The installer may install the small `jq` package if it is missing. It does not build or flash router firmware.

## Install

Run the one-line command from the [README](../README.md) as root. The script stages the application under `/tmp/sulfat-router` and validates the downloaded Core archive against its pinned SHA-256 checksum.

The installer reads the current LAN IPv4 address from UCI to print the panel address. It is designed not to change the LAN address or rewrite network/firewall UCI settings. Review the script before running it if you need to audit every action.

## Runtime and persistence

- Application binaries, panel files, working data and logs are staged under `/tmp/sulfat-router`.
- Saved subscription catalog data is stored under `/etc/sulfat/subscriptions`.
- The runtime directory in `/tmp` is volatile and is cleared on reboot.
- The enabled `sulfat-router` boot service automatically downloads and starts the panel and Hiddify Core again after reboot, even if transparent routing was disabled. It needs working internet access to GitHub; if GitHub is unreachable, the panel will not be restored by this mechanism.
- Saved subscription data and the transparent-mode preference are stored persistently under `/etc/sulfat`.
- Transparent routing is restored only if it was enabled before reboot. This behavior is experimental and must be tested on the target device.

**In short:** after a normal installation, you should not need to run the install command manually after every reboot. The panel is re-created from GitHub automatically. This is a boot-time download, not a permanently installed package; a failed download or boot script failure requires manual recovery.
- Keep a known-good router backup and a way to access the device over SSH.

## Network exposure

The current panel listens on the router's LAN address over HTTP and **does not require a login or password**. Anyone who can reach that LAN address and port can access the panel. HTTP also does not encrypt panel traffic. Do not forward its port from the internet, expose it through a public reverse proxy, or use it on an untrusted Wi-Fi/network. Restrict access at the network boundary until panel authentication and HTTPS are implemented.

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
