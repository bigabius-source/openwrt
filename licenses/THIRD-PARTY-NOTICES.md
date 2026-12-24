# Third-party notices

## Hiddify Core

- Project: https://github.com/hiddify/hiddify-core
- Upstream release: v6.1.1
- License: GNU General Public License, version 3 (GPL-3.0)
- Upstream license text: `LICENSE-HIDDIFY-CORE-GPL-3.0.txt`
- Corresponding upstream source: the upstream `v6.1.1` tag currently no longer resolves (GitHub returns 404). A matching retained source snapshot has not yet been restored.
- Binary redistributed without modification. Its SHA-256 is published in the Sulfat Router GitHub Release asset checksum file.

Sulfat Router is a separate project and is not the Hiddify project. Hiddify Core remains the work of its original authors and is redistributed under its upstream license. **Source-availability limitation:** the exact v6.1.1 source archive is currently missing from the Sulfat Release because an interrupted asset replacement failed while uploading it. The upstream v6.1.1 tag currently returns 404. Restore a verified matching source archive before describing this release as a complete corresponding-source distribution.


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
