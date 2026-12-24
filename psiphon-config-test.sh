#!/bin/sh
# Read-only test: verify Core 6.2.1 can build Sulfat's Psiphon unblocker chain.
# Does not stop/restart Core and does not change active settings or network rules.
set -eu
APP="${APP:-/tmp/sulfat-router}"
CORE="$APP/hiddify-core"
SETTINGS="$APP/settings.json"
POOL="$APP/server-pool.json"
TEST_SETTINGS="$APP/settings.psiphon-test.json"
TEST_CONFIG="$APP/config-psiphon-test.json"
LOG="$APP/psiphon-config-test.log"
say(){ printf '%s\n' "[sulfat-psiphon-test] $*"; }
die(){ say "ОШИБКА: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "Запусти от root."
[ -x "$CORE" ] || die "Не найден Hiddify Core: $CORE"
[ -s "$SETTINGS" ] || die "Нет сохранённых настроек: $SETTINGS"
[ -s "$POOL" ] || die "Нет общего пула серверов: $POOL"
command -v jq >/dev/null 2>&1 || die "Не найден jq."
VERSION="$("$CORE" version 2>&1)"
printf '%s\n' "$VERSION" | grep -Eq 'hiddify-core version v?6\.2\.1' || die "Тест рассчитан на Core 6.2.1: $VERSION"
trap 'rm -f "$TEST_SETTINGS" "$TEST_CONFIG"' EXIT HUP INT TERM
jq '. + {"chain-status":"unblocker","unblocker":{"mode":"psiphon","psiphon":{"region":"AUTO","protocol-mode":"auto"}}}' "$SETTINGS" > "$TEST_SETTINGS" || die "Не удалось подготовить тестовые настройки."
say "Проверяю сборку цепочки Proxy Unblocker → Psiphon…"
if ! "$CORE" build -c "$POOL" -d "$TEST_SETTINGS" -o "$TEST_CONFIG" > "$LOG" 2>&1; then
  cat "$LOG" >&2
  die "Core не смог собрать конфигурацию с Psiphon. Активное подключение не затронуто."
fi
[ -s "$TEST_CONFIG" ] || die "Core не создал тестовую конфигурацию."
if ! jq -e '[.outbounds[]? | select(.type=="psiphon")] | length>0' "$TEST_CONFIG" >/dev/null; then
  cat "$LOG" >&2
  jq '.outbounds' "$TEST_CONFIG" >&2
  die "В конфигурации не появился Psiphon outbound. Активное подключение не затронуто."
fi
say "УСПЕХ: Core 6.2.1 собрал Psiphon outbound."
jq -r '.outbounds[]? | select(.type=="psiphon") | "Тег: " + (.tag // "без тега") + "; регион: " + (.egress_region // "авто")' "$TEST_CONFIG"
say "Это только проверка сборки. Рабочий Core, настройки и маршрутизация не менялись."
