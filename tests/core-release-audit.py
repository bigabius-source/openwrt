#!/usr/bin/env python3
"""Compare Sulfat's immutable Core package pins with the exact upstream release."""
from pathlib import Path
import json
import re
import urllib.request

core = Path("core-fetch.sh").read_text()
pins = dict(re.findall(
    r'^  (hiddify-core[^)]*)\) CORE_PINNED_SHA256="([0-9a-f]{64})" ;;$',
    core, re.M
))
assert len(pins) == 62, f"Expected 62 pins, found {len(pins)}"

request = urllib.request.Request(
    "https://api.github.com/repos/hiddify/hiddify-core/releases/tags/v6.2.1",
    headers={"Accept": "application/vnd.github+json", "User-Agent": "Sulfat-Core-architecture-audit"},
)
with urllib.request.urlopen(request, timeout=45) as response:
    release = json.load(response)

assert release.get("tag_name") == "v6.2.1", release.get("tag_name")
assets = {asset["name"]: asset for asset in release.get("assets", [])}
missing = sorted(set(pins) - set(assets))
assert not missing, f"Pinned packages missing from v6.2.1 release: {missing}"

mismatches = []
missing_digest = []
for name, expected in pins.items():
    digest = assets[name].get("digest") or ""
    if not digest.startswith("sha256:"):
        missing_digest.append(name)
    elif digest.removeprefix("sha256:") != expected:
        mismatches.append((name, expected, digest))

assert not missing_digest, f"Upstream release has no SHA-256 metadata for: {missing_digest}"
assert not mismatches, f"Upstream digest differs from Sulfat pin: {mismatches}"

print(f"Verified all {len(pins)} pinned APK/IPK checksums against upstream release {release['tag_name']}.")
print(f"Release assets inspected: {len(assets)}; no missing package or checksum mismatch.")
