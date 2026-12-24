#!/bin/sh
# Sulfat Router bootstrap — OpenWrt 25.12+ x86_64, runtime-only in /tmp.
set -eu
umask 077
trap '' HUP
APP_DIR="/tmp/sulfat-router"
PERSIST_DIR="/etc/sulfat/subscriptions"
CORE_VERSION="v6.2.1"
CORE_SHA256="81252178a934671db5be1dfd47545f644621ce25904921db2dd1b3de9f7e1c0d"
REPO_BRANCH="${SULFAT_REPO_BRANCH:-main}"
case "$REPO_BRANCH" in ""|*[!A-Za-z0-9._/-]*) echo "Некорректное имя ветки репозитория." >&2; exit 1 ;; esac
REPO_RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/$REPO_BRANCH"
REPO_CDN="https://cdn.jsdelivr.net/gh/bigabius-source/openwrt@$REPO_BRANCH"
STAGE_DIR="/tmp/.sulfat-router-stage.$$"
BACKUP_DIR="/tmp/.sulfat-router-backup.$$"
REPLACEMENT_ACTIVE=0
download_repo_file() {
  rel="$1"; dest="$2"
  # OpenWrt uclient-fetch can reach api.github.com even when raw.githubusercontent.com
  # and jsDelivr time out. Request the raw file representation from the Contents API.
  if wget -q --header="Accept: application/vnd.github.raw" -O "$dest" "https://api.github.com/repos/bigabius-source/openwrt/contents/$rel?ref=$REPO_BRANCH" && [ -s "$dest" ]; then return 0; fi
  rm -f "$dest"
  if wget -q -O "$dest" "$REPO_RAW/$rel" && [ -s "$dest" ]; then return 0; fi
  rm -f "$dest"
  if wget -q -O "$dest" "$REPO_CDN/$rel" && [ -s "$dest" ]; then return 0; fi
  rm -f "$dest"; return 1
}
cleanup_stage() {
  result="$1"
  if [ "$REPLACEMENT_ACTIVE" = 1 ] && [ "$result" -ne 0 ]; then
    say "Новая установка не прошла запуск; возвращаю предыдущие файлы Sulfat…"
    stop_managed "$APP_DIR/router-watchdog.pid" "$APP_DIR/router-runtime.sh"
    stop_managed "$APP_DIR/connection-watch.pid" "$APP_DIR/connection-watch.sh"
    stop_managed "$APP_DIR/psiphon-failover.pid" "$APP_DIR/psiphon-failover.sh"
    stop_managed "$APP_DIR/core.pid" "$APP_DIR/hiddify-core"
    stop_managed "$APP_DIR/grpcweb.pid" "$APP_DIR/hiddify-core"
    stop_managed "$APP_DIR/log-cap.pid" "$APP_DIR/log-cap.sh"
    stop_managed "$APP_DIR/httpd.pid" "$APP_DIR/www"
    stop_managed "$APP_DIR/subscription-httpd.pid" "$APP_DIR/www"
    if [ -x "$APP_DIR/router-runtime.sh" ]; then
      rollback_tun="$(cat "$APP_DIR/router.tun" 2>/dev/null || true)"
      sh "$APP_DIR/router-runtime.sh" cleanup "$rollback_tun" >/dev/null 2>&1 || true
    fi
    stop_matching "$APP_DIR/hiddify-core"
    stop_matching "$APP_DIR/www"
    rm -rf "$APP_DIR"
    if [ -d "$BACKUP_DIR" ]; then
      mv "$BACKUP_DIR" "$APP_DIR" || say "ОШИБКА: не удалось вернуть резервную копию $BACKUP_DIR"
      say "Файлы предыдущей версии возвращены в $APP_DIR."
      if [ -s "$PERSIST_DIR/panel.crt" ] && [ -s "$PERSIST_DIR/panel.key" ] && command -v uhttpd >/dev/null 2>&1; then
        if [ "$HTTPD_KIND" = busybox ]; then
          httpd -p 127.0.0.1:18089 -h "$APP_DIR/www" -f </dev/null >/dev/null 2>&1 &
        else
          uhttpd -p 127.0.0.1:18089 -h "$APP_DIR/www" -x /cgi-bin -f </dev/null >/dev/null 2>&1 &
        fi
        echo $! > "$APP_DIR/subscription-httpd.pid"
        uhttpd -s "$LAN_IP:8088" -C "$PERSIST_DIR/panel.crt" -K "$PERSIST_DIR/panel.key" -r "Sulfat Router (recovered)" -h "$APP_DIR/www" -x /cgi-bin -f </dev/null >/dev/null 2>&1 &
        echo $! > "$APP_DIR/httpd.pid"
        say "Предыдущая HTTPS-панель снова запущена на https://$LAN_IP:8088."
      else
        say "Файлы панели восстановлены; автоматический запуск HTTPS-сервера невозможен."
      fi
      if [ -s /etc/sulfat/router-mode.enabled ] && [ ! -s /etc/sulfat/router-mode.disabled ] && [ -x "$APP_DIR/www/cgi-bin/router-mode" ]; then
        say "Пробую восстановить ранее включённый прозрачный режим…"
        QUERY_STRING=action=enable REQUEST_METHOD=POST CONTENT_LENGTH=8 SULFAT_INTERNAL_ACTION=1 sh "$APP_DIR/www/cgi-bin/router-mode" >/dev/null 2>&1 <<'ACTION' || say "Не удалось автоматически восстановить прозрачный режим."
action=1
ACTION
      fi
      say "Проверь статус Core и прозрачной маршрутизации после возврата панели; автоматическое восстановление режима могло не выполниться."
    else
      say "Предыдущей установки не было; каталог не восстановлен."
    fi
  fi
  rm -rf "$STAGE_DIR"
  [ "$result" -eq 0 ] || exit "$result"
}
trap 'cleanup_stage "$?"' EXIT
say() { printf '%s\n' "[router-panel] $*"; }
die() { say "ОШИБКА: $*" >&2; exit 1; }
stop_managed() {
  pidfile="$1"; needle="$2"; [ -s "$pidfile" ] || return 0
  pid="$(cat "$pidfile" 2>/dev/null || true)"
  case "$pid" in ''|*[!0-9]*) rm -f "$pidfile"; return 0;; esac
  if [ -r "/proc/$pid/cmdline" ]; then
    cmdline="$(tr '\000' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)"
    case "$cmdline" in *"$needle"*) kill "$pid" 2>/dev/null || true; n=0; while kill -0 "$pid" 2>/dev/null && [ "$n" -lt 5 ]; do sleep 1; n=$((n+1)); done; if kill -0 "$pid" 2>/dev/null; then kill -9 "$pid" 2>/dev/null || true; fi;; esac
  fi
  rm -f "$pidfile"
}
stop_matching() {
  needle="$1"
  for proc in /proc/[0-9]*/cmdline; do
    [ -r "$proc" ] || continue
    p="${proc#/proc/}"; p="${p%/cmdline}"; [ "$p" = "$$" ] && continue
    cmdline="$(tr '\000' ' ' < "$proc" 2>/dev/null || true)"
    case "$cmdline" in *"$needle"*) ;; *) continue;; esac
    kill "$p" 2>/dev/null || true; n=0
    while [ -r "/proc/$p/cmdline" ] && [ "$n" -lt 5 ]; do
      cmdline="$(tr '\000' ' ' < "/proc/$p/cmdline" 2>/dev/null || true)"
      case "$cmdline" in *"$needle"*) sleep 1;; *) break;; esac
      n=$((n+1))
    done
    if [ -r "/proc/$p/cmdline" ]; then cmdline="$(tr '\000' ' ' < "/proc/$p/cmdline" 2>/dev/null || true)"; case "$cmdline" in *"$needle"*) kill -9 "$p" 2>/dev/null || true;; esac; fi
  done
}
[ "$(id -u)" = "0" ] || die "Запусти скрипт от root."
[ -r /etc/openwrt_release ] || die "Это не OpenWrt."
. /etc/openwrt_release
RELEASE_MAJOR="${DISTRIB_RELEASE%%.*}"; RELEASE_REST="${DISTRIB_RELEASE#*.}"; RELEASE_MINOR="${RELEASE_REST%%.*}"
case "$RELEASE_MAJOR:$RELEASE_MINOR" in *[!0-9:]*|:*) die "Не удалось определить версию OpenWrt: $DISTRIB_RELEASE";; esac
[ "$RELEASE_MAJOR" -gt 25 ] 2>/dev/null || { [ "$RELEASE_MAJOR" -eq 25 ] 2>/dev/null && [ "$RELEASE_MINOR" -ge 12 ] 2>/dev/null; } || die "Нужен OpenWrt 25.12 или новее."
[ "$(uname -m)" = x86_64 ] || die "Поддерживается только x86_64."
command -v wget >/dev/null 2>&1 || die "Не найден wget."
command -v tar >/dev/null 2>&1 || die "Не найден tar."
HTTPD_KIND=""
if command -v httpd >/dev/null 2>&1; then HTTPD_KIND=busybox; elif command -v uhttpd >/dev/null 2>&1; then HTTPD_KIND=uhttpd; else die "Не найден веб-сервер."; fi
if ! command -v uhttpd >/dev/null 2>&1; then
  command -v apk >/dev/null 2>&1 || die "Не найден APK для установки uhttpd."
  apk update >/dev/null 2>&1 || die "Не удалось обновить список пакетов для установки uhttpd."
  apk add uhttpd >/dev/null 2>&1 || die "Не удалось установить uhttpd для защищённой панели."
