#!/bin/sh
# Sulfat Router bootstrap — OpenWrt 25.12+ x86_64, runtime-only in /tmp.
set -eu
trap '' HUP
APP_DIR="/tmp/sulfat-router"
STAGE_DIR="/tmp/sulfat-router.stage.$$"
OLD_DIR="/tmp/sulfat-router.previous.$"
FAILED_DIR="/tmp/sulfat-router.failed.$"
INSTALL_SWITCHED=0
cleanup_install() {
  status=$?
  trap - EXIT
  [ ! -d "$STAGE_DIR" ] || rm -rf "$STAGE_DIR"
  if [ "$INSTALL_SWITCHED" -eq 1 ] && [ -d "$OLD_DIR" ]; then
    say "Ошибка после переключения. Останавливаю только новые процессы и возвращаю предыдущую версию…"
    stop_managed "$APP_DIR/httpd.pid" "$APP_DIR/www"
    stop_managed "$APP_DIR/subscription-httpd.pid" "$APP_DIR/www"
    stop_managed "$APP_DIR/grpcweb.pid" "$APP_DIR/hiddify-core"
    stop_managed "$APP_DIR/core.pid" "$APP_DIR/hiddify-core"
    if [ -d "$APP_DIR" ] && mv "$APP_DIR" "$FAILED_DIR"; then
      if mv "$OLD_DIR" "$APP_DIR"; then
        say "Предыдущая версия восстановлена. Неудачная сборка сохранена в $FAILED_DIR."
      else
        say "КРИТИЧЕСКАЯ ОШИБКА: не удалось вернуть предыдущую папку из $OLD_DIR."
      fi
    else
      say "КРИТИЧЕСКАЯ ОШИБКА: не удалось сохранить неудачную версию для отката."
    fi
  fi
  exit "$status"
}
trap cleanup_install EXIT
CORE_VERSION="v6.1.1"
CORE_URL="https://api.github.com/repos/bigabius-source/openwrt/releases/assets/914538586"
CORE_SHA256="51ebaf9f7bd3b7dbaf67f23fb4f027228f8ea25d6a8d230efbb09d21ea25f7fb"
REPO_RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/3397a9818553f5623f7a92b4a5c064a122f3d192"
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
[ -r /proc/sys/kernel/random/uuid ] || die "Не доступен генератор UUID."
command -v uci >/dev/null 2>&1 || die "Не найдена uci."
command -v sha256sum >/dev/null 2>&1 || die "Не найдена sha256sum."
mkdir -p "$STAGE_DIR"
if [ -d "$APP_DIR" ]; then cp -a "$APP_DIR/." "$STAGE_DIR/" || die "Не удалось подготовить копию текущих данных." ; fi
mkdir -p "$STAGE_DIR/www/cgi-bin" "$STAGE_DIR/work" "$STAGE_DIR/data"; cd "$STAGE_DIR"
say "Загружаю Hiddify Core $CORE_VERSION…"
wget -q --header="Accept: application/octet-stream" -O core.tar.gz "$CORE_URL" || die "Не удалось скачать Hiddify Core."
CORE_ACTUAL_SHA256="$(sha256sum core.tar.gz | cut -d ' ' -f 1)"
[ "$CORE_ACTUAL_SHA256" = "$CORE_SHA256" ] || die "SHA-256 Core не совпадает."
tar -tzf core.tar.gz >/dev/null 2>&1 || die "Архив Core повреждён."
rm -f "$STAGE_DIR/hiddify-core"
tar -xzf core.tar.gz
CORE_BIN="$(find "$STAGE_DIR" -type f -name hiddify-core | head -n 1)"
[ -n "$CORE_BIN" ] || die "В архиве не найден hiddify-core."
[ "$CORE_BIN" = "$STAGE_DIR/hiddify-core" ] || cp "$CORE_BIN" "$STAGE_DIR/hiddify-core"
chmod 0755 "$STAGE_DIR/hiddify-core"; rm -f core.tar.gz
say "Загружаю лицензию Hiddify Core…"
wget -q -O "$STAGE_DIR/LICENSE-HIDDIFY-CORE-GPL-3.0.txt" "$REPO_RAW/licenses/LICENSE-HIDDIFY-CORE-GPL-3.0.txt" || die "Не удалось загрузить лицензию."
say "Загружаю файлы панели…"
for f in index.html style.css app.js diagnostics.js cgi-bin/api cgi-bin/status cgi-bin/start cgi-bin/stop cgi-bin/log cgi-bin/diagnostics cgi-bin/subscription cgi-bin/subscription-info cgi-bin/save-subscription cgi-bin/router-check cgi-bin/router-mode; do
  wget -q -O "$STAGE_DIR/www/$f" "$REPO_RAW/www/$f" || die "Не удалось загрузить $f."
