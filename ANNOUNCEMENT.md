# Introducing Sulfat Router

Sulfat Router is an independent, self-hosted web panel for managing proxy connectivity on OpenWrt. It brings subscription management, server selection, DNS options and split-routing controls together in a lightweight router-focused interface.

Sulfat uses the official [Hiddify Core](https://github.com/hiddify/hiddify-core) v6.2.1 as its proxy engine. The Core binary and matching upstream source archive are mirrored by the Sulfat project; the application and panel are developed independently.

- **Source code:** https://github.com/bigabius-source/openwrt
- **Supported target:** OpenWrt 25.12+ · x86_64
- **Sulfat license:** GNU GPL-3.0-only
- **Core license:** GNU GPL-3.0

Sulfat is not an official Hiddify product and is not affiliated with, sponsored by or endorsed by the Hiddify team. Hiddify Core remains the work of its original authors.

The project is experimental. Protocol support is documented conservatively: recognizing a subscription link does not guarantee that every configuration works, and transparent routing still requires broader device and network validation. Do not treat Sulfat as a production-ready, guaranteed LAN-wide VPN gateway.

Feedback, testing reports and contributions are welcome. Redact subscription URLs, credentials, tokens and private network details before sharing diagnostics.
