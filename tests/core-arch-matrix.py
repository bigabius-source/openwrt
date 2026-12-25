#!/usr/bin/env python3
"""Static compatibility matrix for the pinned Hiddify Core OpenWrt packages."""
from pathlib import Path
import re

core = Path("core-fetch.sh").read_text()
entries = re.findall(
    r'^  (hiddify-core[^)]*)\) CORE_PINNED_SHA256="([0-9a-f]{64})" ;;$',
    core, re.M
)
assert len(entries) == 62, f"Expected 62 pinned packages, found {len(entries)}"

packages = {}
for filename, digest in entries:
    if filename.endswith(".apk"):
        match = re.fullmatch(r"hiddify-core-6\.2\.1-r0_(.+)\.apk", filename)
        kind = "apk"
    elif filename.endswith(".ipk"):
        match = re.fullmatch(r"hiddify-core_6\.2\.1_(.+)\.ipk", filename)
        kind = "ipk"
    else:
        raise AssertionError(f"Unexpected package extension: {filename}")
    assert match, f"Malformed Core package filename: {filename}"
    arch = match.group(1)
    assert arch not in packages.setdefault(kind, {}), f"Duplicate {kind} architecture: {arch}"
    packages[kind][arch] = (filename, digest)

assert set(packages) == {"apk", "ipk"}, packages.keys()
assert set(packages["apk"]) == set(packages["ipk"]), (
    "APK/IPK architecture sets differ",
    sorted(set(packages["apk"]) - set(packages["ipk"])),
    sorted(set(packages["ipk"]) - set(packages["apk"])),
)
assert len(packages["apk"]) == 31, f"Expected 31 architecture pairs, got {len(packages['apk'])}"

required = {
    "x86_64", "aarch64_generic", "aarch64_cortex-a53",
    "arm_cortex-a7", "arm_arm926ej-s",
    "mipsel_24kc", "mips_24kc", "mips64el_mips64r2",
    "riscv64_generic",
}
assert required <= set(packages["apk"]), (
    "Missing representative architecture packages",
    sorted(required - set(packages["apk"])),
)

for kind, arch_map in packages.items():
    for arch, (filename, digest) in arch_map.items():
        assert len(digest) == 64 and re.fullmatch(r"[0-9a-f]{64}", digest)
        assert f'CORE_ASSET="hiddify-core-${{CORE_VERSION}}-r0_${{SULFAT_PACKAGE_ARCH}}.apk"' in core if kind == "apk" else f'CORE_ASSET="hiddify-core_${{CORE_VERSION}}_${{SULFAT_PACKAGE_ARCH}}.ipk"' in core

# Unknown architectures must fail closed instead of downloading an unpinned binary.
assert 'No Sulfat-pinned SHA-256 for $CORE_ASSET; refusing unpinned Core package.' in core
assert 'CORE_ACTUAL=$(sha256sum "$CORE_PACKAGE"' in core
assert 'CORE_ACTUAL" = "$CORE_PINNED_SHA256"' in core

print(f"Core package matrix verified: {len(packages['apk'])} architectures, APK+IPK, 62 pinned checksums.")
print("Representative ARM64, ARMv7/ARMv5, MIPS/MIPSel, MIPS64 and RISC-V64 targets are present.")
print("Unknown or unpinned package architectures fail closed.")
