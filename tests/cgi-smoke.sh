#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
APP=/tmp/sulfat-router
rm -rf "$APP"
mkdir -p "$APP/work" "$APP/fakebin" "$APP/www/cgi-bin"
trap 'if [ -s "$APP/core.pid" ]; then kill -INT "$(cat "$APP/core.pid")" 2>/dev/null || true; fi; if [ -s "$APP/router-watchdog.pid" ]; then kill "$(cat "$APP/router-watchdog.pid")" 2>/dev/null || true; fi; rm -rf "$APP"' EXIT

# A small Core double: parse/build validate inputs; run behaves like a long-lived supervisor.
cat > "$APP/hiddify-core" <<'EOF'
#!/bin/sh
case " $* " in
  *" parse "*) while [ "$#" -gt 0 ]; do if [ "$1" = "-o" ]; then shift; printf '{"outbounds":[{"tag":"sample"}]}\n' > "$1"; fi; shift; done; exit 0;;
  *" build "*) while [ "$#" -gt 0 ]; do if [ "$1" = "-o" ]; then shift; printf '{"route":{"final":"select"}}\n' > "$1"; fi; shift; done; exit 0;;
  *) sleep 120 & child=$!; trap 'kill "$child" 2>/dev/null || true; wait "$child" 2>/dev/null || true; exit 0' INT TERM; wait "$child";;
esac
EOF
chmod 0755 "$APP/hiddify-core"
cp "$ROOT/www/cgi-bin/router-mode" "$APP/www/cgi-bin/router-mode"

# Endpoint helper is switched between unavailable and a stable dual-stack endpoint set.
cat > "$APP/router-endpoints.sh" <<'EOF'
#!/bin/sh
[ -e /tmp/sulfat-test-endpoint-down ] && exit 1
printf '["198.51.100.2/32","2001:db8::2/128"]\n'
EOF
cat > "$APP/router-runtime.sh" <<'EOF'
#!/bin/sh
case "$1" in
  detect) echo tun-test;;
  ensure) exit 0;;
  watch) sleep 120;;
  cleanup) echo cleaned >> "$APP/runtime-test.log";;
  *) exit 2;;
esac
EOF
cat > "$APP/router-host-state.sh" <<'EOF'
#!/bin/sh
case "$1" in
  snapshot) echo snapshot >> "$APP/host-state-test.log"; printf 'mock\n' > "$APP/router-host.before";;
  restore) echo restore >> "$APP/host-state-test.log"; rm -f "$APP/router-host.before";;
  *) exit 2;;
esac
EOF
chmod 0755 "$APP/router-endpoints.sh" "$APP/router-runtime.sh" "$APP/router-host-state.sh"

cat > "$APP/fakebin/wget" <<'EOF'
#!/bin/sh
out=""
url=""
while [ "$#" -gt 0 ]; do
  case "$1" in -qO) shift; out="$1";; http://*|https://*) url="$1";; esac
  shift
done
case "$url" in
  https://example.com/sub*) [ -n "$out" ] || exit 1; printf 'vless://relay-test\n' > "$out";;
  http://127.0.0.1:18088/api/status) [ -n "$out" ] || exit 1; printf '{"core":{"coreState":"STARTED"},"proxies":{"items":[]}}\n' > "$out";;
  *) exit 1;;
esac
EOF
chmod 0755 "$APP/fakebin/wget"

EXPECTED='https://example.com/sub?token=abc+/='
BASE_SETTINGS='{"remote-dns-address":"https://1.1.1.1/dns-query","direct-dns-address":"1.1.1.1","route-rule":{"rules":[]}}'
DUAL_SETTINGS='{"remote-dns-address":"https://1.1.1.1/dns-query","direct-dns-address":"1.1.1.1","router-mode":true,"ipv6-mode":"prefer_ipv4","route-rule":{"rules":[]}}'
make_payload() {
  SUBSCRIPTION="$1" SETTINGS="$2" python3 -c 'import os,urllib.parse; print(urllib.parse.urlencode({"subscription":os.environ["SUBSCRIPTION"],"settings":os.environ["SETTINGS"]}))'
}
post_start() {
  payload="$1"
  printf '%s' "$payload" | PATH="$APP/fakebin:$PATH" REQUEST_METHOD=POST HTTP_HOST=192.168.80.100 HTTP_ORIGIN=http://192.168.80.100 HTTP_X_SULFAT_ACTION=1 CONTENT_LENGTH="$(printf '%s' "$payload" | wc -c | tr -d '[:space:]')" sh "$ROOT/www/cgi-bin/start"
}

