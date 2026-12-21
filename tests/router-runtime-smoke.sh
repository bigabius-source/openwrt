#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
APP=/tmp/sulfat-router-runtime-test
BIN="$APP/fakebin"
rm -rf "$APP"; mkdir -p "$BIN" "$APP/source"
for name in ip modprobe fw4; do printf '%s\n' '#!/bin/sh' 'exit 0' > "$APP/source/$name"; chmod 0755 "$APP/source/$name"; done
ROUTER_PATH_SOURCE_DIRS="$APP/source" APP="$APP" sh "$ROOT/router-runtime.sh" prepare-path
[ -x "$APP/bin/ip" ] && [ -x "$APP/bin/modprobe" ] && [ ! -e "$APP/bin/fw4" ]
: > "$APP/nft-state"; : > "$APP/nft-cleanup.log"; : > "$APP/ip-log"
cat > "$BIN/nft" <<'EOF'
#!/bin/sh
STATE=/tmp/sulfat-router-runtime-test/nft-state
if [ "$1" = list ] && [ "$2" = chain ]; then echo "table inet fw4 {"; echo " chain $5 {"; cat "$STATE"; echo " }"; echo "}"; exit 0; fi
if [ "$1" = -a ] && [ "$2" = list ] && [ "$3" = chain ]; then echo "table inet fw4 {"; echo " chain $6 {"; cat "$STATE"; echo " }"; echo "}"; exit 0; fi
if [ "$1" = insert ] && [ "$2" = rule ]; then
  chain="$5"; shift 5; comment=""
  while [ "$#" -gt 0 ]; do if [ "$1" = comment ]; then shift; comment="$1"; break; fi; shift; done
  count="$(wc -l < "$STATE" | tr -d ' ')"; handle=$((100+count+1))
  printf 'iifname "tun0" accept comment "%s" # handle %s\n' "$comment" "$handle" >> "$STATE"; exit 0
fi
if [ "$1" = delete ] && [ "$2" = rule ]; then
  chain="$5"; handle="$7"; awk -v h="$handle" '$NF != h {print}' "$STATE" > "$STATE.tmp"; mv "$STATE.tmp" "$STATE"; printf '%s\n' "$*" >> /tmp/sulfat-router-runtime-test/nft-cleanup.log; exit 0
fi
if [ "$1" = delete ] && [ "$2" = table ]; then echo "UNSAFE_TABLE_DELETE $*" >> /tmp/sulfat-router-runtime-test/nft-cleanup.log; exit 0; fi
echo "unexpected nft invocation: $*" >&2; exit 2
EOF
chmod 0755 "$BIN/nft"
cat > "$BIN/ip" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> /tmp/sulfat-router-runtime-test/ip-log
case "$1 $2 $3" in
  "-4 rule show") cat /tmp/sulfat-router-runtime-test/ip4-rules;;
  "-4 route show") cat /tmp/sulfat-router-runtime-test/ip4-routes;;
  *) echo "unexpected ip invocation (IPv6 is forbidden): $*" >&2; exit 9;;
esac
EOF
chmod 0755 "$BIN/ip"
mkdir -p "$APP/sysfs/tun0"
: > "$APP/sysfs/tun0/tun_flags"
[ "$(APP="$APP" TUN_SYSFS="$APP/sysfs" sh "$ROOT/router-runtime.sh" detect)" = tun0 ]
mkdir -p "$APP/sysfs/tun1"
: > "$APP/sysfs/tun1/tun_flags"
if APP="$APP" TUN_SYSFS="$APP/sysfs" sh "$ROOT/router-runtime.sh" detect >/dev/null 2>&1; then echo "detect guessed among multiple TUN interfaces" >&2; exit 1; fi
rm -rf "$APP/sysfs"
: > "$APP/ip4-rules"; : > "$APP/ip4-routes"
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" preflight
printf '9001: from all lookup main\n' > "$APP/ip4-rules"
if PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" preflight; then echo "preflight accepted occupied IPv4 priority" >&2; exit 1; fi
: > "$APP/ip4-rules"
printf 'default dev eth9\n' > "$APP/ip4-routes"
if PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" preflight; then echo "preflight accepted non-empty IPv4 table" >&2; exit 1; fi
: > "$APP/ip4-routes"
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" ensure tun0
[ "$(wc -l < "$APP/nft-state" | tr -d ' ')" = 3 ]
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" ensure tun0
[ "$(wc -l < "$APP/nft-state" | tr -d ' ')" = 3 ]
# A foreign route/rule/table appearing after preflight must never be deleted by cleanup.
printf '9001: from all lookup main\n' > "$APP/ip4-rules"
printf 'default dev eth9\n' > "$APP/ip4-routes"
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" cleanup tun0
[ ! -s "$APP/nft-state" ]
! grep -q 'UNSAFE_TABLE_DELETE' "$APP/nft-cleanup.log"
[ ! -s "$APP/ip-log" ] || ! grep -Eq 'rule del|route flush|-[6]' "$APP/ip-log"
grep -q '9001: from all lookup main' "$APP/ip4-rules"
grep -q 'default dev eth9' "$APP/ip4-routes"
grep -q 'delete rule inet fw4' "$APP/nft-cleanup.log"
rm -rf "$APP"
echo "IPv4 preflight is isolated; cleanup removes only tagged Sulfat fw4 rules and never touches IPv6 or route state."
