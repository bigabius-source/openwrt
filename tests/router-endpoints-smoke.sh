#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
T=/tmp/sulfat-router-endpoints-test
rm -rf "$T"; mkdir -p "$T/bin"
cat > "$T/bin/wg" <<'EOF'
#!/bin/sh
[ "$1" = show ] && [ "$2" = wg0 ] && [ "$3" = endpoints ] || exit 2
cat "$WG_FIXTURE"
EOF
cat > "$T/bin/ip" <<'EOF'
#!/bin/sh
case "$*" in
  "-4 route get 198.51.100.2") echo "198.51.100.2 via 192.0.2.1 dev eth0";;
  "-6 route get 2001:db8::2") echo "2001:db8::2 via 2001:db8::1 dev eth1";;
  "-4 route get 203.0.113.9") echo "203.0.113.9 dev wg0";;
  *) echo "unexpected route lookup: $*" >&2; exit 3;;
esac
EOF
chmod 0755 "$T/bin/"*
printf 'peer1\t198.51.100.2:51820\npeer2\t[2001:db8::2]:51820\n' > "$T/good"
got="$(PATH="$T/bin:$PATH" WG_FIXTURE="$T/good" sh "$ROOT/router-endpoints.sh" wg0)"
[ "$got" = '["198.51.100.2/32","2001:db8::2/128"]' ]
printf 'peer0\\t(none)\\npeer1\\t198.51.100.2:51820\\n' > "$T/mixed"
mixed="$(PATH="$T/bin:$PATH" WG_FIXTURE="$T/mixed" sh "$ROOT/router-endpoints.sh" wg0)"
[ "$mixed" = '["198.51.100.2/32"]' ]
printf 'peer1 (none)\n' > "$T/no-endpoint"
if PATH="$T/bin:$PATH" WG_FIXTURE="$T/no-endpoint" sh "$ROOT/router-endpoints.sh" wg0 >/dev/null 2>&1; then echo "accepted peer without endpoint" >&2; exit 1; fi
printf 'peer1 203.0.113.9:51820\n' > "$T/loop"
if PATH="$T/bin:$PATH" WG_FIXTURE="$T/loop" sh "$ROOT/router-endpoints.sh" wg0 >/dev/null 2>&1; then echo "accepted endpoint routed through wg0" >&2; exit 1; fi
printf 'peer1 bad-endpoint\n' > "$T/invalid"
if PATH="$T/bin:$PATH" WG_FIXTURE="$T/invalid" sh "$ROOT/router-endpoints.sh" wg0 >/dev/null 2>&1; then echo "accepted malformed endpoint" >&2; exit 1; fi
rm -rf "$T"
echo "WireGuard IPv4/IPv6 endpoint extraction and fail-closed route checks passed."
