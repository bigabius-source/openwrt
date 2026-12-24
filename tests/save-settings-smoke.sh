#!/bin/sh
set -eu
# These smoke tests invoke CGI locally; emulate the loopback peer used by the private relay.
export REMOTE_ADDR=127.0.0.1
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
APP=/tmp/sulfat-router
PERSIST_DIR="$(mktemp -d)"
trap 'rm -rf "$APP" "$PERSIST_DIR"' EXIT
mkdir -p "$APP"
cp "$ROOT/auth-lib.sh" "$APP/auth-lib.sh"
cp "$ROOT/auth-guard.sh" "$APP/auth-guard.sh"
SETTINGS='{"remote-dns-address":"https://1.1.1.1/dns-query","direct-dns-address":"local","route-rule":{"rules":[]}}'
BODY="$(SETTINGS="$SETTINGS" python3 -c 'import os,urllib.parse; print(urllib.parse.urlencode({"action":"1","settings":os.environ["SETTINGS"]}))')"
printf '%s' "$BODY" | SULFAT_PERSIST_DIR="$PERSIST_DIR" REQUEST_METHOD=POST HTTP_HOST=router HTTP_ORIGIN=https://router CONTENT_LENGTH="$(printf '%s' "$BODY" | wc -c | tr -d '[:space:]')" sh "$ROOT/www/cgi-bin/save-settings" > /tmp/sulfat-save-settings.json
sed '1,3d' /tmp/sulfat-save-settings.json > /tmp/sulfat-save-settings-body.json
python3 - <<'PY'
import json
d=json.load(open("/tmp/sulfat-save-settings-body.json"))
assert d.get("saved") is True, d
print("Save-settings accepts the form action marker without a custom X-* header.")
PY
cmp "$APP/settings.json" "$PERSIST_DIR/settings.json"
BAD='settings=%7B%7D'
printf '%s' "$BAD" | SULFAT_PERSIST_DIR="$PERSIST_DIR" REQUEST_METHOD=POST HTTP_HOST=router HTTP_ORIGIN=https://router CONTENT_LENGTH="$(printf '%s' "$BAD" | wc -c | tr -d '[:space:]')" sh "$ROOT/www/cgi-bin/save-settings" > /tmp/sulfat-save-settings-bad.txt
grep -q 'Нет маркера защищённого действия' /tmp/sulfat-save-settings-bad.txt
echo "Missing action marker is rejected."