fi
command -v ubus >/dev/null 2>&1 || die "Не найден ubus — проверка учётной записи OpenWrt невозможна."
ubus list 2>/dev/null | grep -qx session || die "Не найден rpcd session API. Убедись, что rpcd запущен."
if ! command -v px5g >/dev/null 2>&1; then
  command -v apk >/dev/null 2>&1 || die "Не найден APK для установки генератора HTTPS-сертификата."
  apk update >/dev/null 2>&1 || die "Не удалось обновить список пакетов для установки генератора HTTPS-сертификата."
  apk add px5g-wolfssl >/dev/null 2>&1 || die "Не удалось установить px5g-wolfssl для HTTPS панели."
fi
if [ ! -e /lib/libustream-ssl.so ] && [ ! -e /usr/lib/libustream-ssl.so ]; then
  apk update >/dev/null 2>&1 || die "Не удалось обновить список пакетов для TLS provider."
  apk add libustream-wolfssl20201210 >/dev/null 2>&1 || die "Не удалось установить libustream-wolfssl20201210 для HTTPS панели."
fi
[ -e /lib/libustream-ssl.so ] || [ -e /usr/lib/libustream-ssl.so ] || die "В uhttpd не найден TLS provider (libustream-ssl). HTTPS-панель не может быть запущена."
[ -r /proc/sys/kernel/random/uuid ] || die "Не доступен генератор UUID."
command -v uci >/dev/null 2>&1 || die "Не найдена uci."
command -v sha256sum >/dev/null 2>&1 || die "Не найдена sha256sum."
if ! command -v jq >/dev/null 2>&1; then
  command -v apk >/dev/null 2>&1 || die "Не найден APK для установки компактного jq."
  apk update >/dev/null 2>&1 || die "Не удалось обновить список пакетов OpenWrt."
  apk add jq >/dev/null 2>&1 || die "Не удалось установить компактный jq для объединения серверов подписок."
