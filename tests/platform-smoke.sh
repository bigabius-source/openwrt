#!/bin/sh
set -eu
. ./platform.sh

sulfat_platform_version_supported 23.05.0
sulfat_platform_version_supported 24.10.0
sulfat_platform_version_supported 25.12.0
sulfat_platform_version_supported 26.01.0
if sulfat_platform_version_supported 22.03.7; then
  echo "OpenWrt 22.03 must not pass the initial support floor" >&2
  exit 1
fi
if sulfat_platform_version_supported unknown; then
  echo "Unknown release must not pass the support check" >&2
  exit 1
fi

sulfat_platform_detect
case "$SULFAT_PACKAGE_MANAGER" in apk|opkg|none) ;; *) exit 1;; esac
case "$SULFAT_HAS_NFT:$SULFAT_HAS_FW4:$SULFAT_HAS_TUN:$SULFAT_HAS_NFQUEUE" in
  *[!01:]* ) echo "Capability flags must be boolean" >&2; exit 1;;
esac
sulfat_platform_report >/dev/null
SULFAT_HAS_NFT=1 SULFAT_HAS_FW4=1
sulfat_platform_router_supported
SULFAT_HAS_NFT=1 SULFAT_HAS_FW4=0
if sulfat_platform_router_supported; then
  echo "Transparent routing must require firewall4." >&2
  exit 1
fi
SULFAT_HAS_NFT=0 SULFAT_HAS_FW4=1
if sulfat_platform_router_supported; then
  echo "Transparent routing must require nftables." >&2
  exit 1
fi
echo "Platform adapter version and capability checks passed."