done
wget -q -O "$STAGE_DIR/router-runtime.sh" "$REPO_RAW/router-runtime.sh" || die "Не удалось загрузить router-runtime.sh."
wget -q -O "$STAGE_DIR/router-endpoints.sh" "$REPO_RAW/router-endpoints.sh" || die "Не удалось загрузить router-endpoints.sh."
wget -q -O "$STAGE_DIR/router-host-state.sh" "$REPO_RAW/router-host-state.sh" || die "Не удалось загрузить router-host-state.sh."
chmod 0755 "$STAGE_DIR/router-runtime.sh" "$STAGE_DIR/router-endpoints.sh" "$STAGE_DIR/router-host-state.sh" "$STAGE_DIR/www/cgi-bin/"*
say "Проверяю загруженные файлы…"
for f in "$STAGE_DIR/hiddify-core" "$STAGE_DIR/LICENSE-HIDDIFY-CORE-GPL-3.0.txt" "$STAGE_DIR/www/index.html" "$STAGE_DIR/www/style.css" "$STAGE_DIR/www/app.js" "$STAGE_DIR/router-runtime.sh" "$STAGE_DIR/router-endpoints.sh" "$STAGE_DIR/router-host-state.sh"; do
  [ -s "$f" ] || die "Не найден или пустой файл: $f."
