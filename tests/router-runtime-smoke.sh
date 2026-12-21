#!/bin/sh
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
STATE=/tmp/sulfat-router-runtime-test/nft-state
if [ "$1" = list ] && [ "$2" = chain ]; then
  chain="$5"
  echo "table inet fw4 {"
  echo " chain $chain {"
  if [ "$1" = list ] && [ "$2" = chain ]; then cat "$STATE"; fi
  echo " }"
  echo "}"
  exit 0
fi
if [ "$1" = -a ] && [ "$2" = list ] && [ "$3" = chain ]; then
  chain="$6"
  echo "table inet fw4 {"
  echo " chain $chain {"
  cat "$STATE"
  echo " }"
  echo "}"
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
  count="$(wc -l < "$STATE" | tr -d ' ')"
  handle=$((100+count+1))
  printf 'iifname "tun0" accept comment "%s" # handle %s\n' "$comment" "$handle" >> "$STATE"
  exit 0
fi
if [ "$1" = delete ] && [ "$2" = rule ]; then
  chain="$5"
  handle="$7"
  awk -v h="$handle" '$NF != h {print}' "$STATE" > "$STATE.tmp"
  mv "$STATE.tmp" "$STATE"
  exit 0
fi
echo "unexpected nft invocation: $*" >&2
exit 2
EOF
chmod 0755 "$BIN/nft"
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" ensure tun0
[ "$(wc -l < "$APP/nft-state" | tr -d ' ')" = 3 ]
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" ensure tun0
[ "$(wc -l < "$APP/nft-state" | tr -d ' ')" = 3 ]
PATH="$BIN:$PATH" APP="$APP" sh "$ROOT/router-runtime.sh" cleanup tun0
[ ! -s "$APP/nft-state" ]
rm -rf "$APP"
echo "Runtime-only fw4 accept rules are idempotent and removable."
