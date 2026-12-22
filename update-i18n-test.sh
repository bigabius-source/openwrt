#!/bin/sh
# Sulfat i18n test-only panel patch. Does not touch Core, routing, subscriptions or OpenWrt config.
set -eu
umask 077

APP="/tmp/sulfat-router"
WWW="$APP/www"
RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/i18n-test"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="/root/sulfat-i18n-backup-$STAMP"
STAGE="/tmp/sulfat-i18n-stage-$$"

say() { printf '%s\n' "[Sulfat i18n] $*"; }
fail() { say "ERROR: $*" >&2; exit 1; }
cleanup() { rm -rf "$STAGE"; }
trap cleanup EXIT
trap 'cleanup; exit 1' HUP INT TERM

[ "$(id -u)" = "0" ] || fail "Run as root."
[ -d "$WWW/cgi-bin" ] || fail "Sulfat panel not found at $WWW."
command -v wget >/dev/null 2>&1 || fail "wget is required."
command -v cp >/dev/null 2>&1 || fail "cp is required."

mkdir -p "$STAGE/cgi-bin"
say "Downloading translation-only files from i18n-test..."
for file in index.html i18n.js i18n.css; do
  wget -q -O "$STAGE/$file" "$RAW/www/$file" || fail "Download failed: $file"
  [ -s "$STAGE/$file" ] || fail "Downloaded file is empty: $file"
done
wget -q -O "$STAGE/cgi-bin/language" "$RAW/www/cgi-bin/language" || fail "Download failed: cgi-bin/language"
[ -s "$STAGE/cgi-bin/language" ] || fail "Downloaded language handler is empty."

grep -q '/i18n.js' "$STAGE/index.html" || fail "index.html does not load i18n.js"
grep -q '/i18n.css' "$STAGE/index.html" || fail "index.html does not load i18n.css"
grep -q 'FILE=/etc/sulfat/language' "$STAGE/cgi-bin/language" || fail "Unexpected language storage path"
grep -q 'en|ru|fa|zh' "$STAGE/cgi-bin/language" || fail "Unexpected supported language list"
sh -n "$STAGE/cgi-bin/language" || fail "Language CGI shell syntax check failed."

for file in index.html style.css app.js diagnostics.js; do
  [ -f "$WWW/$file" ] || fail "Existing panel file is missing: $file"
done
[ -f "$WWW/cgi-bin/language" ] || say "No previous language handler; a backup will still be created."

mkdir -p "$BACKUP/www/cgi-bin"
for file in index.html i18n.js i18n.css; do
  [ ! -f "$WWW/$file" ] || cp -p "$WWW/$file" "$BACKUP/www/$file"
done
[ ! -f "$WWW/cgi-bin/language" ] || cp -p "$WWW/cgi-bin/language" "$BACKUP/www/cgi-bin/language"
say "Backup saved to $BACKUP"

# Install only the panel entry point and translation assets. Existing style/app/diagnostics,
# Core binaries and handlers, subscriptions, settings and router configuration stay untouched.
for file in index.html i18n.js i18n.css; do
  cp "$STAGE/$file" "$WWW/.$file.new"
  chmod 0644 "$WWW/.$file.new"
  mv -f "$WWW/.$file.new" "$WWW/$file"
done
cp "$STAGE/cgi-bin/language" "$WWW/cgi-bin/.language.new"
chmod 0755 "$WWW/cgi-bin/.language.new"
mv -f "$WWW/cgi-bin/.language.new" "$WWW/cgi-bin/language"

say "Translation patch installed from branch i18n-test."
say "Language preference is stored in /etc/sulfat/language and is not overwritten."
say "Core, subscriptions, credentials, routing, firewall, network settings and LAN address were not changed."
say "No service restart was requested. Refresh the panel with Ctrl+F5."
say "Backup: $BACKUP"
