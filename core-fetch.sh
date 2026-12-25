#!/bin/sh
# Stage the exact OpenWrt Core package for this router without installing it on the flash.
set -eu
CORE_STAGE=${1:?Core staging directory is required}
CORE_VERSION=${2:?Core version is required}
. "${SULFAT_PLATFORM_LIB:-/tmp/sulfat-router/platform.sh}"
sulfat_platform_detect
case "$SULFAT_PACKAGE_MANAGER" in
  apk) CORE_ASSET="hiddify-core-${CORE_VERSION}-r0_${SULFAT_PACKAGE_ARCH}.apk" ;;
  opkg) CORE_ASSET="hiddify-core_${CORE_VERSION}_${SULFAT_PACKAGE_ARCH}.ipk" ;;
  *) echo "Unsupported OpenWrt package manager: $SULFAT_PACKAGE_MANAGER" >&2; exit 1 ;;
esac
CORE_TAG="v$CORE_VERSION"
if [ "$SULFAT_PACKAGE_ARCH" = x86_64 ]; then
  # Preserve the already-proven Sulfat mirror path for the existing x86_64 target.
  MIRROR_BRANCH=core-mirror-v6.2.1
  MIRROR_RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/$MIRROR_BRANCH/core"
  MIRROR_CDN="https://cdn.jsdelivr.net/gh/bigabius-source/openwrt@$MIRROR_BRANCH/core"
  MIRROR_DIR="$CORE_STAGE/mirror"
  mkdir -p "$MIRROR_DIR" "$CORE_STAGE/root"
  wget -q -O "$MIRROR_DIR/manifest" "$MIRROR_RAW/manifest" || {
    rm -f "$MIRROR_DIR/manifest"
    wget -q -O "$MIRROR_DIR/manifest" "$MIRROR_CDN/manifest" || true
  }
  [ -s "$MIRROR_DIR/manifest" ] || { echo "Could not retrieve the pinned Sulfat x86_64 Core mirror." >&2; exit 1; }
  MIRROR_PARTS=$(sed -n 's/^parts=//p' "$MIRROR_DIR/manifest" | head -n 1)
  MIRROR_SHA=$(sed -n 's/^sha256=//p' "$MIRROR_DIR/manifest" | head -n 1)
  MIRROR_VERSION=$(sed -n 's/^version=//p' "$MIRROR_DIR/manifest" | head -n 1)
  [ "$MIRROR_VERSION" = "v$CORE_VERSION" ] || { echo "Sulfat Core mirror version mismatch." >&2; exit 1; }
  [ "$MIRROR_SHA" = 81252178a934671db5be1dfd47545f644621ce25904921db2dd1b3de9f7e1c0d ] || { echo "Sulfat Core mirror checksum pin mismatch." >&2; exit 1; }
  case "$MIRROR_PARTS" in ''|*[!0-9]*) echo "Invalid Core mirror part count." >&2; exit 1;; esac
  [ "$MIRROR_PARTS" -ge 1 ] && [ "$MIRROR_PARTS" -le 64 ] || { echo "Invalid Core mirror part count." >&2; exit 1; }
  : > "$CORE_STAGE/core.tar.gz"
  i=0
  while [ "$i" -lt "$MIRROR_PARTS" ]; do
    part=$(printf 'part-%03d' "$i")
    if ! wget -q -O "$MIRROR_DIR/$part" "$MIRROR_RAW/$part" || [ ! -s "$MIRROR_DIR/$part" ]; then
      rm -f "$MIRROR_DIR/$part"
      wget -q -O "$MIRROR_DIR/$part" "$MIRROR_CDN/$part" || { echo "Could not download Core mirror part $part." >&2; exit 1; }
    fi
    cat "$MIRROR_DIR/$part" >> "$CORE_STAGE/core.tar.gz"
    rm -f "$MIRROR_DIR/$part"
    i=$((i + 1))
  done
  actual=$(sha256sum "$CORE_STAGE/core.tar.gz" | awk '{print $1}')
  [ "$actual" = "$MIRROR_SHA" ] || { echo "Sulfat Core mirror SHA-256 mismatch." >&2; exit 1; }
  tar -tzf "$CORE_STAGE/core.tar.gz" >/dev/null 2>&1 || { echo "Sulfat Core archive is damaged." >&2; exit 1; }
  tar -xzf "$CORE_STAGE/core.tar.gz" -C "$CORE_STAGE/root"
  CORE_BIN=$(find "$CORE_STAGE/root" -type f -name hiddify-core | head -n 1)
  [ -n "$CORE_BIN" ] || { echo "Sulfat Core mirror contains no hiddify-core binary." >&2; exit 1; }
  cp "$CORE_BIN" "$CORE_STAGE/hiddify-core"
  chmod 0755 "$CORE_STAGE/hiddify-core"
  rm -rf "$MIRROR_DIR" "$CORE_STAGE/core.tar.gz" "$CORE_STAGE/root"
  echo "Staged the pinned Sulfat x86_64 Core mirror (SHA-256 verified)."
  exit 0
