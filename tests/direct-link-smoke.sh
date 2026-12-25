#!/bin/sh
set -eux
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
APP="$TMP/app"
PERSIST="$TMP/persist"
BIN="$TMP/bin"
mkdir -p "$APP" "$PERSIST" "$BIN"
export APP SULFAT_PERSIST_DIR="$PERSIST" CAPTURE_INPUT="$TMP/core-input.txt" TMP
cat > "$APP/hiddify-core" <<'CORE'
#!/bin/sh
[ "$1" = parse ] || exit 2
cp "$2" "$CAPTURE_INPUT"
cat > "$4" <<'JSON'
{"outbounds":[{"type":"vless","tag":"Direct VLESS","server":"example.net","server_port":443,"uuid":"00000000-0000-0000-0000-000000000001"}]}
JSON
CORE
chmod 0755 "$APP/hiddify-core"
cat > "$APP/server-pool.sh" <<'POOL'
#!/bin/sh
exit 0
POOL
chmod 0755 "$APP/server-pool.sh"
cat > "$BIN/wget" <<'WGET'
#!/bin/sh
echo called >> "$TMP/wget-called"
exit 99
WGET
chmod 0755 "$BIN/wget"
export PATH="$BIN:$PATH"
LINK='vless://00000000-0000-0000-0000-000000000001@example.net:443?security=reality&type=tcp#direct-test'
ENCODED='vless%3A%2F%2F00000000-0000-0000-0000-000000000001%40example.net%3A443%3Fsecurity%3Dreality%26type%3Dtcp%23direct-test'
BODY="action=1&subscription=$ENCODED"
RESPONSE="$TMP/save.json"
printf '%s' "$BODY" | REQUEST_METHOD=POST REMOTE_ADDR=127.0.0.1 HTTP_ORIGIN=http://router HTTP_HOST=router CONTENT_LENGTH="${#BODY}" sh "$ROOT/www/cgi-bin/save-subscription" > "$RESPONSE"
sed '1,3d' "$RESPONSE" > "$TMP/save-body.json"
jq -e '.ok == true and .prefetched == true and .active == true' "$TMP/save-body.json" >/dev/null
ID="$(jq -r '.id' "$TMP/save-body.json")"
[ "$(cat "$PERSIST/catalog/$ID/source.txt")" = "$LINK" ]
grep -Fq "$LINK" "$CAPTURE_INPUT"
[ -s "$PERSIST/catalog/$ID/parsed.json" ]
[ ! -e "$TMP/wget-called" ]

BODY="action=1&id=$ID"
printf '%s' "$BODY" | REQUEST_METHOD=POST REMOTE_ADDR=127.0.0.1 HTTP_ORIGIN=http://router HTTP_HOST=router CONTENT_LENGTH="${#BODY}" sh "$ROOT/www/cgi-bin/refresh-subscription" > "$TMP/refresh.json"
sed '1,3d' "$TMP/refresh.json" > "$TMP/refresh-body.json"
jq -e '.ok == true and .updated == true and .vless == 1' "$TMP/refresh-body.json" >/dev/null
grep -Fq "$LINK" "$CAPTURE_INPUT"
[ ! -e "$TMP/wget-called" ]
[ ! -e "$APP/subscription-refresh-$ID.lock" ]
echo "Direct proxy URI save, Core parse, refresh and no-network behavior passed."
