#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"

# CGI children must not inherit the request's stdin: Core treats the closed
# CGI pipe as an interrupt on some OpenWrt/uhttpd combinations.
grep -Fq '"${APP}/hiddify-core" -D "${APP}/work" run -c "${CONFIG_ARG}" -d "${APP}/settings.json" --listen 127.0.0.1:17078 </dev/null' "$ROOT/www/cgi-bin/start"
if grep -E 'hiddify-core.* run .*core\.log' "$ROOT/www/cgi-bin/router-mode" | grep -vF '</dev/null' >/dev/null; then
  echo "router-mode Core command inherits CGI stdin" >&2
  exit 1
fi

# A clean reinstall must remove the old runtime before creating the new one.
cleanup_line="$(grep -nF 'rm -rf "$APP_DIR"' "$ROOT/install.sh" | head -n 1 | cut -d: -f1)"
mkdir_line="$(grep -nF 'mkdir -p "$APP_DIR/www/cgi-bin"' "$ROOT/install.sh" | head -n 1 | cut -d: -f1)"
[ -n "$cleanup_line" ] && [ -n "$mkdir_line" ] && [ "$cleanup_line" -lt "$mkdir_line" ]
grep -Fq 'stop_matching "$APP_DIR/hiddify-core"' "$ROOT/install.sh"
grep -Fq 'stop_matching "$APP_DIR/www"' "$ROOT/install.sh"

echo "Core CGI detachment and clean runtime reinstall checks passed."

# grpcweb must be recreated after the Core gRPC listener is available.
grep -Fq 'grpcweb can retain a failed connection if it was started before Core' "$ROOT/www/cgi-bin/start"
grep -Fq "netstat -lnt 2>/dev/null | grep -q '127.0.0.1:17078'" "$ROOT/www/cgi-bin/start"
grep -Fq '"${APP}/hiddify-core" grpcweb --connect --grpc 127.0.0.1:17078' "$ROOT/www/cgi-bin/start"