fi
CORE_API="/tmp/.sulfat-core-release.$.json"
CORE_PACKAGE="$CORE_STAGE/$CORE_ASSET"
CORE_ROOT="$CORE_STAGE/root"
mkdir -p "$CORE_STAGE" "$CORE_ROOT"
cleanup_core_stage() { rm -f "$CORE_API" "$CORE_PACKAGE"; rm -rf "$CORE_ROOT"; }
trap cleanup_core_stage EXIT
trap 'exit 1' HUP INT TERM
echo "Resolving pinned Hiddify Core $CORE_TAG asset for $SULFAT_PACKAGE_ARCH ($SULFAT_PACKAGE_MANAGER)…"
wget -q -O "$CORE_API" "https://api.github.com/repos/hiddify/hiddify-core/releases/tags/$CORE_TAG" || {
  echo "Could not retrieve pinned Hiddify Core release metadata." >&2; exit 1;
}
CORE_ASSET_DATA=$(jq -r --arg name "$CORE_ASSET" '.assets[]? | select(.name == $name) | [.browser_download_url, (.digest // "")] | @tsv' "$CORE_API" | head -n 1)
[ -n "$CORE_ASSET_DATA" ] || {
  echo "No Hiddify Core package for OpenWrt architecture $SULFAT_PACKAGE_ARCH ($CORE_ASSET)." >&2
  exit 1
}
CORE_URL=${CORE_ASSET_DATA%%	*}
CORE_DIGEST=${CORE_ASSET_DATA#*	}
case "$CORE_DIGEST" in sha256:[0-9a-fA-F]*) CORE_DIGEST=${CORE_DIGEST#sha256:};; *) echo "Release asset has no trusted SHA-256 digest." >&2; exit 1;; esac
wget -q -O "$CORE_PACKAGE" "$CORE_URL" || { echo "Could not download $CORE_ASSET." >&2; exit 1; }
CORE_ACTUAL=$(sha256sum "$CORE_PACKAGE" | awk '{print $1}')
[ "$CORE_ACTUAL" = "$CORE_DIGEST" ] || { echo "SHA-256 mismatch for $CORE_ASSET." >&2; exit 1; }

case "$SULFAT_PACKAGE_MANAGER" in
  apk)
    apk extract --allow-untrusted --destination "$CORE_ROOT" "$CORE_PACKAGE" >/dev/null
    ;;
  opkg)
    opkg --offline-root "$CORE_ROOT" install --force-depends "$CORE_PACKAGE" >/dev/null
    ;;
esac
CORE_BIN=$(find "$CORE_ROOT" -type f -name hiddify-core | head -n 1)
[ -n "$CORE_BIN" ] || { echo "The OpenWrt Core package did not contain hiddify-core." >&2; exit 1; }
cp "$CORE_BIN" "$CORE_STAGE/hiddify-core"
chmod 0755 "$CORE_STAGE/hiddify-core"
[ -x "$CORE_STAGE/hiddify-core" ] || { echo "Could not stage executable Hiddify Core." >&2; exit 1; }
echo "Staged $CORE_ASSET (SHA-256 verified) for $SULFAT_PACKAGE_ARCH."
