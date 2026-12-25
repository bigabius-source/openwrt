# Hiddify Core attribution

Sulfat Router uses the official Hiddify Core as its proxy engine. The currently integrated upstream version is **v6.2.1**.

## Upstream component

- Project: [Hiddify Core](https://github.com/hiddify/hiddify-core)
- Integrated upstream version: `v6.2.1`
- Upstream source tag: [hiddify-core v6.2.1](https://github.com/hiddify/hiddify-core/tree/v6.2.1)
- Upstream license: GNU General Public License v3.0 (GPL-3.0)
- Sulfat mirror release: [Hiddify Core v6.2.1](https://github.com/bigabius-source/openwrt/releases/tag/hiddify-core-v6.2.1)
- Sulfat split-mirror branch: `core-mirror-v6.2.1`
- License text included in this repository: [LICENSE-HIDDIFY-CORE-GPL-3.0.txt](../licenses/LICENSE-HIDDIFY-CORE-GPL-3.0.txt)

On x86_64, the installer downloads the split archive from the Sulfat-owned branch through raw GitHub, with jsDelivr as a fallback. It verifies the manifest version, pinned SHA-256 checksum, archive structure and executable version. On other OpenWrt package architectures, it selects the matching `.apk` or `.ipk` asset from the exact upstream v6.2.1 release. The release API is used only to locate the asset: the expected SHA-256 for every supported OpenWrt package asset is independently pinned in Sulfat's `core-fetch.sh` (62 `.apk`/`.ipk` assets), then checked before extraction. The Core package itself is not installed onto the router's flash. The mirror workflow publishes the x86_64 binary archive, its split download parts, the matching upstream source archive, license text, manifest and checksums as assets of the Sulfat mirror release.

On x86_64, normal installation, panel updates and boot recovery use Sulfat-controlled sources and do not contact Hiddify. On other architectures, installation contacts the pinned Hiddify Core release to obtain its architecture-specific package; it does not follow a moving `latest` tag. Panel updates and boot recovery continue to use Sulfat-controlled sources.

## Embedded Psiphon dependency

Hiddify Core v6.2.1 includes the upstream `Psiphon-Labs/psiphon-tunnel-core` Go module as a dependency. The exact module pseudo-version, source commit, GPL-3.0 notice, corresponding source archive and service-use caveats are documented in [Psiphon component and maintenance-connectivity notes](PSIPHON.md) and [third-party notices](../licenses/THIRD-PARTY-NOTICES.md). Sulfat does not distribute a separate Psiphon executable.

## Relationship between the projects

Sulfat Router is an independent project. It is not an official Hiddify product and is not affiliated with, sponsored by or endorsed by the Hiddify team.

“Hiddify” and “Hiddify Core” identify the upstream project and software component. All trademarks and project names belong to their respective owners.

## License compliance

Hiddify Core remains subject to GPL-3.0. The mirror release includes the corresponding upstream source archive for the exact v6.2.1 tag, together with the applicable license and checksums. If the upstream Core is modified in a future mirror, the modifications must be documented and the corresponding source made available under the applicable GPL terms.

Sulfat-specific files in this repository are licensed under GNU GPL-3.0-only; see the repository-root `LICENSE` file. This is a separate licensing notice for Sulfat's own files. It does not replace, modify or supersede the license of Hiddify Core or any other third-party component.
