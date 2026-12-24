#!/bin/sh
# Low-memory panel updater: remove the old panel first, then download files one at a time.
set -eu
umask 077
APP="/tmp/sulfat-router"
PERSIST="/etc/sulfat/subscriptions"
BRANCH="main"
API="https://api.github.com/repos/bigabius-source/openwrt/contents"
RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/$BRANCH"
[ -d "$APP/www/cgi-bin" ] || { echo "Sulfat runtime not found in $APP"; exit 1; }
[ -s "$PERSIST/panel.crt" ] && [ -s "$PERSIST/panel.key" ] || {
  echo "HTTPS authentication is not initialized. Run install.sh first."
  exit 1
}
tmp_file=""
cleanup() { [ -z "$tmp_file" ] || rm -f "$tmp_file"; }
trap cleanup EXIT
trap 'cleanup; exit 1' HUP INT TERM
say() { printf '%s\n' "[sulfat-update] $*"; }
install_file() {
  rel="$1"; dest="$2"; mode="$3"
  mkdir -p "${dest%/*}"
  tmp_file="$dest.download.$$"
  rm -f "$tmp_file"
  if ! wget -q -T 25 --header="Accept: application/vnd.github.raw" -O "$tmp_file" "$API/$rel?ref=$BRANCH" || [ ! -s "$tmp_file" ]; then
    rm -f "$tmp_file"
    if ! wget -q -T 25 -O "$tmp_file" "$RAW/$rel" || [ ! -s "$tmp_file" ]; then
      rm -f "$tmp_file"
      echo "Download failed: $rel" >&2
      exit 1
    fi
  fi
  chmod "$mode" "$tmp_file"
  mv -f "$tmp_file" "$dest"
  tmp_file=""
}
say "Удаляю старые файлы панели, освобождая место в /tmp…"
rm -rf "$APP"/.panel-update.*
rm -f "$APP/www/index.html" "$APP/www/style.css" "$APP/www/app.js" "$APP/www/auth.js" "$APP/www/diagnostics.js" "$APP/www/i18n.js" "$APP/www/i18n.css"
rm -f "$APP/auth-lib.sh" "$APP/auth-guard.sh" "$APP/server-pool.sh"
for file in language auth-status auth-login auth-logout api status start stop log diagnostics subscription subscription-info subscription-preview delete-subscription save-subscription subscription-list subscription-select save-settings panel-settings connection-mode router-check router-mode system-update update-status remove-sulfat server-pool refresh-subscription; do
  rm -f "$APP/www/cgi-bin/$file"
done
say "Скачиваю новые CGI-обработчики по одному файлу…"
install_file "auth-lib.sh" "$APP/auth-lib.sh" 0600
install_file "auth-guard.sh" "$APP/auth-guard.sh" 0600
install_file "server-pool.sh" "$APP/server-pool.sh" 0755
for file in language auth-status auth-login auth-logout api status start stop log diagnostics subscription subscription-info subscription-preview delete-subscription save-subscription subscription-list subscription-select save-settings panel-settings connection-mode router-check router-mode system-update update-status remove-sulfat server-pool refresh-subscription; do
  install_file "www/cgi-bin/$file" "$APP/www/cgi-bin/$file" 0755
done
say "Скачиваю новые файлы интерфейса…"
for file in style.css app.js auth.js diagnostics.js i18n.js i18n.css; do
  install_file "www/$file" "$APP/www/$file" 0644
done
install_file "www/index.html" "$APP/www/index.html" 0644
grep -Fq 'sulfat_origin_valid' "$APP/auth-lib.sh" || { echo "Downloaded auth helper failed validation"; exit 1; }
grep -Fq '. /tmp/sulfat-router/auth-guard.sh' "$APP/www/cgi-bin/start" || { echo "Updated start script is missing the authentication guard"; exit 1; }
! grep -q 'sleep 20' "$APP/www/cgi-bin/start" || { echo "Updated start script still has the old 20-second wait"; exit 1; }
sh -n "$APP/auth-lib.sh"
sh -n "$APP/auth-guard.sh"
for file in "$APP"/www/cgi-bin/*; do sh -n "$file"; done
say "Обновление панели завершено. Core, HTTPS-сертификат, подписки, настройки и сеть роутера не изменялись."