# The backend must fail closed if the UI omits transparent dual-stack mode.
response="$(post_start "$(make_payload "$EXPECTED" "$BASE_SETTINGS")")"
case "$response" in *'обязательный прозрачный режим'*) ;; *) echo "missing router-mode was not rejected: $response" >&2; exit 1;; esac
[ ! -e "$APP/core.pid" ]

# A dual-stack launch must fail closed when the independent WireGuard endpoint route is unavailable.
touch /tmp/sulfat-test-endpoint-down
response="$(post_start "$(make_payload "$EXPECTED" "$DUAL_SETTINGS")")"
rm -f /tmp/sulfat-test-endpoint-down
case "$response" in *'endpoint wg0'*|*'WireGuard'*) ;; *) echo "missing WireGuard endpoint was not rejected: $response" >&2; exit 1;; esac
[ ! -e "$APP/core.pid" ]
[ ! -e "$APP/router-host.before" ]

# With a verified endpoint, Core, TUN, firewall helper and watchdog must all start.
response="$(post_start "$(make_payload "$EXPECTED" "$DUAL_SETTINGS")")"
case "$response" in *'"ok":true'*'"router_mode":"dual-stack"'*) ;; *) echo "dual-stack launch failed: $response" >&2; cat "$APP/core.log" 2>/dev/null || true; exit 1;; esac
[ -s "$APP/subscription.txt" ]
[ -s "$APP/subscription-source.txt" ]
[ "$(cat "$APP/subscription-source.txt")" = "$EXPECTED" ]
[ -s "$APP/subscription-parsed.json" ]
[ -s "$APP/config-check.json" ]
[ "$(cat "$APP/router.tun")" = tun-test ]
[ -s "$APP/router.mode" ]
[ -s "$APP/router-watchdog.pid" ]
[ -s "$APP/router-host.before" ]
[ -s "$APP/router-endpoints.json" ]
grep -q '198.51.100.2/32' "$APP/settings.json"
grep -q '2001:db8::2/128' "$APP/settings.json"
grep -q '"route-exclude-address"' "$APP/settings.json"
QUERY_STRING=action=status REQUEST_METHOD=GET sh "$APP/www/cgi-bin/router-mode" > /tmp/sulfat-dual-status.txt
grep -q '"router_mode":true' /tmp/sulfat-dual-status.txt

# A second start must not replace a live transparent-router session.
response="$(post_start "$(make_payload "$EXPECTED" "$DUAL_SETTINGS")")"
case "$response" in *'штатно останови прозрачный режим'*) ;; *) echo "second launch was not blocked safely: $response" >&2; exit 1;; esac

# Stop must stop Core, watchdog and restore the saved host state without touching unrelated services.
printf 'action=1' | PATH="$APP/fakebin:$PATH" REQUEST_METHOD=POST HTTP_HOST=192.168.80.100 HTTP_ORIGIN=http://192.168.80.100 CONTENT_LENGTH=8 sh "$ROOT/www/cgi-bin/stop" > /tmp/sulfat-stop-response.txt
grep -q '"ok":true' /tmp/sulfat-stop-response.txt
grep -q restore "$APP/host-state-test.log"
[ ! -e "$APP/router-host.before" ]
[ ! -e "$APP/router.mode" ]
[ ! -e "$APP/router-endpoints.json" ]
[ ! -e "$APP/core.pid" ]
grep -q 'SIGINT requested' "$APP/stop-api.log"

echo "CGI dual-stack launch, fail-closed WireGuard protection, TUN/watchdog setup, duplicate-start guard, and safe stop verified."
