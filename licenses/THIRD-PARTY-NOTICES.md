# Third-party notices

## Hiddify Core

- Project: https://github.com/hiddify/hiddify-core
- Upstream release: v6.2.1
- License: GNU General Public License, version 3 (GPL-3.0)
- Upstream license text: `LICENSE-HIDDIFY-CORE-GPL-3.0.txt`
- Corresponding upstream source: the exact v6.2.1 source archive is distributed with the Sulfat mirror release.
- Binary redistributed without modification. The binary SHA-256 and checksums for the source archive and other mirror assets are published in the release's `SHA256SUMS` asset.

Sulfat Router is a separate project and is not the Hiddify project. Hiddify Core remains the work of its original authors and is redistributed under its upstream license.


## Psiphon tunnel core (embedded dependency)

- Project: https://github.com/Psiphon-Labs/psiphon-tunnel-core
- Host component: Hiddify Core v6.2.1 (`https://github.com/hiddify/hiddify-core/tree/v6.2.1`)
- Go module version in the Hiddify Core v6.2.1 `go.mod`: `v1.0.11-0.20260202154140-a3384a551c62`
- Exact upstream source commit: `a3384a551c6243de67ae4d710ac4b4e80e4101b5`
- License: GNU General Public License, version 3.0 (GPL-3.0)
- License text: `LICENSE-PSIPHON-TUNNEL-CORE-GPL-3.0.txt`
- Corresponding source archive: [immutable upstream archive at the exact source commit](https://codeload.github.com/Psiphon-Labs/psiphon-tunnel-core/tar.gz/a3384a551c6243de67ae4d710ac4b4e80e4101b5). The Sulfat mirror workflow is configured to publish a copy, the license text and a SHA-256 entry with the [Hiddify Core v6.2.1 mirror release](https://github.com/bigabius-source/openwrt/releases/tag/hiddify-core-v6.2.1) when run.

Sulfat does not distribute a separate Psiphon executable; this is a dependency embedded in the Hiddify Core binary. The software license does not grant independent rights to use the hosted Psiphon network. See [Psiphon component and service-term notes](../docs/PSIPHON.md) and the [Psiphon Terms of Service](https://psiphon.ca/en/license). Psiphon is an independent project; Sulfat is not affiliated with or endorsed by Psiphon.

## Hiddify Geo RU rule sets

- Project: https://github.com/hiddify/hiddify-geo
- Upstream ref: `rule-set`
- Files redistributed unchanged: `country/geosite-ru.srs` and `country/geoip-ru.srs`
- License: GNU General Public License, version 3 (GPL-3.0)
- Upstream license text: `LICENSE-HIDDIFY-GEO-GPL-3.0.txt`
- Source paths, upstream Git blob IDs and SHA-256 checksums: `assets/rules/README.md` and `assets/rules/SHA256SUMS`

The two rule-set files are vendored in this repository. Router runtime downloads them from immutable Sulfat-owned GitHub content URLs and does not contact Hiddify Geo.

## Sulfat Router

Sulfat-specific files in this repository are licensed under GNU GPL-3.0-only; see the repository-root `LICENSE` file. This license applies to Sulfat's own files and does not replace or modify the separate upstream license for Hiddify Core.