fi
# Download the Sulfat-owned Core mirror as small raw Git files. This avoids
# GitHub Release Asset redirects, which some OpenWrt fetch clients cannot follow.
CORE_MIRROR_BRANCH="core-mirror-v6.2.1"
CORE_MIRROR_RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/$CORE_MIRROR_BRANCH/core"
CORE_MIRROR_CDN="https://cdn.jsdelivr.net/gh/bigabius-source/openwrt@$CORE_MIRROR_BRANCH/core"
say "Загружаю манифест зеркала Hiddify Core Sulfat…"
mkdir -p "$STAGE_DIR/core" "$STAGE_DIR/www/cgi-bin"
if ! wget -q -O "$STAGE_DIR/core/manifest" "$CORE_MIRROR_RAW/manifest" || [ ! -s "$STAGE_DIR/core/manifest" ]; then
  rm -f "$STAGE_DIR/core/manifest"
  wget -q -O "$STAGE_DIR/core/manifest" "$CORE_MIRROR_CDN/manifest" || true
fi
[ -s "$STAGE_DIR/core/manifest" ] || die "Не удалось получить манифест собственного зеркала Core. Старая установка Sulfat не затронута."
CORE_PARTS="$(sed -n 's/^parts=//p' "$STAGE_DIR/core/manifest" | head -n 1)"
CORE_MIRROR_SHA256="$(sed -n 's/^sha256=//p' "$STAGE_DIR/core/manifest" | head -n 1)"
CORE_MIRROR_VERSION="$(sed -n 's/^version=//p' "$STAGE_DIR/core/manifest" | head -n 1)"
case "$CORE_PARTS" in ''|*[!0-9]*) die "Некорректное число частей в манифесте Core. Старая установка Sulfat не затронута." ;; esac
[ "$CORE_PARTS" -ge 1 ] && [ "$CORE_PARTS" -le 64 ] || die "Недопустимое число частей Core. Старая установка Sulfat не затронута."
[ "$CORE_MIRROR_VERSION" = "$CORE_VERSION" ] || die "Версия в манифесте зеркала не совпадает с закреплённой версией. Старая установка Sulfat не затронута."
[ "$CORE_MIRROR_SHA256" = "$CORE_SHA256" ] || die "SHA-256 в манифесте зеркала не совпадает с закреплённой версией. Старая установка Sulfat не затронута."
: > "$STAGE_DIR/core.tar.gz"
part_index=0
while [ "$part_index" -lt "$CORE_PARTS" ]; do
  part_name="$(printf 'part-%03d' "$part_index")"
  part_path="$STAGE_DIR/core/$part_name"
  if ! wget -q -O "$part_path" "$CORE_MIRROR_RAW/$part_name" || [ ! -s "$part_path" ]; then
    rm -f "$part_path"
    if ! wget -q -O "$part_path" "$CORE_MIRROR_CDN/$part_name" || [ ! -s "$part_path" ]; then
      die "Не удалось скачать часть $part_name собственного зеркала Core. Старая установка Sulfat не затронута."
    fi
  fi
  cat "$part_path" >> "$STAGE_DIR/core.tar.gz"
  rm -f "$part_path"
  part_index=$((part_index + 1))
done
CORE_ACTUAL_SHA256="$(sha256sum "$STAGE_DIR/core.tar.gz" | awk '{print $1}')"
[ "$CORE_ACTUAL_SHA256" = "$CORE_SHA256" ] || die "SHA-256 Core не совпадает. Старая установка Sulfat не затронута."
tar -tzf "$STAGE_DIR/core.tar.gz" >/dev/null 2>&1 || die "Архив Core повреждён. Старая установка Sulfat не затронута."
tar -xzf "$STAGE_DIR/core.tar.gz" -C "$STAGE_DIR/core"
CORE_BIN="$(find "$STAGE_DIR/core" -type f -name hiddify-core | head -n 1)"
[ -n "$CORE_BIN" ] || die "В архиве Core не найден hiddify-core. Старая установка Sulfat не затронута."
mv "$CORE_BIN" "$STAGE_DIR/hiddify-core"; chmod 0755 "$STAGE_DIR/hiddify-core"
rm -rf "$STAGE_DIR/core" "$STAGE_DIR/core.tar.gz"
say "Проверяю бинарник Core и синтаксис загруженных скриптов…"
CORE_VERSION_OUTPUT="$("$STAGE_DIR/hiddify-core" version 2>&1)" || die "Загруженный Core не запускается. Старая установка Sulfat не затронута."
printf '%s\n' "$CORE_VERSION_OUTPUT" | grep -Eq 'hiddify-core version v?6\.2\.1' || die "Версия бинарника Core не соответствует $CORE_VERSION. Старая установка Sulfat не затронута."
"$STAGE_DIR/hiddify-core" run --help >/dev/null 2>&1 || die "Core не поддерживает команду run. Старая установка Sulfat не затронута."
"$STAGE_DIR/hiddify-core" grpcweb --help >/dev/null 2>&1 || die "Core не поддерживает команду grpcweb. Старая установка Sulfat не затронута."

