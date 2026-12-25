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
CORE_API="/tmp/.sulfat-core-release.$$.json"
CORE_PACKAGE="$CORE_STAGE/$CORE_ASSET"
CORE_ROOT="$CORE_STAGE/root"
mkdir -p "$CORE_STAGE" "$CORE_ROOT"
trap 'rm -f "$CORE_API" "$CORE_PACKAGE"; rm -rf "$CORE_ROOT"' EXIT HUP INT TERM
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
