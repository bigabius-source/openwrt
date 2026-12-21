# OpenWrt Router Proxy

Standalone web application for OpenWrt 25.12+ (x86_64), using Hiddify Core as the proxy engine.

> **Development status:** initial project documentation. The application and bootstrap script are not yet published.

## Goals

- Provide a standalone web panel instead of LuCI.
- Use Hiddify Core for proxy processing.
- Support OpenWrt 25.12+ on x86_64.
- Run the application and its working data from `/tmp`.
- Keep the router clean after reboot: no persistent installation, configuration, subscriptions, or selected server.
- Allow the user to start the application manually with a bootstrap script that downloads the required release files from this GitHub repository.
- Provide subscription import, server selection, connection status, DNS settings, and routing controls in the web panel.

## Runtime model

The intended workflow is:

1. The user runs the bootstrap script on the router.
2. The script downloads the published application bundle and the compatible Hiddify Core build.
3. Runtime files are prepared under `/tmp`.
4. The user opens the web panel and imports a subscription or configuration.
5. The user selects a server and starts or stops the proxy.
6. A router reboot clears the runtime installation and user configuration.

The bootstrap command and download URLs will be documented here after the first working release is published.

## Target platform

- OpenWrt 25.12 or newer
- x86_64
- Hiddify Core Linux x86_64 musl build

## Safety and network access

The application must not overwrite the router's LAN address or existing network configuration during startup. Router-mode networking changes must be explicit, reversible, and validated before they are applied.

## Project status

This repository is the dedicated home for the new standalone OpenWrt application. It is separate from the earlier Sulfat package project.

No production installer or release is available yet.