say "Загружаю и проверяю файлы панели…";
download_repo_file "licenses/LICENSE-HIDDIFY-CORE-GPL-3.0.txt" "$STAGE_DIR/LICENSE-HIDDIFY-CORE-GPL-3.0.txt" || die "Не удалось загрузить лицензию Core с обоих адресов. Текущая установка Sulfat не затронута."
for f in index.html style.css app.js auth.js diagnostics.js i18n.js i18n.css favicon.svg; do
  download_repo_file "www/$f" "$STAGE_DIR/www/$f" || die "Не удалось загрузить www/$f с обоих адресов. Текущая установка Sulfat не затронута; повтори запуск после восстановления доступа к GitHub."
done
for f in cgi-bin/language cgi-bin/auth-status cgi-bin/auth-login cgi-bin/auth-logout cgi-bin/api cgi-bin/status cgi-bin/start cgi-bin/stop cgi-bin/log cgi-bin/diagnostics cgi-bin/subscription cgi-bin/subscription-info cgi-bin/subscription-preview cgi-bin/delete-subscription cgi-bin/save-subscription cgi-bin/subscription-list cgi-bin/subscription-select cgi-bin/save-settings cgi-bin/panel-settings cgi-bin/connection-mode cgi-bin/router-check cgi-bin/router-mode cgi-bin/system-update cgi-bin/update-status cgi-bin/remove-sulfat cgi-bin/server-pool cgi-bin/refresh-subscription; do
  download_repo_file "www/$f" "$STAGE_DIR/www/$f" || die "Не удалось загрузить www/$f с обоих адресов. Текущая установка Sulfat не затронута; повтори запуск после восстановления доступа к GitHub."
done
for f in auth-lib.sh auth-guard.sh; do
  download_repo_file "$f" "$STAGE_DIR/$f" || die "Не удалось загрузить $f с обоих адресов. Текущая установка Sulfat не затронута; повтори запуск после восстановления доступа к GitHub."
done
for f in server-pool.sh router-runtime.sh log-cap.sh connection-watch.sh psiphon-failover.sh; do
  download_repo_file "$f" "$STAGE_DIR/$f" || die "Не удалось загрузить $f с обоих адресов. Текущая установка Sulfat не затронута."
