#!/bin/sh
set -eux
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
APP="$TMP/app"
PERSIST="$TMP/persist"
mkdir -p "$APP" "$PERSIST/catalog/aaaaaaaaaaaaaaaa" "$PERSIST/catalog/bbbbbbbbbbbbbbbb"
printf '%s\n' 'https://one.example/sub' > "$PERSIST/catalog/aaaaaaaaaaaaaaaa/source.txt"
printf '%s\n' 'https://two.example/sub' > "$PERSIST/catalog/bbbbbbbbbbbbbbbb/source.txt"
cat > "$PERSIST/catalog/aaaaaaaaaaaaaaaa/parsed.json" <<'JSON'
{"outbounds":[
 {"type":"vless","tag":"Shared A","server":"shared.example","server_port":443,"uuid":"same-id"},
 {"type":"trojan","tag":"Only A","server":"only-a.example","server_port":443,"password":"a"},
 {"type":"direct","tag":"direct"}
]}
JSON
cat > "$PERSIST/catalog/bbbbbbbbbbbbbbbb/parsed.json" <<'JSON'
{"outbounds":[
 {"type":"vless","tag":"Shared B","server":"shared.example","server_port":443,"uuid":"same-id"},
 {"type":"hysteria2","tag":"Only B","server":"only-b.example","server_port":443,"password":"b"},
 {"type":"selector","tag":"select","outbounds":["Shared B"]}
]}
JSON
APP="$APP" SULFAT_PERSIST_DIR="$PERSIST" sh "$ROOT/server-pool.sh"
jq -e '.outbounds|length==3' "$APP/server-pool.json" >/dev/null
jq -e '[.items[0].items[]|select(.server=="shared.example")]|length==1' "$APP/server-pool-index.json" >/dev/null
jq -e '[.items[0].items[]|select(.server=="shared.example")][0].sources|length==2' "$APP/server-pool-index.json" >/dev/null
SHARED_TAG="$(jq -r '.items[0].items[]|select(.server=="shared.example")|.tag' "$APP/server-pool-index.json")"
jq -e '[.items[0].items[].server]|index("only-a.example")!=null and index("only-b.example")!=null' "$APP/server-pool-index.json" >/dev/null
rm -rf "$PERSIST/catalog/aaaaaaaaaaaaaaaa"
APP="$APP" SULFAT_PERSIST_DIR="$PERSIST" sh "$ROOT/server-pool.sh"
jq -e '.outbounds|length==2' "$APP/server-pool.json" >/dev/null
jq -e --arg tag "$SHARED_TAG" '[.items[0].items[]|select(.server=="shared.example")][0] | .sources==["two.example"] and .tag==$tag' "$APP/server-pool-index.json" >/dev/null
jq -e '[.items[0].items[].server]|index("only-a.example")==null and index("only-b.example")!=null' "$APP/server-pool-index.json" >/dev/null

# The Core-facing local endpoint must advertise automatic subscription refresh.
cp "$ROOT/server-pool.sh" "$APP/server-pool.sh"
chmod 0755 "$APP/server-pool.sh"
date +%s > "$PERSIST/catalog/bbbbbbbbbbbbbbbb/time.txt"
APP="$APP" SULFAT_PERSIST_DIR="$PERSIST" sh "$ROOT/www/cgi-bin/server-pool" > "$TMP/pool-response.txt"
grep -Fq 'Profile-Update-Interval: 8' "$TMP/pool-response.txt"
sed '1,4d' "$TMP/pool-response.txt" | jq -e '.outbounds|length==2' >/dev/null
# Refresh-lock regression checks: live owners are preserved and dead owners are reclaimed.
LOCK_APP="$TMP/lock-app"
LOCK_PERSIST="$TMP/lock-persist"
mkdir -p "$LOCK_APP" "$LOCK_PERSIST/catalog"
cp "$ROOT/server-pool.sh" "$LOCK_APP/server-pool.sh"
chmod 0755 "$LOCK_APP/server-pool.sh"

# A normal refresh must publish and then release its own atomic lock.
APP="$LOCK_APP" SULFAT_PERSIST_DIR="$LOCK_PERSIST" sh "$ROOT/www/cgi-bin/server-pool" > "$TMP/empty-pool-response.txt"
[ ! -e "$LOCK_APP/pool-refresh.lock" ]
[ ! -d "$LOCK_APP/pool-refresh.lock.recovery" ]

# A live owner's lock must not be removed or replaced by another request.
printf '%s %s\n' "$$" "live-owner-token" > "$LOCK_APP/pool-refresh.lock"
APP="$LOCK_APP" SULFAT_PERSIST_DIR="$LOCK_PERSIST" sh "$ROOT/www/cgi-bin/server-pool" > "$TMP/live-lock-response.txt"
[ "$(cat "$LOCK_APP/pool-refresh.lock")" = "$$ live-owner-token" ]
rm -f "$LOCK_APP/pool-refresh.lock"

# A dead PID may be reclaimed under the serialized recovery guard.
printf '%s %s\n' "99999999" "stale-owner-token" > "$LOCK_APP/pool-refresh.lock"
APP="$LOCK_APP" SULFAT_PERSIST_DIR="$LOCK_PERSIST" sh "$ROOT/www/cgi-bin/server-pool" > "$TMP/stale-lock-response.txt"
[ ! -e "$LOCK_APP/pool-refresh.lock" ]
[ ! -d "$LOCK_APP/pool-refresh.lock.recovery" ]

# Legacy directory locks and ownerless/ambiguous locks fail closed.
mkdir "$LOCK_APP/pool-refresh.lock"
printf '%s\n' 'invalid-owner' > "$LOCK_APP/pool-refresh.lock/pid"
APP="$LOCK_APP" SULFAT_PERSIST_DIR="$LOCK_PERSIST" sh "$ROOT/www/cgi-bin/server-pool" > "$TMP/legacy-lock-response.txt"
[ -d "$LOCK_APP/pool-refresh.lock" ]
rm -rf "$LOCK_APP/pool-refresh.lock"

echo "Shared pool deduplication, source-safe deletion and 8-hour refresh endpoint passed."
