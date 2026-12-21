#!/bin/sh
# Sulfat Router bootstrap — OpenWrt 25.12+ x86_64, runtime-only in /tmp.
set -eu

# Preserve background daemons across SSH disconnects without an external daemonizer.
trap '' HUP

APP_DIR="/tmp/sulfat-router"
CORE_VERSION="v6.1.1"
CORE_URL="https://api.github.com/repos/bigabius-source/openwrt/releases/assets/914538586"
CORE_SHA256="51ebaf9f7bd3b7dbaf67f23fb4f027228f8ea25d6a8d230efbb09d21ea25f7fb"
REPO_RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/main"

say() { printf '%s\n' "[router-panel] $*"; }
die() { say "ОШИБКА: $*" >&2; exit 1; }

# Only stop processes whose live command line proves they belong to this runtime.
# A stale PID file must never cause an unrelated process to be killed.
stop_managed() {
  pidfile="$1"
  needle="$2"
  [ -s "$pidfile" ] || return 0
  pid="$(cat "$pidfile" 2>/dev/null || true)"
  case "$pid" in ''|*[!0-9]*) rm -f "$pidfile"; return 0;; esac
  if [ -r "/proc/$pid/cmdline" ]; then
    cmdline="$(tr '\000' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)"
    case "$cmdline" in
      *"$needle"*)
        kill "$pid" 2>/dev/null || true
        n=0
        while kill -0 "$pid" 2>/dev/null && [ "$n" -lt 5 ]; do
          sleep 1
          n=$((n+1))
        done
        if kill -0 "$pid" 2>/dev/null; then
          cmdline="$(tr '\000' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)"
          case "$cmdline" in *"$needle"*) kill -9 "$pid" 2>/dev/null || true;; esac
        fi
        ;;
    esac
  fi
  rm -f "$pidfile"
}


# Recover orphaned daemons whose PID files were lost. Match only processes
# whose live argv contains this exact runtime path; never kill by port alone.
stop_matching() {
  needle="$1"
  for proc in /proc/[0-9]*/cmdline; do
    [ -r "$proc" ] || continue
    p="${proc#/proc/}"; p="${p%/cmdline}"
    [ "$p" = "$$" ] && continue
    cmdline="$(tr '\\000' ' ' < "$proc" 2>/dev/null || true)"
    case "$cmdline" in *"$needle"*) ;; *) continue;; esac
    kill "$p" 2>/dev/null || true
    n=0
    while [ -r "/proc/$p/cmdline" ] && [ "$n" -lt 5 ]; do
      cmdline="$(tr '\\000' ' ' < "/proc/$p/cmdline" 2>/dev/null || true)"
      case "$cmdline" in *"$needle"*) sleep 1;; *) break;; esac
      n=$((n+1))
    done
    if [ -r "/proc/$p/cmdline" ]; then
      cmdline="$(tr '\\000' ' ' < "/proc/$p/cmdline" 2>/dev/null || true)"
      case "$cmdline" in *"$needle"*) kill -9 "$p" 2>/dev/null || true;; esac
    fi
  done
}

[ "$(id -u)" = "0" ] || die "Запусти скрипт от root."
[ -r /etc/openwrt_release ] || die "Это не OpenWrt."
. /etc/openwrt_release
RELEASE_MAJOR="${DISTRIB_RELEASE%%.*}"
RELEASE_REST="${DISTRIB_RELEASE#*.}"
RELEASE_MINOR="${RELEASE_REST%%.*}"
case "$RELEASE_MAJOR:$RELEASE_MINOR" in *[!0-9:]*|:*) die "Не удалось определить версию OpenWrt: $DISTRIB_RELEASE";; esac
[ "$RELEASE_MAJOR" -gt 25 ] 2>/dev/null || { [ "$RELEASE_MAJOR" -eq 25 ] 2>/dev/null && [ "$RELEASE_MINOR" -ge 12 ] 2>/dev/null; } || die "Нужен OpenWrt 25.12 или новее."
ARCH="$(uname -m)"
[ "$ARCH" = "x86_64" ] || die "Поддерживается только x86_64, обнаружено: $ARCH"

command -v wget >/dev/null 2>&1 || die "Не найден wget."
command -v tar >/dev/null 2>&1 || die "Не найден tar."
# Prefer the BusyBox applet when present; otherwise use OpenWrt's uHTTPd.
# Do not install packages or write anything outside /tmp.
HTTPD_KIND=""
if command -v httpd >/dev/null 2>&1; then
  HTTPD_KIND="busybox"
elif command -v uhttpd >/dev/null 2>&1; then
  HTTPD_KIND="uhttpd"
else
  die "Не найден веб-сервер: нужен BusyBox httpd или штатный uhttpd. Ничего не устанавливаю в систему."
