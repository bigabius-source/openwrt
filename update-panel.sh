#!/bin/sh
# Safe panel-only updater for the authenticated Sulfat panel.
# The initial switch to HTTPS must be done by install.sh; this updater never changes listeners.
set -eu
APP="/tmp/sulfat-router"
PERSIST="/etc/sulfat/subscriptions"
BRANCH="${SULFAT_REPO_BRANCH:-$(cat /etc/sulfat/repo-branch 2>/dev/null || echo main)}"
case "$BRANCH" in ""|*[!A-Za-z0-9._/-]*) BRANCH=main ;; esac
RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/$BRANCH"
API="https://api.github.com/repos/bigabius-source/openwrt/contents"
download_repo_file() {
  path="$1"; dest="$2"
  if wget -q --header="Accept: application/vnd.github.raw" -O "$dest" "$API/$path?ref=$BRANCH" && [ -s "$dest" ]; then return 0; fi
  rm -f "$dest"
  wget -q -O "$dest" "$RAW/$path" && [ -s "$dest" ] || { rm -f "$dest"; return 1; }
}
[ -d "$APP/www/cgi-bin" ] || { echo "Sulfat runtime not found in $APP"; exit 1; }
[ -s "$PERSIST/panel.crt" ] && [ -s "$PERSIST/panel.key" ] || {
  echo "HTTPS authentication is not initialized. Run install.sh first."
  exit 1
}
STAGE="$APP/.panel-update.$$"
mkdir -p "$STAGE/cgi-bin"
cleanup() { rm -rf "$STAGE"; }
trap cleanup EXIT
trap 'cleanup; exit 1' HUP INT TERM

for file in server-pool.sh auth-lib.sh auth-guard.sh connection-watch.sh psiphon-failover.sh router-supervisor.sh; do
  download_repo_file "$file" "$STAGE/$file" || { echo "Download failed: $file"; exit 1; }
  [ -s "$STAGE/$file" ] || { echo "Empty file: $file"; exit 1; }
done
for file in index.html style.css app.js auth.js diagnostics.js i18n.js i18n.css favicon.svg; do
  download_repo_file "www/$file" "$STAGE/$file" || { echo "Download failed: $file"; exit 1; }
  [ -s "$STAGE/$file" ] || { echo "Empty file: $file"; exit 1; }
done
download_repo_file "www/cgi-bin/start" "$STAGE/cgi-bin/start" || { echo "Download failed: start"; exit 1; }
download_repo_file "luci-shortcut.sh" "$STAGE/luci-shortcut.sh" || { echo "Download failed: luci-shortcut.sh"; exit 1; }
sh -n "$STAGE/luci-shortcut.sh" || { echo "Invalid luci-shortcut.sh"; exit 1; }
[ -s "$STAGE/cgi-bin/start" ] || { echo "Empty file: start"; exit 1; }
sh -n "$STAGE/connection-watch.sh" || { echo "Invalid connection-watch.sh"; exit 1; }
sh -n "$STAGE/psiphon-failover.sh" || { echo "Invalid psiphon-failover.sh"; exit 1; }
sh -n "$STAGE/router-supervisor.sh" || { echo "Invalid router-supervisor.sh"; exit 1; }
for file in language auth-status auth-login auth-logout api status stop log diagnostics subscription subscription-info subscription-preview delete-subscription save-subscription subscription-list subscription-select save-settings panel-settings connection-mode router-check router-mode system-update update-status remove-sulfat server-pool refresh-subscription; do
  download_repo_file "www/cgi-bin/$file" "$STAGE/cgi-bin/$file" || { echo "Download failed: $file"; exit 1; }
  [ -s "$STAGE/cgi-bin/$file" ] || { echo "Empty file: $file"; exit 1; }
done
! grep -q "sleep 20" "$STAGE/cgi-bin/start" || { echo "Updated start script still has the old 20-second wait"; exit 1; }
grep -Fq '. /tmp/sulfat-router/auth-guard.sh' "$STAGE/cgi-bin/start" || { echo "Updated start script is missing the authentication guard"; exit 1; }

chmod 0644 "$STAGE/index.html" "$STAGE/style.css" "$STAGE/app.js" "$STAGE/auth.js" "$STAGE/diagnostics.js" "$STAGE/i18n.js" "$STAGE/i18n.css" "$STAGE/favicon.svg"
chmod 0600 "$STAGE/auth-lib.sh" "$STAGE/auth-guard.sh"
chmod 0755 "$STAGE/server-pool.sh" "$STAGE/connection-watch.sh" "$STAGE/psiphon-failover.sh" "$STAGE/router-supervisor.sh" "$STAGE/luci-shortcut.sh" "$STAGE/cgi-bin/"*

mv "$STAGE/server-pool.sh" "$APP/server-pool.sh"
mv "$STAGE/connection-watch.sh" "$APP/connection-watch.sh"
mv "$STAGE/psiphon-failover.sh" "$APP/psiphon-failover.sh"
mv "$STAGE/router-supervisor.sh" "$APP/router-supervisor.sh"
mv "$STAGE/auth-lib.sh" "$APP/auth-lib.sh"
mv "$STAGE/auth-guard.sh" "$APP/auth-guard.sh"
for file in index.html style.css app.js auth.js diagnostics.js i18n.js i18n.css favicon.svg; do mv "$STAGE/$file" "$APP/www/$file"; done
for file in language auth-status auth-login auth-logout api status start stop log diagnostics subscription subscription-info subscription-preview delete-subscription save-subscription subscription-list subscription-select save-settings panel-settings connection-mode router-check router-mode system-update update-status remove-sulfat server-pool refresh-subscription; do
  mv "$STAGE/cgi-bin/$file" "$APP/www/cgi-bin/$file"
done
sh "$STAGE/luci-shortcut.sh" || { echo "Could not install LuCI Services shortcut"; exit 1; }
core_pid="$(cat "$APP/core.pid" 2>/dev/null || true)"
case "$core_pid" in ''|*[!0-9]*) core_pid="";; esac
if [ -n "$core_pid" ] && kill -0 "$core_pid" 2>/dev/null; then
  APP="$APP" sh "$APP/connection-watch.sh" start "$core_pid" preserve >> "$APP/connection-watch.log" 2>&1 || true
fi
if [ -s /etc/sulfat/router-mode.enabled ] && [ ! -s /etc/sulfat/router-mode.disabled ] && [ -x "$APP/psiphon-failover.sh" ]; then
  APP="$APP" sh "$APP/psiphon-failover.sh" stop >/dev/null 2>&1 || true
  APP="$APP" sh "$APP/psiphon-failover.sh" start >> "$APP/psiphon-failover.log" 2>&1 || true
fi
if [ -x "$APP/router-supervisor.sh" ]; then APP="$APP" sh "$APP/router-supervisor.sh" start >> "$APP/router-supervisor.log" 2>&1 || true; fi
echo "Sulfat panel, favicon, LuCI Services shortcut and failover watchers updated. HTTPS listener, Core, subscriptions, settings and router networking were not changed."
