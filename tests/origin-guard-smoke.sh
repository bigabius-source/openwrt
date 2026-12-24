#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
. "$ROOT/auth-lib.sh"
HTTP_HOST="192.168.80.100:8088"
HTTP_ORIGIN="https://192.168.80.100:8088"
sulfat_origin_valid
HTTP_ORIGIN="http://192.168.80.100:8088"
if sulfat_origin_valid; then echo "HTTP origin must be rejected" >&2; exit 1; fi
HTTP_ORIGIN="https://192.168.80.100"
if sulfat_origin_valid; then echo "Origin with wrong port must be rejected" >&2; exit 1; fi
HTTP_ORIGIN="https://evil.example:8088"
if sulfat_origin_valid; then echo "Foreign origin must be rejected" >&2; exit 1; fi
APP=/tmp/sulfat-router
mkdir -p "$APP"
cp "$ROOT/auth-lib.sh" "$APP/auth-lib.sh"
cp "$ROOT/auth-guard.sh" "$APP/auth-guard.sh"
printf 'action=1' | REMOTE_ADDR=127.0.0.1 REQUEST_METHOD=POST CONTENT_LENGTH=8 HTTP_HOST="$HTTP_HOST" HTTP_ORIGIN="http://192.168.80.100:8088" sh "$ROOT/www/cgi-bin/stop" > /tmp/sulfat-origin-reject.txt
grep -q 'Запрос должен поступать с адреса панели' /tmp/sulfat-origin-reject.txt
rm -rf "$APP"
echo "HTTPS same-origin accepted; HTTP, foreign host, wrong port and CGI cross-origin request rejected."
