# Third-party notices

## Hiddify Core

- Project: https://github.com/hiddify/hiddify-core
- Upstream release: v6.2.1
- License: GNU General Public License, version 3 (GPL-3.0)
- Upstream license text: `LICENSE-HIDDIFY-CORE-GPL-3.0.txt`
- Corresponding upstream source: the exact v6.2.1 source archive is distributed with the Sulfat mirror release.
- Binary redistributed without modification. The binary SHA-256 and checksums for the source archive and other mirror assets are published in the release's `SHA256SUMS` asset.

Sulfat Router is a separate project and is not the Hiddify project. Hiddify Core remains the work of its original authors and is redistributed under its upstream license.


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
