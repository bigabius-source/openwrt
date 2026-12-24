# Hiddify Core attribution

Sulfat Router uses the official Hiddify Core as its proxy engine.

## Upstream component

- Project: [Hiddify Core](https://github.com/hiddify/hiddify-core)
- Integrated upstream version: `v6.1.1`
- Upstream license: GNU General Public License v3.0 (GPL-3.0)
- Upstream source for this version: [hiddify-core v6.1.1](https://github.com/hiddify/hiddify-core/tree/v6.1.1)
- License text included in this repository: [LICENSE-HIDDIFY-CORE-GPL-3.0.txt](../licenses/LICENSE-HIDDIFY-CORE-GPL-3.0.txt)

The Core binary was originally obtained from the upstream project and is mirrored in the Sulfat-owned Release and as a split archive on the `core-mirror-v6.1.1` branch. The router installer downloads the split archive from raw GitHub with a jsDelivr fallback, verifies the manifest version and pinned SHA-256 checksum, and validates the archive before installation. Only the optional maintainer mirror workflow contacts upstream when deliberately refreshing the bundled Core version; normal installation, updates and boot recovery do not contact Hiddify. The [Sulfat mirror release](https://github.com/bigabius-source/openwrt/releases/tag/hiddify-core-v6.1.1) currently contains the binary, license text and SHA-256 checksum. **The matching v6.1.1 source archive is currently missing from the release.** The upstream `v6.1.1` tag no longer resolves, so a retained exact source snapshot is required before the mirror can be treated as a complete corresponding-source distribution. Do not claim that the source archive is currently attached. Consult [THIRD-PARTY-NOTICES](../licenses/THIRD-PARTY-NOTICES.md) for this limitation.

## Relationship between the projects

Sulfat Router is an independent project. It is not an official Hiddify product and is not affiliated with, sponsored by, or endorsed by the Hiddify team.

“Hiddify” and “Hiddify Core” identify the upstream project and software component. All trademarks and project names belong to their respective owners.

## License compliance

Hiddify Core remains subject to GPL-3.0. When redistributing the Core binary, retain the applicable license and notices and provide the corresponding source as required by the license. If the upstream Core is modified, clearly document the modifications and ensure the corresponding source is made available under the applicable GPL terms.

Sulfat-specific files in this repository are licensed under GNU GPL-3.0-only; see the repository-root `LICENSE` file. This is a separate licensing notice for Sulfat's own files. It does not replace, modify or supersede the license of Hiddify Core or any other third-party component.