fi
 [ -r /proc/sys/kernel/random/uuid ] || die "Не доступен системный генератор UUID для временного пароля."
command -v uci >/dev/null 2>&1 || die "Не найдена команда uci."
command -v tr >/dev/null 2>&1 || die "Не найдена команда tr."
command -v sha256sum >/dev/null 2>&1 || die "Не найдена команда sha256sum для проверки Hiddify Core."

mkdir -p "$APP_DIR/www/cgi-bin" "$APP_DIR/work" "$APP_DIR/data"
cd "$APP_DIR"

say "Загружаю Hiddify Core $CORE_VERSION (musl x86_64)…"
wget -q --header="Accept: application/octet-stream" -O core.tar.gz "$CORE_URL" || die "Не удалось скачать Hiddify Core через GitHub API."
CORE_ACTUAL_SHA256="$(sha256sum core.tar.gz | cut -d " " -f 1)"
[ "$CORE_ACTUAL_SHA256" = "$CORE_SHA256" ] || die "SHA-256 Hiddify Core не совпадает; архив удалён."
tar -tzf core.tar.gz >/dev/null 2>&1 || die "Архив Hiddify Core повреждён."
tar -xzf core.tar.gz
CORE_BIN="$(find "$APP_DIR" -type f -name hiddify-core | head -n 1)"
[ -n "$CORE_BIN" ] || die "В архиве не найден hiddify-core."
if [ "$CORE_BIN" != "$APP_DIR/hiddify-core" ]; then
  cp "$CORE_BIN" "$APP_DIR/hiddify-core"
fi
chmod 0755 "$APP_DIR/hiddify-core"
rm -f core.tar.gz

say "Загружаю лицензию Hiddify Core…"
wget -q -O "$APP_DIR/LICENSE-HIDDIFY-CORE-GPL-3.0.txt" "$REPO_RAW/licenses/LICENSE-HIDDIFY-CORE-GPL-3.0.txt" || die "Не удалось загрузить лицензию Hiddify Core."
say "Загружаю файлы панели…"
for f in index.html style.css app.js cgi-bin/api cgi-bin/status cgi-bin/start cgi-bin/stop cgi-bin/log cgi-bin/subscription cgi-bin/subscription-info cgi-bin/save-subscription cgi-bin/router-check cgi-bin/router-mode; do
  wget -q -O "$APP_DIR/www/$f" "$REPO_RAW/www/$f" || die "Не удалось загрузить $f."
done
wget -q -O "$APP_DIR/router-runtime.sh" "$REPO_RAW/router-runtime.sh" || die "Не удалось загрузить router-runtime.sh."
chmod 0755 "$APP_DIR/router-runtime.sh" "$APP_DIR/www/cgi-bin/"*

# Stop the previous router-mode watchdog, Core, and its runtime-only network state.
# The Core must exit before we flush its reserved nftables table and policy routes.
router_state=0
if [ -s "$APP_DIR/router.mode" ] || [ -s "$APP_DIR/router.tun" ] || [ -s "$APP_DIR/router-watchdog.pid" ]; then router_state=1; fi
if [ -s "$APP_DIR/router-watchdog.pid" ]; then
  old_watchdog="$(cat "$APP_DIR/router-watchdog.pid" 2>/dev/null || true)"
  case "$old_watchdog" in ''|*[!0-9]*) ;; *)
    if [ -r "/proc/$old_watchdog/cmdline" ] && tr '\000' ' ' < "/proc/$old_watchdog/cmdline" | grep -Fq "$APP_DIR/router-runtime.sh watch"; then kill "$old_watchdog" 2>/dev/null || true; fi
    ;;
  esac
  sleep 1
  rm -f "$APP_DIR/router-watchdog.pid"
fi
stop_managed "$APP_DIR/core.pid" "$APP_DIR/hiddify-core"
if [ "$router_state" -eq 1 ] && [ -x "$APP_DIR/router-runtime.sh" ]; then
  tun="$(cat "$APP_DIR/router.tun" 2>/dev/null || true)"
  sh "$APP_DIR/router-runtime.sh" cleanup "$tun" >/dev/null 2>&1 || true
fi
rm -f "$APP_DIR/router.mode" "$APP_DIR/router.tun" "$APP_DIR/tun.before"
# Recover old Core/control and web daemons even if their PID files vanished.
stop_matching "$APP_DIR/hiddify-core"
stop_matching "$APP_DIR/www"