done
for f in "$STAGE_DIR"/www/cgi-bin/* "$STAGE_DIR"/router-runtime.sh "$STAGE_DIR"/router-endpoints.sh "$STAGE_DIR"/router-host-state.sh; do
  [ -f "$f" ] || continue
  case "$f" in *.js|*.css|*.html) continue;; esac
  sh -n "$f" || die "Синтаксическая ошибка в $f."
done
router_state=0
if [ -s "$APP_DIR/router.mode" ] || [ -s "$APP_DIR/router.tun" ] || [ -s "$APP_DIR/router-watchdog.pid" ] || [ -s "$APP_DIR/router-host.before" ] || [ -s "$APP_DIR/router-endpoints.json" ]; then router_state=1; fi
if [ "$router_state" -eq 1 ]; then
  router_disable_response="$(QUERY_STRING=action=disable REQUEST_METHOD=POST SULFAT_INTERNAL_ACTION=1 sh "$APP_DIR/www/cgi-bin/router-mode" 2>/dev/null | tail -n 1)"
  case "$router_disable_response" in *'"error"'*) die "Не удалось штатно остановить прозрачный режим; установка прервана, маршруты и firewall оставлены без изменений.";; esac
  router_state=0
fi
stop_managed "$APP_DIR/core.pid" "$APP_DIR/hiddify-core"
rm -f "$APP_DIR/router.mode" "$APP_DIR/router.tun" "$APP_DIR/tun.before"
stop_matching "$APP_DIR/hiddify-core"; stop_matching "$APP_DIR/www"
say "Очищаю старые временные настройки и подписки…"
rm -f "$STAGE_DIR"/*.pid "$STAGE_DIR"/core-api-check.tmp "$STAGE_DIR"/router.mode "$STAGE_DIR"/router.tun "$STAGE_DIR"/tun.before "$STAGE_DIR"/router-watchdog.pid "$STAGE_DIR"/router-host.before "$STAGE_DIR"/router-endpoints.json
mkdir -p "$STAGE_DIR/work" "$STAGE_DIR/data"
say "Переключаю проверенную версию; предыдущая копия останется для отката…"
if [ -d "$APP_DIR" ]; then mv "$APP_DIR" "$OLD_DIR" || die "Не удалось сохранить предыдущую версию."; fi
if ! mv "$STAGE_DIR" "$APP_DIR"; then
  [ ! -d "$OLD_DIR" ] || mv "$OLD_DIR" "$APP_DIR"
  die "Не удалось активировать новую версию; предыдущая папка восстановлена."
fi
[ ! -d "$OLD_DIR" ] || INSTALL_SWITCHED=1
cd "$APP_DIR"
if [ "$HTTPD_KIND" = busybox ]; then httpd -p 127.0.0.1:18089 -h "$APP_DIR/www" -f </dev/null >/dev/null 2>&1 & else uhttpd -p 127.0.0.1:18089 -h "$APP_DIR/www" -x /cgi-bin -f </dev/null >/dev/null 2>&1 & fi
echo $! > "$APP_DIR/subscription-httpd.pid"; sleep 1
kill -0 "$(cat "$APP_DIR/subscription-httpd.pid")" 2>/dev/null || die "Не запустился локальный сервер подписки."
LAN_IP="$(uci -q get network.lan.ipaddr 2>/dev/null || true)"
[ -n "$LAN_IP" ] || die "Не удалось определить LAN IP через UCI."
case "$LAN_IP" in *[!0-9.]*|'') die "Некорректный LAN IPv4.";; esac
"$APP_DIR/hiddify-core" grpcweb --connect --grpc 127.0.0.1:17078 --listen 127.0.0.1:18088 --workdir "$APP_DIR/work" </dev/null >> "$APP_DIR/grpcweb.log" 2>&1 &
echo $! > "$APP_DIR/grpcweb.pid"; sleep 2
wget -q -O /dev/null http://127.0.0.1:18088/api/status || die "Локальный Core API не запустился; открой «Диагностика» в панели или файл grpcweb.log."
AUTH_USER=sulfat
AUTH_PASS=""
if [ -s "$APP_DIR/access.txt" ] && [ -s "$APP_DIR/httpd.conf" ]; then
  AUTH_PASS="$(sed -n 's/^password=//p' "$APP_DIR/access.txt" | head -n 1)"
  [ "${#AUTH_PASS}" -ge 32 ] || die "Существующий пароль панели повреждён; файлы доступа сохранены для ручного восстановления."
  say "Сохраняю существующие учётные данные панели."
else
  AUTH_PASS="$(cat /proc/sys/kernel/random/uuid /proc/sys/kernel/random/uuid 2>/dev/null | tr -d '\055\r\n')"
  [ "${#AUTH_PASS}" -ge 32 ] || die "Не удалось создать пароль."
  if [ "$HTTPD_KIND" = busybox ]; then AUTH_HASH="$(httpd -m "$AUTH_PASS" 2>/dev/null || true)"; else AUTH_HASH="$(uhttpd -m "$AUTH_PASS" 2>/dev/null || true)"; fi
  case "$AUTH_HASH" in \$1\$*) AUTH_SECRET="$AUTH_HASH";; *) die "Не удалось создать хеш пароля."; esac
  printf '/:%s:%s\n' "$AUTH_USER" "$AUTH_SECRET" > "$APP_DIR/httpd.conf"
  printf 'user=%s\npassword=%s\n' "$AUTH_USER" "$AUTH_PASS" > "$APP_DIR/access.txt"
fi
chmod 0600 "$APP_DIR/httpd.conf" "$APP_DIR/access.txt"
if [ "$HTTPD_KIND" = busybox ]; then httpd -p "$LAN_IP:8088" -r "Sulfat Router" -h "$APP_DIR/www" -c "$APP_DIR/httpd.conf" -f </dev/null >/dev/null 2>&1 & else uhttpd -p "$LAN_IP:8088" -r "Sulfat Router" -h "$APP_DIR/www" -x /cgi-bin -c "$APP_DIR/httpd.conf" -f </dev/null >/dev/null 2>&1 & fi
echo $! > "$APP_DIR/httpd.pid"; sleep 1
kill -0 "$(cat "$APP_DIR/httpd.pid")" 2>/dev/null || die "Веб-сервер не запустился."
say "Веб-сервер: $HTTPD_KIND"
say "Панель запущена: http://$LAN_IP:8088"
say "Логин: $AUTH_USER"; say "Пароль сохранён в $APP_DIR/access.txt."
say "Сетевые настройки, firewall, LAN IP и WireGuard не изменялись."
say "Прозрачная маршрутизация включается автоматически при запуске Core."
INSTALL_SWITCHED=0
