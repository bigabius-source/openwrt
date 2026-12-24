#!/bin/sh
# Replace only the Hiddify Core binary with the isolated v6.2.1 test build.
# Stop Core in the Sulfat panel before running. No UCI, firewall, or network changes.
set -eu
umask 077
APP_DIR="/tmp/sulfat-router"
MIRROR_BRANCH="core-mirror-v6.2.1-test"
MIRROR_RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/$MIRROR_BRANCH/core"
MIRROR_CDN="https://cdn.jsdelivr.net/gh/bigabius-source/openwrt@$MIRROR_BRANCH/core"
EXPECTED_VERSION="v6.2.1"
EXPECTED_SHA256="81252178a934671db5be1dfd47545f644621ce25904921db2dd1b3de9f7e1c0d"
BACKUP="$APP_DIR/hiddify-core.v6.1.1.test-backup"
STAGE="/tmp/.sulfat-core-test.$$"
say() { printf '%s\n' "[sulfat-core-test] $*"; }
die() { say "ОШИБКА: $*" >&2; exit 1; }
core_stopped() {
  for proc in /proc/[0-9]*/cmdline; do
    [ -r "$proc" ] || continue
    args="$(tr '\000' '\n' < "$proc" 2>/dev/null || true)"
    exe="$(printf '%s\n' "$args" | sed -n '1p')"
    [ "$exe" = "$APP_DIR/hiddify-core" ] || continue
    # The router starts the main engine as: hiddify-core -D WORKDIR run ...
    # grpcweb is a separate panel helper and is intentionally allowed to remain.
    if printf '%s\n' "$args" | grep -qx 'grpcweb'; then
      continue
    fi
    if printf '%s\n' "$args" | grep -qx 'run'; then
      return 1
    fi
  done
  return 0
}
[ "$(id -u)" = 0 ] || die "Запусти от root."
[ "$(uname -m)" = x86_64 ] || die "Тестовый бинарник предназначен только для x86_64."
[ -x "$APP_DIR/hiddify-core" ] || die "Не найден текущий Core: $APP_DIR/hiddify-core"
if [ "${1:-}" = "--rollback" ]; then
  core_stopped || die "Сначала останови Core в панели Sulfat, затем повтори откат."
  [ -s "$BACKUP" ] || die "Резервная копия v6.1.1 не найдена: $BACKUP"
  cp -p "$BACKUP" "$APP_DIR/hiddify-core.rollback"
  chmod 0755 "$APP_DIR/hiddify-core.rollback"
  mv -f "$APP_DIR/hiddify-core.rollback" "$APP_DIR/hiddify-core"
  "$APP_DIR/hiddify-core" version
  say "Возвращён прежний бинарник. Запусти Core из панели."
  exit 0
fi
[ "$#" -eq 0 ] || die "Использование: sh update-core-test.sh [--rollback]"
core_stopped || die "Сначала нажми «Остановить Core» в панели Sulfat. Панель при этом останется доступна."
command -v wget >/dev/null 2>&1 || die "Не найден wget."
command -v tar >/dev/null 2>&1 || die "Не найден tar."
command -v sha256sum >/dev/null 2>&1 || die "Не найден sha256sum."
mkdir -p "$STAGE/core"
trap 'rm -rf "$STAGE"' EXIT HUP INT TERM
download() {
  name="$1"; dest="$2"
  if wget -q -O "$dest" "$MIRROR_RAW/$name" && [ -s "$dest" ]; then return 0; fi
  rm -f "$dest"
  if wget -q -O "$dest" "$MIRROR_CDN/$name" && [ -s "$dest" ]; then return 0; fi
  rm -f "$dest"
  return 1
}
say "Загружаю манифест отдельного тестового зеркала…"
download manifest "$STAGE/core/manifest" || die "Не удалось получить манифест тестового зеркала."
VERSION="$(sed -n 's/^version=//p' "$STAGE/core/manifest" | head -n 1)"
PARTS="$(sed -n 's/^parts=//p' "$STAGE/core/manifest" | head -n 1)"
SHA="$(sed -n 's/^sha256=//p' "$STAGE/core/manifest" | head -n 1)"
[ "$VERSION" = "$EXPECTED_VERSION" ] || die "В зеркале неожиданная версия: $VERSION"
[ "$SHA" = "$EXPECTED_SHA256" ] || die "SHA-256 в манифесте не совпадает с закреплённым."
case "$PARTS" in ''|*[!0-9]*) die "Некорректное число частей в манифесте." ;; esac
[ "$PARTS" -ge 1 ] && [ "$PARTS" -le 16 ] || die "Недопустимое число частей: $PARTS"
: > "$STAGE/core.tar.gz"
i=0
while [ "$i" -lt "$PARTS" ]; do
  part="$(printf 'part-%03d' "$i")"
  download "$part" "$STAGE/core/$part" || die "Не удалось скачать $part."
  cat "$STAGE/core/$part" >> "$STAGE/core.tar.gz"
  rm -f "$STAGE/core/$part"
  i=$((i + 1))
done
ACTUAL="$(sha256sum "$STAGE/core.tar.gz" | awk '{print $1}')"
[ "$ACTUAL" = "$EXPECTED_SHA256" ] || die "Контрольная сумма архива не совпадает."
tar -tzf "$STAGE/core.tar.gz" >/dev/null 2>&1 || die "Архив повреждён."
tar -xzf "$STAGE/core.tar.gz" -C "$STAGE/core"
BIN="$(find "$STAGE/core" -type f -name hiddify-core | head -n 1)"
[ -n "$BIN" ] || die "В архиве не найден hiddify-core."
chmod 0755 "$BIN"
OUTPUT="$("$BIN" version 2>&1)" || die "Новый бинарник не запускается."
printf '%s\n' "$OUTPUT" | grep -Eq 'hiddify-core version v?6\.2\.1' || die "Бинарник не подтвердил версию 6.2.1: $OUTPUT"
"$BIN" run --help >/dev/null 2>&1 || die "В новом Core отсутствует команда run."
"$BIN" grpcweb --help >/dev/null 2>&1 || die "В новом Core отсутствует команда grpcweb."
if [ ! -s "$BACKUP" ]; then
  cp -p "$APP_DIR/hiddify-core" "$BACKUP"
  chmod 0755 "$BACKUP"
fi
cp "$BIN" "$APP_DIR/hiddify-core.new"
chmod 0755 "$APP_DIR/hiddify-core.new"
mv -f "$APP_DIR/hiddify-core.new" "$APP_DIR/hiddify-core"
INSTALLED="$("$APP_DIR/hiddify-core" version 2>&1)" || {
  cp -p "$BACKUP" "$APP_DIR/hiddify-core.rollback"
  mv -f "$APP_DIR/hiddify-core.rollback" "$APP_DIR/hiddify-core"
  die "Новый бинарник не прошёл финальную проверку; восстановлен прежний Core."
}
printf '%s\n' "$INSTALLED" | grep -Eq 'hiddify-core version v?6\.2\.1' || {
  cp -p "$BACKUP" "$APP_DIR/hiddify-core.rollback"
  mv -f "$APP_DIR/hiddify-core.rollback" "$APP_DIR/hiddify-core"
  die "Финальная проверка версии не пройдена; восстановлен прежний Core."
}
say "Hiddify Core 6.2.1 установлен. Резервная копия 6.1.1: $BACKUP"
say "Теперь запусти Core кнопкой в панели Sulfat. Сеть и настройки OpenWrt скрипт не менял."
