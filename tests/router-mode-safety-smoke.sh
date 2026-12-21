#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
APP=/tmp/sulfat-router
rm -rf "$APP"
mkdir -p "$APP"
printf 'sentinel-core-pid\n' > "$APP/core.pid"
printf 'sentinel-settings\n' > "$APP/settings.json"
printf 'sentinel-subscription\n' > "$APP/subscription.txt"
before="$(find "$APP" -type f -exec sha256sum {} \; | sort)"
response="$(printf 'action=1' | QUERY_STRING=action=enable REQUEST_METHOD=POST CONTENT_LENGTH=8 HTTP_HOST=192.168.80.100 HTTP_ORIGIN=http://192.168.80.100 sh "$ROOT/www/cgi-bin/router-mode")"
printf '%s\n' "$response" | grep -q 'IPv6'
printf '%s\n' "$response" | grep -q 'IPv4-only'
after="$(find "$APP" -type f -exec sha256sum {} \; | sort)"
[ "$before" = "$after" ]
[ "$(cat "$APP/core.pid")" = sentinel-core-pid ]
[ "$(cat "$APP/settings.json")" = sentinel-settings ]
[ "$(cat "$APP/subscription.txt")" = sentinel-subscription ]
rm -rf "$APP"
echo "Router-mode enable is blocked before touching runtime state while IPv6 must remain an independent bypass."
