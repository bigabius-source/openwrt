#!/bin/sh
set -x
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
APP=/tmp/sulfat-router-runtime-test
BIN="$APP/fakebin"
rm -rf "$APP"
mkdir -p "$BIN" "$APP/source"
for name in ip modprobe fw4; do
  printf '%s\n' '#!/bin/sh' 'exit 0' > "$APP/source/$name"
  chmod 0755 "$APP/source/$name"
done
ROUTER_PATH_SOURCE_DIRS="$APP/source" APP="$APP" sh "$ROOT/router-runtime.sh" prepare-path
[ -x "$APP/bin/ip" ]
[ -x "$APP/bin/modprobe" ]
[ ! -e "$APP/bin/fw4" ]
: > "$APP/nft-state"
cat > "$BIN/nft" <<'EOF'
#!/bin/sh
STATE=/tmp/sulfat-router-runtime-test
if [ "$1" = list ] && [ "$2" = table ] && [ "$3" = inet ] && [ "$4" = sing-box ]; then
  [ -s "$STATE/sing-box-table" ] || exit 1
  cat "$STATE/sing-box-table"
  exit 0
fi
if [ "$1" = -a ] && [ "$2" = list ] && [ "$3" = table ] && [ "$4" = inet ] && [ "$5" = sing-box ]; then
  [ -s "$STATE/sing-box-table" ] || exit 1
  cat "$STATE/sing-box-table"
  exit 0
fi
if [ "$1" = list ] && [ "$2" = chain ]; then
  chain="$5"
  echo "table inet fw4 {"
  echo " chain $chain {"
  cat "$STATE/nft-state"
  echo " }"
  echo "}"
  exit 0
fi
if [ "$1" = -a ] && [ "$2" = list ] && [ "$3" = chain ]; then
  chain="$6"
  echo "table inet fw4 {"
  echo " chain $chain {"
  cat "$STATE/nft-state"
  echo " }"
  echo "}"
  exit 0
fi
if [ "$1" = delete ] && [ "$2" = table ]; then
  rm -f "$STATE/sing-box-table"
  printf '%s\n' "$*" >> "$STATE/nft-cleanup.log"
  exit 0
fi
if [ "$1" = insert ] && [ "$2" = rule ]; then
  chain="$5"
  shift 5
  comment=""
  while [ "$#" -gt 0 ]; do
    if [ "$1" = comment ]; then shift; comment="$1"; break; fi
    shift
  done
  case "$chain" in input|forward) ;; *) exit 2;; esac
  count="$(wc -l < "$STATE/nft-state" | tr -d ' ')"
  handle=$((100+count+1))
  printf 'iifname "tun0" accept comment "%s" # handle %s\n' "$comment" "$handle" >> "$STATE/nft-state"
  exit 0
fi
if [ "$1" = delete ] && [ "$2" = rule ]; then
  handle="$7"
  awk -v h="$handle" '$NF != h {print}' "$STATE/nft-state" > "$STATE/nft-state.tmp"
  mv "$STATE/nft-state.tmp" "$STATE/nft-state"
  exit 0
fi
echo "unexpected nft invocation: $*" >&2
exit 2
EOF
chmod 0755 "$BIN/nft"
cat > "$BIN/ip" <<'EOF'
#!/bin/sh
STATE=/tmp/sulfat-router-runtime-test
case "$1 $2 $3" in
  "-4 rule show") cat "$STATE/ip4-rules";;
  "-6 rule show") cat "$STATE/ip6-rules";;
  "-4 route show") cat "$STATE/ip4-routes";;
  "-6 route show") cat "$STATE/ip6-routes";;
  "-4 rule del"|"-6 rule del"|"-4 route del"|"-6 route del")
    printf '%s\n' "$*" >> "$STATE/ip-cleanup.log"
    ;;
  *) echo "unexpected ip invocation: $*" >&2; exit 2;;
esac
EOF
chmod 0755 "$BIN/ip"
: > "$APP/ip4-rules"
: > "$APP/ip6-rules"
: > "$APP/ip4-routes"
: > "$APP/ip6-routes"
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" preflight
printf '9001: from all lookup main\n' > "$APP/ip4-rules"
if PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" preflight; then
  echo "preflight accepted an occupied sing-tun rule priority" >&2
  exit 1
fi
printf '9001: from all lookup 2022\n' > "$APP/ip4-rules"
printf 'default dev tun0 scope link\n' > "$APP/ip4-routes"
printf 'table inet sing-box {\n chain prerouting {\n  counter packets 3 bytes 192 accept # handle 7\n }\n}\n' > "$APP/sing-box-table"
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" snapshot 1234 tun0
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" ensure tun0
[ "$(wc -l < "$APP/nft-state" | tr -d ' ')" = 3 ]
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" ensure tun0
[ "$(wc -l < "$APP/nft-state" | tr -d ' ')" = 3 ]
printf 'foreign accept comment "external" # handle 999\n' >> "$APP/nft-state"
printf '%s\n' tun0 > "$APP/router.tun"
printf ' chain input { accept comment "external" }\n' >> "$APP/sing-box-table"
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" cleanup tun0
[ "$(wc -l < "$APP/nft-state" | tr -d ' ')" = 1 ]
[ -s "$APP/sing-box-table" ]
[ -d "$APP/router-network-owned" ]
grep -q 'changed since ownership snapshot; preserving it' "$APP/router-mode.log"
grep -q -- '-4 rule del priority 9001' "$APP/ip-cleanup.log"
grep -q -- '-4 route del table 2022 default dev tun0 scope link' "$APP/ip-cleanup.log"

# Simulate installer shutdown: Core has already removed all recorded network objects.
: > "$APP/ip4-rules"
: > "$APP/ip6-rules"
: > "$APP/ip4-routes"
: > "$APP/ip6-routes"
rm -f "$APP/sing-box-table"
: > "$APP/nft-state"
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" cleanup tun0
[ ! -e "$APP/router-network-owned" ]
grep -q 'all previously-owned IPv4 policy rules are already absent' "$APP/router-mode.log"
grep -q 'all previously-owned IPv6 routes are already absent' "$APP/router-mode.log"
rm -rf "$APP"
echo "Ownership snapshots preserve modified foreign state and remove only unchanged recorded objects."
