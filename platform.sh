#!/bin/sh
# Sulfat platform adapter. POSIX shell; no Bash, Python, GNU-only utilities or persistent writes.
SULFAT_PLATFORM_LIB_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)

sulfat_platform_detect() {
  SULFAT_OS=openwrt
  SULFAT_RELEASE=unknown
  SULFAT_ARCH=$(uname -m 2>/dev/null || echo unknown)
  SULFAT_PACKAGE_MANAGER=none
  SULFAT_PACKAGE_ARCH=unknown
  SULFAT_INIT=procd
  SULFAT_FIREWALL=unknown
  SULFAT_HAS_NFT=0
  SULFAT_HAS_FW4=0
  SULFAT_HAS_TUN=0
  SULFAT_HAS_NFQUEUE=0
  SULFAT_RAM_KB=0
  SULFAT_TMP_KB=0
  SULFAT_OVERLAY_KB=0

  if [ -r /etc/openwrt_release ]; then
    . /etc/openwrt_release
    SULFAT_RELEASE=${DISTRIB_RELEASE:-unknown}
  else
    SULFAT_OS=unknown
  fi

  if command -v apk >/dev/null 2>&1 && [ -d /etc/apk ]; then
    SULFAT_PACKAGE_MANAGER=apk
    SULFAT_PACKAGE_ARCH=$(apk --print-arch 2>/dev/null | head -n 1)
  elif command -v opkg >/dev/null 2>&1; then
    SULFAT_PACKAGE_MANAGER=opkg
    SULFAT_PACKAGE_ARCH=$(opkg print-architecture 2>/dev/null | awk 'NF >= 2 { arch=$2 } END { print arch }')
  fi

  if command -v nft >/dev/null 2>&1; then SULFAT_HAS_NFT=1; fi
  if command -v fw4 >/dev/null 2>&1; then SULFAT_HAS_FW4=1; fi
  if [ -c /dev/net/tun ] || [ -d /sys/module/tun ]; then SULFAT_HAS_TUN=1; fi
  if [ -d /sys/module/nfnetlink_queue ] && [ -d /sys/module/nft_queue ]; then SULFAT_HAS_NFQUEUE=1; fi
  [ "$SULFAT_HAS_FW4" = 1 ] && SULFAT_FIREWALL=firewall4
  [ "$SULFAT_HAS_NFT" = 1 ] && [ "$SULFAT_HAS_FW4" != 1 ] && SULFAT_FIREWALL=nftables
  grep -E '^MemTotal:' /proc/meminfo 2>/dev/null | awk '{print $2}' | {
    read value || value=0
    SULFAT_RAM_KB=${value:-0}
  }
  SULFAT_TMP_KB=$(df -Pk /tmp 2>/dev/null | awk 'NR==2 {print $4}')
  SULFAT_OVERLAY_KB=$(df -Pk /overlay 2>/dev/null | awk 'NR==2 {print $4}')
  SULFAT_TMP_KB=${SULFAT_TMP_KB:-0}
  SULFAT_OVERLAY_KB=${SULFAT_OVERLAY_KB:-0}
  [ -n "$SULFAT_PACKAGE_ARCH" ] || SULFAT_PACKAGE_ARCH=unknown
}

sulfat_platform_version_supported() {
  version=$1
  major=${version%%.*}
  rest=${version#*.}
  minor=${rest%%.*}
  case "$major:$minor" in *[!0-9:]*|:*) return 1;; esac
  [ "$major" -gt 23 ] 2>/dev/null && return 0
  [ "$major" -eq 23 ] 2>/dev/null && [ "$minor" -ge 5 ] 2>/dev/null && return 0
  return 1
}

sulfat_platform_report() {
  printf 'os=%s\nrelease=%s\nkernel_arch=%s\npackage_manager=%s\npackage_arch=%s\ninit=%s\nfirewall=%s\nnft=%s\nfw4=%s\ntun=%s\nnfqueue=%s\nram_kb=%s\ntmp_free_kb=%s\noverlay_free_kb=%s\n' \
    "$SULFAT_OS" "$SULFAT_RELEASE" "$SULFAT_ARCH" "$SULFAT_PACKAGE_MANAGER" \
    "$SULFAT_PACKAGE_ARCH" "$SULFAT_INIT" "$SULFAT_FIREWALL" "$SULFAT_HAS_NFT" \
    "$SULFAT_HAS_FW4" "$SULFAT_HAS_TUN" "$SULFAT_HAS_NFQUEUE" "$SULFAT_RAM_KB" \
    "$SULFAT_TMP_KB" "$SULFAT_OVERLAY_KB"
}

sulfat_platform_require_install() {
  [ "$SULFAT_OS" = openwrt ] || { echo "Sulfat requires OpenWrt." >&2; return 1; }
  sulfat_platform_version_supported "$SULFAT_RELEASE" || {
    echo "Sulfat currently requires OpenWrt 23.05 or newer; detected $SULFAT_RELEASE." >&2
    return 1
  }
  [ "$SULFAT_PACKAGE_MANAGER" != none ] || {
    echo "Neither apk nor opkg was found; the package manager is unsupported." >&2
    return 1
  }
  [ "$SULFAT_PACKAGE_ARCH" != unknown ] || {
    echo "Could not determine the OpenWrt package architecture." >&2
    return 1
  }
  command -v wget >/dev/null 2>&1 || { echo "wget is required." >&2; return 1; }
  command -v tar >/dev/null 2>&1 || { echo "tar is required." >&2; return 1; }
}
