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
  mv "$CORE_BIN" "$CORE_STAGE/hiddify-core"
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
# The release API is used only to locate the asset. Its digest is not a trust anchor:
# every supported package checksum is pinned in this Sulfat-controlled script.
CORE_URL=$(jq -r --arg name "$CORE_ASSET" '.assets[]? | select(.name == $name) | .browser_download_url' "$CORE_API" | head -n 1)
[ -n "$CORE_URL" ] && [ "$CORE_URL" != null ] || {
  echo "No Hiddify Core package for OpenWrt architecture $SULFAT_PACKAGE_ARCH ($CORE_ASSET)." >&2
  exit 1
}
CORE_PINNED_SHA256=""
case "$CORE_ASSET" in
  hiddify-core-6.2.1-r0_aarch64_cortex-a53.apk) CORE_PINNED_SHA256="efdbd6803290aeededd50100916178f31cc4e5b0a2350a3154d0453e56f5c49b" ;;
  hiddify-core-6.2.1-r0_aarch64_cortex-a72.apk) CORE_PINNED_SHA256="5543e1c4c0f49d9fdcad582e77cf3ccecf45bef69a30869b4371c9d7f957ecdc" ;;
  hiddify-core-6.2.1-r0_aarch64_cortex-a76.apk) CORE_PINNED_SHA256="7a6beb4e9e0d70546cdb98b4e8be380ac74ac256b391552c9cab03fb70facdf9" ;;
  hiddify-core-6.2.1-r0_aarch64_generic.apk) CORE_PINNED_SHA256="6400fd958d2e60cd5ec5431f9a0119d22100eb371fd47426484e95d1f19f12c1" ;;
  hiddify-core-6.2.1-r0_arm_arm1176jzf-s_vfp.apk) CORE_PINNED_SHA256="be86fb733edafd51472ca32176b3df5ebc6930844460c3458c76dde054292211" ;;
  hiddify-core-6.2.1-r0_arm_arm926ej-s.apk) CORE_PINNED_SHA256="79a3fa3531681f3196e5d278f00cb26af3b3b964c66960631e91370ed589bb4a" ;;
  hiddify-core-6.2.1-r0_arm_cortex-a15_neon-vfpv4.apk) CORE_PINNED_SHA256="b3e406abab4e3d4deee888b671f7ea9f8d22c62eae0724892de91352393f6825" ;;
  hiddify-core-6.2.1-r0_arm_cortex-a5_vfpv4.apk) CORE_PINNED_SHA256="d5b7db1a19d41cb80a8ae265eb96b9e5ff7eba2a4e9992b87970df09c0f313c3" ;;
  hiddify-core-6.2.1-r0_arm_cortex-a7.apk) CORE_PINNED_SHA256="27b067cc61ff437a282d0dee17d2c2e684cd3176c3296e54828087580a76f522" ;;
  hiddify-core-6.2.1-r0_arm_cortex-a7_neon-vfpv4.apk) CORE_PINNED_SHA256="fd30e5a47d1467385093d6fc35a6008668248f3e611e7d4ceeecf56e3d114361" ;;
  hiddify-core-6.2.1-r0_arm_cortex-a7_vfpv4.apk) CORE_PINNED_SHA256="a689d7dad21c64f3a4f3e2d85fd1163fe0ca449767b2cbae61e1ead3da08faa3" ;;
  hiddify-core-6.2.1-r0_arm_cortex-a8_vfpv3.apk) CORE_PINNED_SHA256="64ea392758cef023ce54aeda2e9cb5faea376bdd6208dd02df3942eac6bbcc82" ;;
  hiddify-core-6.2.1-r0_arm_cortex-a9.apk) CORE_PINNED_SHA256="48da8b5839bdf1f9ce6ad761839d0410f2baf01e796eccb8f7fd2f6f63b04cc0" ;;
  hiddify-core-6.2.1-r0_arm_cortex-a9_neon.apk) CORE_PINNED_SHA256="2b7002d50cf4176c939561bd8604f78b2d00c696608dc8e9fe66aea6652cf060" ;;
  hiddify-core-6.2.1-r0_arm_cortex-a9_vfpv3-d16.apk) CORE_PINNED_SHA256="b01c302cf6f9b16d715e01bddbef1ac33358c96d1d29a9c9715ce57473912bc3" ;;
  hiddify-core-6.2.1-r0_arm_fa526.apk) CORE_PINNED_SHA256="ff9a117edd7b4eb354dcd7d6fc0dc80e51568fe4f9c9a1daa4342fce64c6a10e" ;;
  hiddify-core-6.2.1-r0_arm_xscale.apk) CORE_PINNED_SHA256="2a0eab7283adf42cfc0c50b031dc2aef88701dbda55588f6bebd48a10f08d3c8" ;;
  hiddify-core-6.2.1-r0_i386_pentium-mmx.apk) CORE_PINNED_SHA256="d756f00ceb16baa62ac593d36de995ee0b9b3c274dab1b629d06e7b8bdf907d2" ;;
  hiddify-core-6.2.1-r0_i386_pentium4.apk) CORE_PINNED_SHA256="cd2e398885c8a267cba0a07b6909783c9151dd0f3badd45ff2858da0a8a3c1cf" ;;
  hiddify-core-6.2.1-r0_mips64el_mips64r2.apk) CORE_PINNED_SHA256="6d75a2535f341f58eb02312269e8697fa5ac46020aa019e76d771449d3dfe819" ;;
  hiddify-core-6.2.1-r0_mips64_mips64r2.apk) CORE_PINNED_SHA256="39783720d39f4cac2bec88207a650939702d940b68b42f5bd293ede2924854d2" ;;
  hiddify-core-6.2.1-r0_mips64_octeonplus.apk) CORE_PINNED_SHA256="4ec4e24b5aba68817c445d2f3dbc2aebf7c35fe9b152adbc892b5c26650733d2" ;;
  hiddify-core-6.2.1-r0_mipsel_24kc.apk) CORE_PINNED_SHA256="99aa76075e68df36075a8e124ea30a73e7b6a43608386eaa491245c393f5ff48" ;;
  hiddify-core-6.2.1-r0_mipsel_24kc_24kf.apk) CORE_PINNED_SHA256="1d7d2153ce32ea40329814cc7e5522c1355f5023bbc0476dd4244d1b646da3d2" ;;
  hiddify-core-6.2.1-r0_mipsel_74kc.apk) CORE_PINNED_SHA256="c94b514b6bfa92ff01292f3ce7bd7ed4cb41225ac415169c209dbe7e422dc811" ;;
  hiddify-core-6.2.1-r0_mipsel_mips32.apk) CORE_PINNED_SHA256="da2235fa372bd186d7355c56e684bf3da4c88abeb716f931c2a6dc31fb648276" ;;
  hiddify-core-6.2.1-r0_mips_24kc.apk) CORE_PINNED_SHA256="15335e991425cf72eb33b1f3885c228df96e6e5e709b8d23f29b280746576ccf" ;;
  hiddify-core-6.2.1-r0_mips_4kec.apk) CORE_PINNED_SHA256="613d7380572b9b766a9ce09cb8885039984cc368d3ef0f3d7357ffb55fc2fe72" ;;
  hiddify-core-6.2.1-r0_mips_mips32.apk) CORE_PINNED_SHA256="5bd2c3c82c3028c7f5395fcab186c5696d2003133e393a9da93044e822cdc998" ;;
  hiddify-core-6.2.1-r0_riscv64_generic.apk) CORE_PINNED_SHA256="656061066b32b4b2ce77e77a43da1afc844897a4cff42aa92df1b7d11d706600" ;;
  hiddify-core-6.2.1-r0_x86_64.apk) CORE_PINNED_SHA256="b2966ea7acf0aaff24f6342ff1186f0f0f5ea79187de3bee2424df31c8c46b40" ;;
  hiddify-core_6.2.1_aarch64_cortex-a53.ipk) CORE_PINNED_SHA256="8f1ede5a054f5ea01a6cf1e5e0ab09e0586b4377396dc99a1688763b71e863ad" ;;
  hiddify-core_6.2.1_aarch64_cortex-a72.ipk) CORE_PINNED_SHA256="52a509605072fc016646ddc8e4e48c62abd841d6dd56c1cecab4ef8cd1bc8267" ;;
  hiddify-core_6.2.1_aarch64_cortex-a76.ipk) CORE_PINNED_SHA256="3c3cf7a2cfee4c851d0a3618c6f0b7f06112e1d57c81a684021522b9e80aefd3" ;;
  hiddify-core_6.2.1_aarch64_generic.ipk) CORE_PINNED_SHA256="e97cc8840efefea6a2cda7453231c873110512b142701ddccf23aabc0de21c1d" ;;
  hiddify-core_6.2.1_arm_arm1176jzf-s_vfp.ipk) CORE_PINNED_SHA256="4401a4ff762a691e018b5c63ec7bb6a50c448d1b4fa236ee4d5fd70f4a828160" ;;
  hiddify-core_6.2.1_arm_arm926ej-s.ipk) CORE_PINNED_SHA256="532ae2bd56c669a2450b7fa7a6d6502310e26e86fe6beb470558dc25163cc6b6" ;;
  hiddify-core_6.2.1_arm_cortex-a15_neon-vfpv4.ipk) CORE_PINNED_SHA256="f250361ee1522d5c8ee27054ae4686f3227f69905095bb265c39e17d287fefea" ;;
  hiddify-core_6.2.1_arm_cortex-a5_vfpv4.ipk) CORE_PINNED_SHA256="f7c68c8c6ca0817dfa8df7107557dc07e3d060c6a52e6f7e004cb33b362335fa" ;;
  hiddify-core_6.2.1_arm_cortex-a7.ipk) CORE_PINNED_SHA256="7237024083fae0371194494e0a02acf808bdb03769ef304c013e269778d1a0a8" ;;
  hiddify-core_6.2.1_arm_cortex-a7_neon-vfpv4.ipk) CORE_PINNED_SHA256="b3b1b1e2738d5a24eafb21644f2e3e8eb7bb992adff27234cebaaeb101d3658a" ;;
  hiddify-core_6.2.1_arm_cortex-a7_vfpv4.ipk) CORE_PINNED_SHA256="2b8339be42aa876e6a23ea2169789539c41a80aa87a50fa502da760554c492c3" ;;
  hiddify-core_6.2.1_arm_cortex-a8_vfpv3.ipk) CORE_PINNED_SHA256="8d0efab335e65b2ea283ce038245c56f68f3d353737e2ca0726b42fd0fe68296" ;;
  hiddify-core_6.2.1_arm_cortex-a9.ipk) CORE_PINNED_SHA256="5a70a56c079c31b4e4fa2252bc92230276f452152705e43a4d04441bb0077ea9" ;;
  hiddify-core_6.2.1_arm_cortex-a9_neon.ipk) CORE_PINNED_SHA256="823eda7676b20814908b11207a9246f3a7ccb11cc91a62aa667d3574bad8935d" ;;
  hiddify-core_6.2.1_arm_cortex-a9_vfpv3-d16.ipk) CORE_PINNED_SHA256="f9be7ac2a3456a98dc9a6331b1bc89bd2c2a8993ebfd72613aee1d999934729d" ;;
  hiddify-core_6.2.1_arm_fa526.ipk) CORE_PINNED_SHA256="2831c923b801192ace5b0657f6992768be72ab7611e2d38e1a1358c47af28b39" ;;
  hiddify-core_6.2.1_arm_xscale.ipk) CORE_PINNED_SHA256="ead46e9fd32fe86aa5ddc8c674d607f67b43ca48f89edf92090da1d148ce0ad7" ;;
  hiddify-core_6.2.1_i386_pentium-mmx.ipk) CORE_PINNED_SHA256="c6af02f519e4cefadb0c55cd61390559d33c3f8f0dd165e6ccdd78b2380dc5d8" ;;
  hiddify-core_6.2.1_i386_pentium4.ipk) CORE_PINNED_SHA256="0792dee5e1df4bfe14b2d83f1665173c57dfc28d6c64cad93dd379c2c192bca2" ;;
  hiddify-core_6.2.1_mips64el_mips64r2.ipk) CORE_PINNED_SHA256="68687e844cc95d47cdc394b8f20604e484fd088ab830cfe0c012586c9b2e7c5f" ;;
  hiddify-core_6.2.1_mips64_mips64r2.ipk) CORE_PINNED_SHA256="27bf8d75c7a5eb6f9907a2920ef32735682a5fc12b836bce35d7b599bfd7ecc5" ;;
  hiddify-core_6.2.1_mips64_octeonplus.ipk) CORE_PINNED_SHA256="4b1668b838fa142af910bae56f969904abf6f25c96ef8dd9dea4b75b67f4c040" ;;
  hiddify-core_6.2.1_mipsel_24kc.ipk) CORE_PINNED_SHA256="9f52b666b4280212ca28dcd2abc5d8e46df51184af9e7df5e73a35497e542cbb" ;;
  hiddify-core_6.2.1_mipsel_24kc_24kf.ipk) CORE_PINNED_SHA256="a2f36258c8cb57498517934006da8d2f9de9aef5ce973958909b5f578cdb33ae" ;;
  hiddify-core_6.2.1_mipsel_74kc.ipk) CORE_PINNED_SHA256="ced881cb1f18602f6b3f0210f09afc37b9ae827fd278c526f8f479473699c662" ;;
  hiddify-core_6.2.1_mipsel_mips32.ipk) CORE_PINNED_SHA256="d629c9be49ef1b7e75b16dd1d0793f7ce92f1356cb8712eba66c60543dbcd638" ;;
  hiddify-core_6.2.1_mips_24kc.ipk) CORE_PINNED_SHA256="268ad3b6b02e2f1ba94a3ed02f421350707bcaa37f556db6e242fbc150bfefa1" ;;
  hiddify-core_6.2.1_mips_4kec.ipk) CORE_PINNED_SHA256="4c9a86f767dae7094a73975cf40201942498f11d090de36c0371251799e8ff1e" ;;
  hiddify-core_6.2.1_mips_mips32.ipk) CORE_PINNED_SHA256="60ac45e210dd2ea9c75f48d4c1f52d08947faa1a17229af5b29eb043b7b03391" ;;
  hiddify-core_6.2.1_riscv64_generic.ipk) CORE_PINNED_SHA256="ef47f5e648e1bcacf7e1e2e259d1713f03d70e779655e119c22d746e5b79a692" ;;
  hiddify-core_6.2.1_x86_64.ipk) CORE_PINNED_SHA256="dafad92766cfd0da0b8d480ade6963ffa3b059244ba4cb812d2bc067be0c37b0" ;;
  *) echo "No Sulfat-pinned SHA-256 for $CORE_ASSET; refusing unpinned Core package." >&2; exit 1 ;;
esac
wget -q -O "$CORE_PACKAGE" "$CORE_URL" || { echo "Could not download $CORE_ASSET." >&2; exit 1; }
CORE_ACTUAL=$(sha256sum "$CORE_PACKAGE" | awk '{print $1}')
[ "$CORE_ACTUAL" = "$CORE_PINNED_SHA256" ] || { echo "Pinned SHA-256 mismatch for $CORE_ASSET." >&2; exit 1; }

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
mv "$CORE_BIN" "$CORE_STAGE/hiddify-core"
chmod 0755 "$CORE_STAGE/hiddify-core"
[ -x "$CORE_STAGE/hiddify-core" ] || { echo "Could not stage executable Hiddify Core." >&2; exit 1; }
echo "Staged $CORE_ASSET (SHA-256 verified) for $SULFAT_PACKAGE_ARCH."