# A reinstall starts from a clean runtime state while preserving only the downloaded
# Core binary, panel assets, license and runtime controller.
say "Очищаю старые временные настройки и подписки…"
rm -f "$APP_DIR/access.txt" "$APP_DIR/httpd.conf" "$APP_DIR"/*.pid
rm -f "$APP_DIR"/subscription*.txt "$APP_DIR"/settings*.json "$APP_DIR"/config*.json
rm -f "$APP_DIR"/*.log "$APP_DIR"/router.mode "$APP_DIR"/router.tun "$APP_DIR"/tun.before
rm -rf "$APP_DIR/work" "$APP_DIR/data"
mkdir -p "$APP_DIR/work" "$APP_DIR/data"

# A loopback-only subscription relay enforces an 8-hour refresh interval (about 3/day).
if [ "$HTTPD_KIND" = "busybox" ]; then
  httpd -p 127.0.0.1:18089 -h "$APP_DIR/www" -f </dev/null >/dev/null 2>&1 &
else
  uhttpd -p 127.0.0.1:18089 -h "$APP_DIR/www" -x /cgi-bin -f </dev/null >/dev/null 2>&1 &
fi
echo $! > "$APP_DIR/subscription-httpd.pid"
sleep 1
kill -0 "$(cat "$APP_DIR/subscription-httpd.pid")" 2>/dev/null || die "Не запустился локальный сервер обновления подписки."

# Read the existing LAN address; never change network/UCI settings.
LAN_IP="$(uci -q get network.lan.ipaddr 2>/dev/null || true)"
[ -n "$LAN_IP" ] || die "Не удалось определить LAN IP через UCI; веб-панель не запущена."
case "$LAN_IP" in *[!0-9.]*|'') die "Некорректный LAN IPv4: $LAN_IP";; esac

# Keep the Core gRPC/HTTP control API on loopback only. The authenticated
# authenticated Sulfat panel is the only LAN-facing entry point.
"$APP_DIR/hiddify-core" grpcweb --connect --grpc 127.0.0.1:17078 --listen 127.0.0.1:18088 --workdir "$APP_DIR/work" </dev/null >> "$APP_DIR/grpcweb.log" 2>&1 &
echo $! > "$APP_DIR/grpcweb.pid"
sleep 2
wget -q -O /dev/null http://127.0.0.1:18088/api/status || die "Локальный Hiddify Core API не запустился; смотри $APP_DIR/grpcweb.log."

# Generate a temporary per-install password and protect every panel/CGI URL.
AUTH_USER="sulfat"
AUTH_PASS="$(cat /proc/sys/kernel/random/uuid /proc/sys/kernel/random/uuid 2>/dev/null | tr -d '\055\r\n')"
[ "${#AUTH_PASS}" -ge 32 ] || die "Не удалось создать пароль панели."
if [ "$HTTPD_KIND" = "busybox" ]; then
  AUTH_HASH="$(httpd -m "$AUTH_PASS" 2>/dev/null || true)"
else
  AUTH_HASH="$(uhttpd -m "$AUTH_PASS" 2>/dev/null || true)"
fi
case "$AUTH_HASH" in \$1\$*) AUTH_SECRET="$AUTH_HASH";; *) die "Не удалось создать совместимый MD5-crypt хеш пароля; отказываюсь запускать панель без надёжной авторизации.";; esac
printf '/:%s:%s\n' "$AUTH_USER" "$AUTH_SECRET" > "$APP_DIR/httpd.conf"
printf 'user=%s\npassword=%s\n' "$AUTH_USER" "$AUTH_PASS" > "$APP_DIR/access.txt"
chmod 0600 "$APP_DIR/httpd.conf" "$APP_DIR/access.txt"

# Do not alter UCI, firewall, LAN address, or persistent filesystem.
if [ "$HTTPD_KIND" = "busybox" ]; then
  httpd -p "$LAN_IP:8088" -r "Sulfat Router" -h "$APP_DIR/www" -c "$APP_DIR/httpd.conf" -f </dev/null >/dev/null 2>&1 &
else
  uhttpd -p "$LAN_IP:8088" -r "Sulfat Router" -h "$APP_DIR/www" -x /cgi-bin -c "$APP_DIR/httpd.conf" -f </dev/null >/dev/null 2>&1 &
fi
echo $! > "$APP_DIR/httpd.pid"
sleep 1
kill -0 "$(cat "$APP_DIR/httpd.pid")" 2>/dev/null || die "Веб-сервер не запустился с Basic Auth; панель не открыта."

say "Веб-сервер: $HTTPD_KIND"
say "Панель запущена: http://$LAN_IP:8088"
say "Логин: $AUTH_USER"
say "Пароль: $AUTH_PASS"
say "Доступ ограничен LAN-интерфейсом; порт нельзя публиковать в интернет."
say "Все файлы и настройки находятся в $APP_DIR и исчезнут после перезагрузки."
say "Пока запущен только веб-интерфейс. Прозрачная маршрутизация не включается автоматически."
