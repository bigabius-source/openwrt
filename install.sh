#!/bin/sh
# Sulfat Router bootstrap — OpenWrt 25.12+ x86_64, runtime-only in /tmp.
set -eu

APP_DIR="/tmp/sulfat-router"
CORE_VERSION="v6.1.1"
CORE_URL="https://github.com/hiddify/hiddify-core/releases/download/${CORE_VERSION}/hiddify-core-linux-amd64-musl.tar.gz"
REPO_RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/main"

say() { printf '%s\n' "[router-panel] $*"; }
die() { say "ОШИБКА: $*" >&2; exit 1; }

[ "$(id -u)" = "0" ] || die "Запусти скрипт от root."
[ -r /etc/openwrt_release ] || die "Это не OpenWrt."
. /etc/openwrt_release
[ "${DISTRIB_RELEASE%%.*}" -ge 25 ] 2>/dev/null || die "Нужен OpenWrt 25.12 или новее."
ARCH="$(uname -m)"
[ "$ARCH" = "x86_64" ] || die "Поддерживается только x86_64, обнаружено: $ARCH"

command -v wget >/dev/null 2>&1 || die "Не найден wget."
command -v tar >/dev/null 2>&1 || die "Не найден tar."
command -v httpd >/dev/null 2>&1 || die "Не найден BusyBox httpd."
command -v base64 >/dev/null 2>&1 || die "Не найдена команда base64."

mkdir -p "$APP_DIR/www/cgi-bin" "$APP_DIR/work" "$APP_DIR/data"
cd "$APP_DIR"

say "Загружаю Hiddify Core $CORE_VERSION (musl x86_64)…"
wget -q -O core.tar.gz "$CORE_URL" || die "Не удалось скачать Hiddify Core."
tar -tzf core.tar.gz >/dev/null 2>&1 || die "Архив Hiddify Core повреждён."
tar -xzf core.tar.gz
CORE_BIN="$(find "$APP_DIR" -type f -name hiddify-core | head -n 1)"
[ -n "$CORE_BIN" ] || die "В архиве не найден hiddify-core."
cp "$CORE_BIN" "$APP_DIR/hiddify-core"
chmod 0755 "$APP_DIR/hiddify-core"
rm -f core.tar.gz

say "Загружаю файлы панели…"
for f in index.html style.css app.js cgi-bin/status cgi-bin/start cgi-bin/stop cgi-bin/log; do
  wget -q -O "$APP_DIR/www/$f" "$REPO_RAW/$f" || die "Не удалось загрузить $f."
done
chmod 0755 "$APP_DIR/www/cgi-bin/"*

# Do not alter UCI, firewall, LAN address, or persistent filesystem.
if [ -f "$APP_DIR/httpd.pid" ] && kill -0 "$(cat "$APP_DIR/httpd.pid")" 2>/dev/null; then
  kill "$(cat "$APP_DIR/httpd.pid")" 2>/dev/null || true
fi
httpd -p 0.0.0.0:8088 -h "$APP_DIR/www" -c "$APP_DIR/httpd.conf" -f &
echo $! > "$APP_DIR/httpd.pid"

say "Панель запущена: http://192.168.80.100:8088"
say "Все файлы и настройки находятся в $APP_DIR и исчезнут после перезагрузки."
say "Пока запущен только веб-интерфейс. Прозрачная маршрутизация не включается автоматически."