done
say "Проверяю синтаксис всех загруженных shell-скриптов…"
for script in "$STAGE_DIR"/www/cgi-bin/* "$STAGE_DIR"/*.sh; do
  [ -f "$script" ] || continue
  sh -n "$script" || die "Синтаксическая ошибка в $script. Старая установка Sulfat не затронута."
done

# Persistent subscription storage lives on the router overlay, not in volatile /tmp.
mkdir -p "$PERSIST_DIR"
chmod 0700 /etc/sulfat "$PERSIST_DIR"
LAN_IP="$(uci -q get network.lan.ipaddr 2>/dev/null || true)"
[ -n "$LAN_IP" ] || die "Не удалось определить LAN IP через UCI."
case "$LAN_IP" in *[!0-9.]*|'') die "Некорректный LAN IPv4.";; esac
PANEL_CERT="$PERSIST_DIR/panel.crt"
PANEL_KEY="$PERSIST_DIR/panel.key"
if [ ! -s "$PANEL_CERT" ] || [ ! -s "$PANEL_KEY" ]; then
  say "Создаю отдельный HTTPS-сертификат Sulfat…"
  if ! px5g selfsigned -der -days 1825 -newkey rsa:2048 -keyout "$PANEL_KEY.new" -out "$PANEL_CERT.new" -subj "/C=ZZ/O=Sulfat/CN=$LAN_IP" -addext extendedKeyUsage=serverAuth -addext subjectAltName=IP:"$LAN_IP" >/dev/null 2>&1; then
    rm -f "$PANEL_KEY.new" "$PANEL_CERT.new"
    px5g selfsigned -der -days 1825 -newkey rsa:2048 -keyout "$PANEL_KEY.new" -out "$PANEL_CERT.new" -subj "/C=ZZ/O=Sulfat/CN=$LAN_IP" >/dev/null 2>&1 || die "Не удалось создать HTTPS-сертификат. Текущие настройки роутера не изменены."
  fi
  mv "$PANEL_KEY.new" "$PANEL_KEY"
  mv "$PANEL_CERT.new" "$PANEL_CERT"
  chmod 0600 "$PANEL_KEY"
  chmod 0644 "$PANEL_CERT"
fi
[ -s "$PANEL_CERT" ] && [ -s "$PANEL_KEY" ] || die "HTTPS-сертификат Sulfat не найден."
TLS_PROBE_PORT="$(awk 'BEGIN { srand(); printf "%d", 19000 + int(rand() * 1000) }')"
uhttpd -s "127.0.0.1:$TLS_PROBE_PORT" -C "$PANEL_CERT" -K "$PANEL_KEY" -h /tmp -f </dev/null >/dev/null 2>&1 &
TLS_PROBE_PID=$!
sleep 1
if ! kill -0 "$TLS_PROBE_PID" 2>/dev/null; then
  die "uhttpd не смог запустить тестовый HTTPS listener. Текущая установка Sulfat не остановлена."
fi
kill "$TLS_PROBE_PID" 2>/dev/null || true
wait "$TLS_PROBE_PID" 2>/dev/null || true
if [ -d "$PERSIST_DIR/catalog" ]; then
  chmod 0700 "$PERSIST_DIR/catalog"
  for catalog_entry in "$PERSIST_DIR"/catalog/*; do
    [ ! -d "$catalog_entry" ] || chmod 0700 "$catalog_entry"
    for stored in "$catalog_entry"/*; do [ ! -f "$stored" ] || chmod 0600 "$stored"; done
  done
fi
# Migrate the legacy single saved subscription into the multi-subscription catalog.
catalog_has_entries=0
for existing in "$PERSIST_DIR"/catalog/*; do [ -s "$existing/source.txt" ] && { catalog_has_entries=1; break; }; done
if [ -s "$PERSIST_DIR/subscription-source.txt" ] && [ "$catalog_has_entries" -eq 0 ]; then
  legacy_id="$(sha256sum "$PERSIST_DIR/subscription-source.txt" | awk '{print substr($1,1,16)}')"
  mkdir -p "$PERSIST_DIR/catalog/$legacy_id"
  cp "$PERSIST_DIR/subscription-source.txt" "$PERSIST_DIR/catalog/$legacy_id/source.txt"
  [ ! -s "$PERSIST_DIR/subscription-cache.txt" ] || cp "$PERSIST_DIR/subscription-cache.txt" "$PERSIST_DIR/catalog/$legacy_id/cache.txt"
  [ ! -s "$PERSIST_DIR/subscription-cache-parsed.json" ] || cp "$PERSIST_DIR/subscription-cache-parsed.json" "$PERSIST_DIR/catalog/$legacy_id/parsed.json"
  [ ! -s "$PERSIST_DIR/subscription-cache-time.txt" ] || cp "$PERSIST_DIR/subscription-cache-time.txt" "$PERSIST_DIR/catalog/$legacy_id/time.txt"
  printf '%s\n' "$legacy_id" > "$PERSIST_DIR/active-id.txt"
  chmod 0700 "$PERSIST_DIR/catalog" "$PERSIST_DIR/catalog/$legacy_id"
  chmod 0600 "$PERSIST_DIR/catalog/$legacy_id"/*
fi
# Migrate every missing persistent profile file from the previous runtime before removing /tmp.
# /etc/sulfat/subscriptions is the source of truth; never overwrite newer persistent data.
if [ -d "$APP_DIR" ]; then
  for f in subscription-source.txt subscription-cache.txt subscription-cache-parsed.json subscription-cache-time.txt subscription-prefetch.txt subscription-prefetch-parsed.json subscription-prefetch-source.txt subscription-prefetch-time.txt subscription.txt settings.json subscription-parsed.json; do
    [ -s "$APP_DIR/$f" ] || continue
    [ -s "$PERSIST_DIR/$f" ] || cp "$APP_DIR/$f" "$PERSIST_DIR/$f"
  done
  for stored in "$PERSIST_DIR"/*; do [ ! -f "$stored" ] || chmod 0600 "$stored"; done
fi
# The previous runtime-only migration may just have populated this directory.
catalog_has_entries=0
for existing in "$PERSIST_DIR"/catalog/*; do [ -s "$existing/source.txt" ] && { catalog_has_entries=1; break; }; done
if [ -s "$PERSIST_DIR/subscription-source.txt" ] && [ "$catalog_has_entries" -eq 0 ]; then
  legacy_id="$(sha256sum "$PERSIST_DIR/subscription-source.txt" | awk '{print substr($1,1,16)}')"
  mkdir -p "$PERSIST_DIR/catalog/$legacy_id"
  cp "$PERSIST_DIR/subscription-source.txt" "$PERSIST_DIR/catalog/$legacy_id/source.txt"
  [ ! -s "$PERSIST_DIR/subscription-cache.txt" ] || cp "$PERSIST_DIR/subscription-cache.txt" "$PERSIST_DIR/catalog/$legacy_id/cache.txt"
  [ ! -s "$PERSIST_DIR/subscription-cache-parsed.json" ] || cp "$PERSIST_DIR/subscription-cache-parsed.json" "$PERSIST_DIR/catalog/$legacy_id/parsed.json"
  [ ! -s "$PERSIST_DIR/subscription-cache-time.txt" ] || cp "$PERSIST_DIR/subscription-cache-time.txt" "$PERSIST_DIR/catalog/$legacy_id/time.txt"
  printf '%s\n' "$legacy_id" > "$PERSIST_DIR/active-id.txt"
  chmod 0700 "$PERSIST_DIR/catalog" "$PERSIST_DIR/catalog/$legacy_id"
  chmod 0600 "$PERSIST_DIR/catalog/$legacy_id"/*
fi


# All replacement payloads are now downloaded and verified. Only now stop the
# current runtime; a failed network transfer above leaves the old panel running.
if [ -d "$APP_DIR" ]; then
  say "Останавливаю предыдущую установку Sulfat после проверки новой версии…"
  old_tun="$(cat "$APP_DIR/router.tun" 2>/dev/null || true)"
  stop_managed "$APP_DIR/router-watchdog.pid" "$APP_DIR/router-runtime.sh"
  stop_managed "$APP_DIR/connection-watch.pid" "$APP_DIR/connection-watch.sh"
  stop_managed "$APP_DIR/core.pid" "$APP_DIR/hiddify-core"
  stop_managed "$APP_DIR/grpcweb.pid" "$APP_DIR/hiddify-core"
  stop_managed "$APP_DIR/log-cap.pid" "$APP_DIR/log-cap.sh"
  stop_managed "$APP_DIR/httpd.pid" "$APP_DIR/www"
  stop_managed "$APP_DIR/subscription-httpd.pid" "$APP_DIR/www"
  if [ -x "$APP_DIR/router-runtime.sh" ]; then
    sh "$APP_DIR/router-runtime.sh" cleanup "$old_tun" >/dev/null 2>&1 || true
  fi
  stop_matching "$APP_DIR/hiddify-core"
  stop_matching "$APP_DIR/www"
  mv "$APP_DIR" "$BACKUP_DIR" || die "Не удалось сохранить предыдущую установку; она не удалена."
fi
REPLACEMENT_ACTIVE=1
say "Подготавливаю проверенный runtime в /tmp…"
mkdir -p "$APP_DIR/www/cgi-bin" "$APP_DIR/work" "$APP_DIR/data"; cd "$APP_DIR"
mv "$STAGE_DIR/hiddify-core" "$APP_DIR/hiddify-core"
cp "$STAGE_DIR/LICENSE-HIDDIFY-CORE-GPL-3.0.txt" "$APP_DIR/LICENSE-HIDDIFY-CORE-GPL-3.0.txt"

mkdir -p "$APP_DIR/work" "$APP_DIR/data"
chmod 0600 "$APP_DIR"/subscription* "$APP_DIR/settings.json" 2>/dev/null || true
if [ -s "$APP_DIR/subscription-source.txt" ]; then
  say "Ссылка подписки и проверенный кэш восстановлены после чистой установки."
fi
say "Устанавливаю предварительно загруженные и проверенные файлы панели…"
for f in index.html style.css app.js auth.js diagnostics.js i18n.js i18n.css favicon.svg cgi-bin/language cgi-bin/auth-status cgi-bin/auth-login cgi-bin/auth-logout cgi-bin/api cgi-bin/status cgi-bin/start cgi-bin/stop cgi-bin/log cgi-bin/diagnostics cgi-bin/subscription cgi-bin/subscription-info cgi-bin/subscription-preview cgi-bin/delete-subscription cgi-bin/save-subscription cgi-bin/subscription-list cgi-bin/subscription-select cgi-bin/save-settings cgi-bin/panel-settings cgi-bin/connection-mode cgi-bin/router-check cgi-bin/router-mode cgi-bin/system-update cgi-bin/update-status cgi-bin/remove-sulfat cgi-bin/server-pool cgi-bin/refresh-subscription; do
  cp "$STAGE_DIR/www/$f" "$APP_DIR/www/$f"
done
cp "$STAGE_DIR/auth-lib.sh" "$APP_DIR/auth-lib.sh"
cp "$STAGE_DIR/auth-guard.sh" "$APP_DIR/auth-guard.sh"
chmod 0600 "$APP_DIR/auth-lib.sh" "$APP_DIR/auth-guard.sh"
cp "$STAGE_DIR/server-pool.sh" "$APP_DIR/server-pool.sh"
cp "$STAGE_DIR/router-runtime.sh" "$APP_DIR/router-runtime.sh"
cp "$STAGE_DIR/log-cap.sh" "$APP_DIR/log-cap.sh"
cp "$STAGE_DIR/connection-watch.sh" "$APP_DIR/connection-watch.sh"
cp "$STAGE_DIR/psiphon-failover.sh" "$APP_DIR/psiphon-failover.sh"
chmod 0755 "$APP_DIR/router-runtime.sh" "$APP_DIR/log-cap.sh" "$APP_DIR/server-pool.sh" "$APP_DIR/connection-watch.sh" "$APP_DIR/psiphon-failover.sh" "$APP_DIR/www/cgi-bin/"*
say "Собираю общий пул серверов из сохранённых подписок…"
SULFAT_PERSIST_DIR="$PERSIST_DIR" sh "$APP_DIR/server-pool.sh" >/dev/null 2>&1 || say "Общий пул будет собран при открытии вкладки серверов."
chmod 0755 "$APP_DIR" "$APP_DIR/www" "$APP_DIR/www/cgi-bin"
chmod 0644 "$APP_DIR/www/index.html" "$APP_DIR/www/style.css" "$APP_DIR/www/app.js" "$APP_DIR/www/auth.js" "$APP_DIR/www/diagnostics.js" "$APP_DIR/www/i18n.js" "$APP_DIR/www/i18n.css" "$APP_DIR/www/favicon.svg"
router_state=0
if [ -s "$APP_DIR/router.mode" ] || [ -s "$APP_DIR/router.tun" ] || [ -s "$APP_DIR/router-watchdog.pid" ]; then router_state=1; fi
# If the old transparent mode is genuinely running, carry that choice into the persistent boot flag.
if [ "$(cat "$APP_DIR/router.mode" 2>/dev/null || true)" = enabled ]; then
  old_core_pid="$(cat "$APP_DIR/core.pid" 2>/dev/null || true)"
  old_watch_pid="$(cat "$APP_DIR/router-watchdog.pid" 2>/dev/null || true)"
  case "$old_core_pid:$old_watch_pid" in *[!0-9:]*|:*) old_core_pid=""; old_watch_pid="";; esac
  if [ -n "$old_core_pid" ] && [ -n "$old_watch_pid" ] &&
     kill -0 "$old_core_pid" 2>/dev/null && kill -0 "$old_watch_pid" 2>/dev/null &&
     [ -r "/proc/$old_core_pid/cmdline" ] && tr '\000' ' ' < "/proc/$old_core_pid/cmdline" | grep -Fq "$APP_DIR/hiddify-core" &&
     tr '\000' ' ' < "/proc/$old_core_pid/cmdline" | grep -Fq -- "--router" &&
     [ -r "/proc/$old_watch_pid/cmdline" ] && tr '\000' ' ' < "/proc/$old_watch_pid/cmdline" | grep -Fq "$APP_DIR/router-runtime.sh watch"; then
    mkdir -p /etc/sulfat
    printf 'enabled\n' > /etc/sulfat/router-mode.enabled
    chmod 0600 /etc/sulfat/router-mode.enabled
    say "Обнаружен работающий прозрачный режим; сохраняю его для автозапуска."
  fi
fi
if [ -s "$APP_DIR/router-watchdog.pid" ]; then
  old_watchdog="$(cat "$APP_DIR/router-watchdog.pid" 2>/dev/null || true)"
  case "$old_watchdog" in ''|*[!0-9]*) ;; *) if [ -r "/proc/$old_watchdog/cmdline" ] && tr '\000' ' ' < "/proc/$old_watchdog/cmdline" | grep -Fq "$APP_DIR/router-runtime.sh watch"; then kill "$old_watchdog" 2>/dev/null || true; fi;; esac
  sleep 1; rm -f "$APP_DIR/router-watchdog.pid"
fi
stop_managed "$APP_DIR/core.pid" "$APP_DIR/hiddify-core"
if [ "$router_state" -eq 1 ] && [ -x "$APP_DIR/router-runtime.sh" ]; then tun="$(cat "$APP_DIR/router.tun" 2>/dev/null || true)"; sh "$APP_DIR/router-runtime.sh" cleanup "$tun" >/dev/null 2>&1 || true; fi
rm -f "$APP_DIR/router.mode" "$APP_DIR/router.tun" "$APP_DIR/tun.before"
stop_matching "$APP_DIR/hiddify-core"; stop_matching "$APP_DIR/www"
say "Очищаю старые временные настройки и подписки…"
rm -f "$APP_DIR/access.txt" "$APP_DIR/httpd.conf" "$APP_DIR"/*.pid "$APP_DIR"/subscription*.txt "$APP_DIR"/settings*.json "$APP_DIR"/config*.json "$APP_DIR"/*.log "$APP_DIR"/router.mode "$APP_DIR"/router.tun "$APP_DIR"/tun.before
rm -rf "$APP_DIR/work" "$APP_DIR/data"; mkdir -p "$APP_DIR/work" "$APP_DIR/data"
# Restore the persistent URL and already parsed profile after the clean runtime reset.
for f in subscription-source.txt subscription-cache.txt subscription-cache-parsed.json subscription-cache-time.txt subscription-prefetch.txt subscription-prefetch-parsed.json subscription-prefetch-source.txt subscription-prefetch-time.txt subscription.txt settings.json subscription-parsed.json; do
  [ ! -s "$PERSIST_DIR/$f" ] || cp "$PERSIST_DIR/$f" "$APP_DIR/$f"
done
chmod 0600 "$APP_DIR"/subscription-* 2>/dev/null || true
if [ -s "$APP_DIR/subscription-source.txt" ]; then
  say "Найдена сохранённая подписка; готовый профиль восстановлен с диска."
else
  say "Сохранённая подписка не найдена. Её можно добавить в панели."
fi
if [ "$HTTPD_KIND" = busybox ]; then httpd -p 127.0.0.1:18089 -h "$APP_DIR/www" -f </dev/null >/dev/null 2>&1 & else uhttpd -p 127.0.0.1:18089 -h "$APP_DIR/www" -x /cgi-bin -f </dev/null >/dev/null 2>&1 & fi
echo $! > "$APP_DIR/subscription-httpd.pid"; sleep 1
kill -0 "$(cat "$APP_DIR/subscription-httpd.pid")" 2>/dev/null || die "Не запустился локальный сервер подписки."
"$APP_DIR/hiddify-core" grpcweb --listen 127.0.0.1:18088 --workdir "$APP_DIR/work" </dev/null >> "$APP_DIR/grpcweb.log" 2>&1 &
echo $! > "$APP_DIR/grpcweb.pid"; sleep 2
wget -q -O /dev/null http://127.0.0.1:18088/api/status || die "Локальный Core API не запустился; открой «Диагностика» в панели или файл grpcweb.log."
uhttpd -s "$LAN_IP:8088" -C "$PANEL_CERT" -K "$PANEL_KEY" -r "Sulfat Router" -h "$APP_DIR/www" -x /cgi-bin -f </dev/null >/dev/null 2>&1 &
echo $! > "$APP_DIR/httpd.pid"; sleep 1
kill -0 "$(cat "$APP_DIR/httpd.pid")" 2>/dev/null || die "Не запустился HTTPS-сервер панели. Проверь поддержку TLS в uhttpd и журнал процесса."
if ! wget --no-check-certificate -q -O "$APP_DIR/auth-status-check.json" "https://$LAN_IP:8088/cgi-bin/auth-status" || ! grep -q '"authenticated":false' "$APP_DIR/auth-status-check.json"; then
  die "HTTPS-панель не прошла проверку входа. Текущая маршрутизация и настройки роутера не изменены."
fi
rm -f "$APP_DIR/auth-status-check.json"
say "Локальный сервер подписки: $HTTPD_KIND; основная панель: uhttpd HTTPS"
"$APP_DIR/log-cap.sh" >/dev/null 2>&1 &
echo $! > "$APP_DIR/log-cap.pid"
say "Панель Sulfat защищена учётной записью root и доступна по HTTPS: https://$LAN_IP:8088"
say "Сетевые настройки устройства не изменялись."
# Install a boot hook. It restores transparent mode whenever its persistent marker exists.
mkdir -p /etc/init.d /etc/sulfat
printf '%s\n' "$REPO_BRANCH" > /etc/sulfat/repo-branch
cat > /etc/init.d/sulfat-router <<'SULFAT_INIT'
#!/bin/sh /etc/rc.common
START=99
STOP=10
start() {
  (
    echo "[$(date)] Sulfat panel boot start"
    # /tmp is volatile: restore the panel and Core after every reboot,
    # regardless of whether transparent routing was enabled before shutdown.
    if [ ! -x /tmp/sulfat-router/hiddify-core ] || [ ! -x /tmp/sulfat-router/www/cgi-bin/status ]; then
      n=0
      while [ "$n" -lt 5 ] && { [ ! -x /tmp/sulfat-router/hiddify-core ] || [ ! -x /tmp/sulfat-router/www/cgi-bin/status ]; }; do
        rm -f /tmp/sulfat-router-install.sh
        if ! wget -q --header="Accept: application/vnd.github.raw" -O /tmp/sulfat-router-install.sh "https://api.github.com/repos/bigabius-source/openwrt/contents/install.sh?ref=__SULFAT_REPO_BRANCH__" || [ ! -s /tmp/sulfat-router-install.sh ]; then
          rm -f /tmp/sulfat-router-install.sh
          if ! wget -q -O /tmp/sulfat-router-install.sh https://raw.githubusercontent.com/bigabius-source/openwrt/__SULFAT_REPO_BRANCH__/install.sh || [ ! -s /tmp/sulfat-router-install.sh ]; then
            rm -f /tmp/sulfat-router-install.sh
            wget -q -O /tmp/sulfat-router-install.sh https://cdn.jsdelivr.net/gh/bigabius-source/openwrt@__SULFAT_REPO_BRANCH__/install.sh || true
          fi
        fi
        if [ -s /tmp/sulfat-router-install.sh ]; then SULFAT_REPO_BRANCH=__SULFAT_REPO_BRANCH__ sh /tmp/sulfat-router-install.sh || true; else echo "[$(date)] ERROR: cannot download Sulfat installer" ; fi
        n=$((n+1)); sleep 15
      done
    fi
    # Transparent routing is restored only when its persistent enable marker exists.
    [ -s /etc/sulfat/router-mode.enabled ] && [ ! -s /etc/sulfat/router-mode.disabled ] || exit 0
    n=0
    while [ "$n" -lt 5 ] && [ -s /etc/sulfat/router-mode.enabled ] && [ ! -s /etc/sulfat/router-mode.disabled ]; do
      if QUERY_STRING=action=status sh /tmp/sulfat-router/www/cgi-bin/router-mode 2>/dev/null | grep -q '"router_mode":true'; then
        echo "[$(date)] Transparent mode already restored"
        exit 0
      fi
      if [ -x /tmp/sulfat-router/www/cgi-bin/router-mode ]; then
        QUERY_STRING=action=enable REQUEST_METHOD=POST CONTENT_LENGTH=8 SULFAT_INTERNAL_ACTION=1 sh /tmp/sulfat-router/www/cgi-bin/router-mode <<'ACTION'
action=1
ACTION
      fi
      n=$((n+1)); sleep 12
    done
    echo "[$(date)] ERROR: transparent mode restore failed"
  ) >> /etc/sulfat/boot.log 2>&1 &
}
SULFAT_INIT
sed -i "s|__SULFAT_REPO_BRANCH__|$REPO_BRANCH|g" /etc/init.d/sulfat-router
chmod 0755 /etc/init.d/sulfat-router
/etc/init.d/sulfat-router enable >/dev/null 2>&1 || true
# Enable the default transparent mode only after the new panel and Core API are healthy.
if [ -s "$PERSIST_DIR/subscription-source.txt" ] && [ ! -s /etc/sulfat/router-mode.enabled ]; then
  printf 'enabled\n' > /etc/sulfat/router-mode.enabled
  chmod 0600 /etc/sulfat/router-mode.enabled
  say "Постоянный прозрачный режим включён по умолчанию; отключение через панель сохранит выбор."
fi
if [ -s /etc/sulfat/router-mode.enabled ] && [ ! -s /etc/sulfat/router-mode.disabled ]; then
  say "Восстанавливаю сохранённую прозрачную маршрутизацию…"
  restore_attempt=1
  while [ "$restore_attempt" -le 3 ]; do
    QUERY_STRING=action=enable REQUEST_METHOD=POST CONTENT_LENGTH=8 SULFAT_INTERNAL_ACTION=1 sh "$APP_DIR/www/cgi-bin/router-mode" <<'ACTION' >> "$APP_DIR/router-mode.log" 2>&1 || true
action=1
ACTION
    if QUERY_STRING=action=status sh "$APP_DIR/www/cgi-bin/router-mode" 2>/dev/null | grep -q '"router_mode":true'; then
      say "Прозрачная маршрутизация восстановлена."
      break
    fi
    restore_attempt=$((restore_attempt+1))
    [ "$restore_attempt" -le 3 ] && sleep 8
  done
  [ "$restore_attempt" -le 3 ] || say "Не удалось восстановить прозрачный режим; подробности в /tmp/sulfat-router/router-mode.log"
fi
say "Сетевые настройки устройства не изменялись."
say "Прозрачный режим закреплён как основной. Кнопка переключает его без повторной ручной настройки."
if [ -d "$BACKUP_DIR" ]; then rm -rf "$BACKUP_DIR"; fi
REPLACEMENT_ACTIVE=0
say "Новая установка Sulfat прошла проверки; резервная копия предыдущего runtime больше не нужна."
if download_repo_file "luci-shortcut.sh" "$STAGE_DIR/luci-shortcut.sh"; then
  if sh -n "$STAGE_DIR/luci-shortcut.sh" && sh "$STAGE_DIR/luci-shortcut.sh"; then say "Добавлен пункт LuCI → Services → Sulfat."; else say "Не удалось создать пункт LuCI → Services → Sulfat; панель доступна по HTTPS."; fi
else
  say "Не удалось загрузить LuCI shortcut; панель доступна по HTTPS."
fi
