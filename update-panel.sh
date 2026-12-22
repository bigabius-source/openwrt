#!/bin/sh
# Safe panel-only updater. Does not stop Core or replace runtime data.
set -eu
APP="/tmp/sulfat-router"
RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/i18n-test"
[ -d "$APP/www/cgi-bin" ] || { echo "Sulfat runtime not found in $APP"; exit 1; }
STAGE="$APP/.panel-update.$$"
mkdir -p "$STAGE/cgi-bin"
cleanup() { rm -rf "$STAGE"; }
trap cleanup EXIT
trap 'cleanup; exit 1' HUP INT TERM
wget -q -O "$STAGE/server-pool.sh" "$RAW/server-pool.sh" || { echo "Download failed: server-pool.sh"; exit 1; }
[ -s "$STAGE/server-pool.sh" ] || { echo "Empty file: server-pool.sh"; exit 1; }
for file in index.html style.css app.js diagnostics.js i18n.js i18n.css; do
  wget -q -O "$STAGE/$file" "$RAW/www/$file" || { echo "Download failed: $file"; exit 1; }
  [ -s "$STAGE/$file" ] || { echo "Empty file: $file"; exit 1; }
done
wget -q -O "$STAGE/cgi-bin/language" "$RAW/www/cgi-bin/language" || { echo "Download failed: language"; exit 1; }
[ -s "$STAGE/cgi-bin/language" ] || { echo "Empty file: language"; exit 1; }
chmod 0755 "$STAGE/cgi-bin/language"
wget -q -O "$STAGE/cgi-bin/panel-settings" "$RAW/www/cgi-bin/panel-settings" || { echo "Download failed: panel-settings"; exit 1; }
[ -s "$STAGE/cgi-bin/panel-settings" ] || { echo "Empty file: panel-settings"; exit 1; }
wget -q -O "$STAGE/cgi-bin/start" "$RAW/www/cgi-bin/start" || { echo "Download failed: start"; exit 1; }
[ -s "$STAGE/cgi-bin/start" ] || { echo "Empty file: start"; exit 1; }
wget -q -O "$STAGE/cgi-bin/save-subscription" "$RAW/www/cgi-bin/save-subscription" || { echo "Download failed: save-subscription"; exit 1; }
[ -s "$STAGE/cgi-bin/save-subscription" ] || { echo "Empty file: save-subscription"; exit 1; }
for file in subscription subscription-list subscription-select subscription-preview delete-subscription save-subscription save-settings router-mode connection-mode system-update update-status remove-sulfat server-pool; do
  wget -q -O "$STAGE/cgi-bin/$file" "$RAW/www/cgi-bin/$file" || { echo "Download failed: $file"; exit 1; }
  [ -s "$STAGE/cgi-bin/$file" ] || { echo "Empty file: $file"; exit 1; }
done
! grep -q "sleep 20" "$STAGE/cgi-bin/start" || { echo "Updated start script still has the old 20-second wait"; exit 1; }
grep -q "grpcweb can retain a failed connection if it was started before Core" "$STAGE/cgi-bin/start" || { echo "Updated start script is missing the Core API bridge reconnect fix"; exit 1; }
chmod 0644 "$STAGE/index.html" "$STAGE/style.css" "$STAGE/app.js" "$STAGE/diagnostics.js" "$STAGE/i18n.js" "$STAGE/i18n.css"
chmod 0755 "$STAGE/server-pool.sh"
chmod 0755 "$STAGE/cgi-bin/panel-settings" "$STAGE/cgi-bin/start" "$STAGE/cgi-bin/"*
mv "$STAGE/server-pool.sh" "$APP/server-pool.sh"
for file in index.html style.css app.js diagnostics.js i18n.js i18n.css; do mv "$STAGE/$file" "$APP/www/$file"; done
mv "$STAGE/cgi-bin/language" "$APP/www/cgi-bin/language"
mv "$STAGE/cgi-bin/panel-settings" "$APP/www/cgi-bin/panel-settings"
mv "$STAGE/cgi-bin/start" "$APP/www/cgi-bin/start"
for file in subscription subscription-list subscription-select subscription-preview delete-subscription save-subscription save-settings router-mode connection-mode system-update remove-sulfat; do mv "$STAGE/cgi-bin/$file" "$APP/www/cgi-bin/$file"; done
echo "Sulfat panel and start handler updated. The running Core, subscription, settings, credentials, logs and router networking were not changed."
