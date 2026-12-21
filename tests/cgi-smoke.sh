#!/bin/sh
set -eux
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
APP=/tmp/sulfat-router
rm -rf "$APP"
mkdir -p "$APP/work"
cat > "$APP/hiddify-core" <<'EOF'
#!/bin/sh
case " $* " in
  *" parse "*)
    printf '%s\n' "$@" > /tmp/sulfat-router/parse-args.txt
    parse_input="$2"
    cat "$parse_input" > /tmp/sulfat-router/parse-input-snapshot.txt
    while [ "$#" -gt 0 ]; do
      if [ "$1" = "-o" ]; then shift; printf '{"outbounds":[{"tag":"sample"}]}\n' > "$1"; fi
      shift
    done
    exit 0
    ;;
  *" build "*)
    printf '%s\n' "$@" > /tmp/sulfat-router/build-args.txt
    settings_file=""
    output_file=""
    while [ "$#" -gt 0 ]; do
      if [ "$1" = "-d" ]; then shift; settings_file="$1"; fi
      if [ "$1" = "-o" ]; then shift; output_file="$1"; fi
      shift
    done
    if [ -n "$settings_file" ] && grep -q 'INVALID' "$settings_file"; then exit 2; fi
    printf '{"route":{"final":"select"}}\n' > "$output_file"
    exit 0
    ;;
  *)
    printf '%s\n' "$@" > /tmp/sulfat-router/run-args.txt
    settings_file=""
    while [ "$#" -gt 0 ]; do
      if [ "$1" = "-d" ]; then shift; settings_file="$1"; fi
      shift
    done
    if [ -n "$settings_file" ] && grep -q 'FAIL_RUN' "$settings_file"; then exit 3; fi
    sleep 20 &
    child=$!
    trap 'kill "$child" 2>/dev/null || true; wait "$child" 2>/dev/null || true; exit 0' TERM INT
    wait "$child"
    ;;
esac
EOF
chmod 0755 "$APP/hiddify-core"
mkdir -p "$APP/fakebin" "$APP/www/cgi-bin"
cp "$ROOT/www/cgi-bin/router-mode" "$APP/www/cgi-bin/router-mode"
cat > "$APP/fakebin/wget" <<'EOF'
#!/bin/sh
args="$*"
out=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -qO) shift; out="$1" ;;
  esac
  shift
done
[ -n "$out" ] || exit 1
case "$args" in
  */api/status*)
    grep -q 'FAIL_RUN' /tmp/sulfat-router/settings.json && exit 1
    # Simulate a slow but healthy Core: readiness appears only after 13 failed polls.
    attempts="$(cat /tmp/sulfat-router/readiness-attempts 2>/dev/null || echo 0)"
    attempts=$((attempts+1))
    printf '%s\\n' "$attempts" > /tmp/sulfat-router/readiness-attempts
    [ "$attempts" -le 13 ] && exit 1
    printf '{"core":{"coreState":"STARTED"},"proxies":{"items":[]}}\\n' > "$out"
    ;;
  *)
    printf 'vless://relay-test\\n' > "$out"
    ;;
esac
EOF
chmod 0755 "$APP/fakebin/wget"
EXPECTED='https://example.com/sub?token=abc+/='
SETTINGS='{"remote-dns-address":"https://1.1.1.1/dns-query","direct-dns-address":"1.1.1.1","route-rule":{"rules":[{"list_order":10,"enabled":true,"name":"RU Direct","outbound":"direct","rule_set":["https://raw.githubusercontent.com/hiddify/hiddify-geo/rule-set/country/geosite-ru.srs","https://raw.githubusercontent.com/hiddify/hiddify-geo/rule-set/country/geoip-ru.srs"]}]}}'
PAYLOAD="$(EXPECTED="$EXPECTED" SETTINGS="$SETTINGS" python3 -c 'import base64,os,urllib.parse; print(urllib.parse.urlencode({"subscription":os.environ["EXPECTED"],"settings":os.environ["SETTINGS"]}))')"
printf '%s' "$PAYLOAD" | PATH="$APP/fakebin:$PATH" REQUEST_METHOD=POST HTTP_HOST=192.168.80.100 HTTP_ORIGIN=http://192.168.80.100 HTTP_X_SULFAT_ACTION=1 CONTENT_LENGTH="$(printf '%s' "$PAYLOAD" | wc -c | tr -d '[:space:]')" sh "$ROOT/www/cgi-bin/start" > /tmp/sulfat-start-response.txt
cat /tmp/sulfat-start-response.txt
[ -s "$APP/subscription.txt" ]
[ -s "$APP/settings.json" ]
[ -s "$APP/subscription-source.txt" ]
[ "$(cat "$APP/subscription-source.txt")" = "$EXPECTED" ]
[ -s "$APP/subscription-parsed.json" ]
grep -q 'parse' "$APP/parse-args.txt"
grep -q 'subscription-content.candidate.txt' "$APP/parse-args.txt"
grep -q 'vless://relay-test' "$APP/parse-input-snapshot.txt"
[ ! -e "$APP/subscription-content.candidate.txt" ]
grep -q 'subscription-parsed.json' "$APP/build-args.txt"
grep -q '"ok":true' /tmp/sulfat-start-response.txt
[ "$(cat "$APP/readiness-attempts")" -ge 14 ]
grep -q 'Core readiness attempts:' "$APP/core.log"
[ "$(cat "$APP/subscription.txt")" = "$EXPECTED" ]
[ "$(cat "$APP/settings.json")" = "$SETTINGS" ]
OLD_PID="$(cat "$APP/core.pid")"
OLD_SETTINGS="$(cat "$APP/settings.json")"
OLD_SOURCE="$(cat "$APP/subscription-source.txt")"
INVALID='INVALID'
BAD_PAYLOAD="$(INVALID="$INVALID" EXPECTED="$EXPECTED" python3 -c 'import base64,os,urllib.parse; print(urllib.parse.urlencode({"subscription":os.environ["EXPECTED"],"settings":os.environ["INVALID"]}))')"
printf '%s' "$BAD_PAYLOAD" | REQUEST_METHOD=POST HTTP_HOST=192.168.80.100 HTTP_ORIGIN=http://192.168.80.100 HTTP_X_SULFAT_ACTION=1 CONTENT_LENGTH="$(printf '%s' "$BAD_PAYLOAD" | wc -c | tr -d '[:space:]')" sh "$ROOT/www/cgi-bin/start" > /tmp/sulfat-invalid-response.txt
grep -q '"error"' /tmp/sulfat-invalid-response.txt
[ "$(cat "$APP/core.pid")" = "$OLD_PID" ]
[ "$(cat "$APP/settings.json")" = "$OLD_SETTINGS" ]
[ "$(cat "$APP/subscription-source.txt")" = "$OLD_SOURCE" ]
sh "$ROOT/www/cgi-bin/subscription-info" | sed '1,3d' > /tmp/sulfat-subscription-info.json
EXPECTED="$EXPECTED" python3 - <<'PY'
import base64,json,os
value=json.load(open("/tmp/sulfat-subscription-info.json"))["subscription"]
assert value.strip()=="https://example.com/sub?token=abc+/="
PY
FAIL_SETTINGS='{"remote-dns-address":"https://1.1.1.1/dns-query","direct-dns-address":"1.1.1.1","route-rule":{"rules":[{"list_order":1,"enabled":true,"name":"FAIL_RUN","outbound":"direct","domain_suffixes":["test.local"]}]}}'
FAIL_PAYLOAD="$(FAIL_SETTINGS="$FAIL_SETTINGS" EXPECTED="$EXPECTED" python3 -c 'import base64,os,urllib.parse; print(urllib.parse.urlencode({"subscription":os.environ["EXPECTED"],"settings":os.environ["FAIL_SETTINGS"]}))')"
printf '%s' "$FAIL_PAYLOAD" | PATH="$APP/fakebin:$PATH" REQUEST_METHOD=POST HTTP_HOST=192.168.80.100 HTTP_ORIGIN=http://192.168.80.100 HTTP_X_SULFAT_ACTION=1 CONTENT_LENGTH="$(printf '%s' "$FAIL_PAYLOAD" | wc -c | tr -d '[:space:]')" sh "$ROOT/www/cgi-bin/start" > /tmp/sulfat-run-failure-response.txt
grep -q 'Предыдущее подключение восстановлено' /tmp/sulfat-run-failure-response.txt
[ "$(cat "$APP/settings.json")" = "$OLD_SETTINGS" ]
[ "$(cat "$APP/subscription-source.txt")" = "$OLD_SOURCE" ]
RESTORED_PID="$(cat "$APP/core.pid")"
[ "$RESTORED_PID" != "$OLD_PID" ]
kill -0 "$RESTORED_PID"
grep -qx -- '-D' "$APP/run-args.txt"
[ "$(sed -n '1p' "$APP/run-args.txt")" = '-D' ]
[ "$(sed -n '2p' "$APP/run-args.txt")" = "$APP/work" ]
[ "$(sed -n '3p' "$APP/run-args.txt")" = 'run' ]
[ "$(sed -n '4p' "$APP/run-args.txt")" = '-c' ]
[ "$(sed -n '5p' "$APP/run-args.txt")" = 'http://127.0.0.1:18089/cgi-bin/subscription' ]
[ "$(sed -n '6p' "$APP/run-args.txt")" = '-d' ]
[ "$(sed -n '7p' "$APP/run-args.txt")" = "$APP/settings.json" ]
grep -q '127.0.0.1:17078' "$APP/run-args.txt"
mkdir -p "$APP/fakebin"
cat > "$APP/fakebin/wget" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > /tmp/sulfat-router/wget-args.txt
case "$*" in
  *https://example.com/sub*)
    out="$(sed -n '2p' /tmp/sulfat-router/wget-args.txt)"
    printf 'vless://relay-test\\n' > "$out"
    ;;
  */api/status*) echo '{"core":{"coreState":"STARTED"},"proxies":{"items":[]}}';;
  *) echo '{"ok":true}';;
esac
EOF
chmod 0755 "$APP/fakebin/wget"
PATH="$APP/fakebin:$PATH" QUERY_STRING=action=status REQUEST_METHOD=GET sh "$ROOT/www/cgi-bin/api" > /tmp/sulfat-api-status.txt
grep -q '"coreState":"STARTED"' /tmp/sulfat-api-status.txt
grep -q '127.0.0.1:18088/api/status' "$APP/wget-args.txt"
PATH="$APP/fakebin:$PATH" sh "$ROOT/www/cgi-bin/subscription" > /tmp/sulfat-relay-response.txt
grep -q 'Profile-Update-Interval: 8' /tmp/sulfat-relay-response.txt
grep -q 'vless://relay-test' /tmp/sulfat-relay-response.txt
BODY='{"groupTag":"select","outboundTag":"Node"}'
printf '%s' "$BODY" | PATH="$APP/fakebin:$PATH" QUERY_STRING=action=select REQUEST_METHOD=POST HTTP_HOST=192.168.80.100 HTTP_ORIGIN=http://192.168.80.100 HTTP_X_SULFAT_ACTION=1 CONTENT_LENGTH="$(printf '%s' "$BODY" | wc -c | tr -d '[:space:]')" sh "$ROOT/www/cgi-bin/api" > /tmp/sulfat-api-select.txt
grep -q '"ok":true' /tmp/sulfat-api-select.txt
grep -q -- '--post-data={"groupTag":"select","outboundTag":"Node"}' "$APP/wget-args.txt"
# A dual-stack request must fail closed when WireGuard endpoint discovery is unavailable.
NO_ENDPOINT_PID="$(cat "$APP/core.pid")"
NO_ENDPOINT_SETTINGS='{"remote-dns-address":"https://1.1.1.1/dns-query","direct-dns-address":"1.1.1.1","router-mode":true,"ipv6-mode":"prefer_ipv4","route-rule":{"rules":[]}}'
NO_ENDPOINT_PAYLOAD="$(NO_ENDPOINT_SETTINGS="$NO_ENDPOINT_SETTINGS" EXPECTED="$EXPECTED" python3 -c 'import os,urllib.parse; print(urllib.parse.urlencode({"subscription":os.environ["EXPECTED"],"settings":os.environ["NO_ENDPOINT_SETTINGS"]}))')"
printf '%s' "$NO_ENDPOINT_PAYLOAD" | PATH="$APP/fakebin:$PATH" REQUEST_METHOD=POST HTTP_HOST=192.168.80.100 HTTP_ORIGIN=http://192.168.80.100 HTTP_X_SULFAT_ACTION=1 CONTENT_LENGTH="$(printf '%s' "$NO_ENDPOINT_PAYLOAD" | wc -c | tr -d '[:space:]')" sh "$ROOT/www/cgi-bin/start" > /tmp/sulfat-no-endpoint-response.txt
grep -q 'WireGuard' /tmp/sulfat-no-endpoint-response.txt
[ "$(cat "$APP/core.pid")" = "$NO_ENDPOINT_PID" ]
# Exercise the guarded dual-stack launch path with mocked endpoint and TUN helpers.
cat > "$APP/router-endpoints.sh" <<'EOF'
#!/bin/sh
echo '["198.51.100.2/32","2001:db8::2/128"]'
EOF
cat > "$APP/router-runtime.sh" <<'EOF'
#!/bin/sh
case "$1" in
  detect) echo tun-test;;
  ensure) exit 0;;
  watch) sleep 30;;
  cleanup) exit 0;;
  *) exit 2;;
esac
EOF
chmod 0755 "$APP/router-endpoints.sh" "$APP/router-runtime.sh"
cat > "$APP/router-host-state.sh" <<'EOF'
#!/bin/sh
case "$1" in
  snapshot) echo snapshot >> "$APP/host-state.log"; printf 'mock\\n' > "$APP/router-host.before";;
  restore) echo restore >> "$APP/host-state.log"; rm -f "$APP/router-host.before";;
  *) exit 2;;
esac
EOF
chmod 0755 "$APP/router-host-state.sh"

cat > "$APP/fakebin/wget" <<'EOF'
#!/bin/sh
args="$*"
printf 'args=%s\\n' "$args" >> /tmp/sulfat-router/fake-wget.log
case "$args" in
  *api/status*) echo api-status >> /tmp/sulfat-router/fake-wget.log; printf '{"core":{"coreState":"STARTED"},"proxies":{"items":[]}}\\n' > /tmp/sulfat-router/core-api-check.tmp;;
  *https://example.com/sub*) echo subscription >> /tmp/sulfat-router/fake-wget.log; printf 'vless://relay-test\\n' > /tmp/sulfat-router/subscription-content.candidate.txt;;
  *) echo other >> /tmp/sulfat-router/fake-wget.log;;
esac
EOF
chmod 0755 "$APP/fakebin/wget"
DUAL_SETTINGS='{"remote-dns-address":"https://1.1.1.1/dns-query","direct-dns-address":"1.1.1.1","router-mode":true,"ipv6-mode":"prefer_ipv4","route-rule":{"rules":[]}}'
DUAL_PAYLOAD="$(DUAL_SETTINGS="$DUAL_SETTINGS" EXPECTED="$EXPECTED" python3 -c 'import os,urllib.parse; print(urllib.parse.urlencode({"subscription":os.environ["EXPECTED"],"settings":os.environ["DUAL_SETTINGS"]}))')"
printf '%s' "$DUAL_PAYLOAD" | PATH="$APP/fakebin:$PATH" REQUEST_METHOD=POST HTTP_HOST=192.168.80.100 HTTP_ORIGIN=http://192.168.80.100 HTTP_X_SULFAT_ACTION=1 CONTENT_LENGTH="$(printf '%s' "$DUAL_PAYLOAD" | wc -c | tr -d '[:space:]')" sh "$ROOT/www/cgi-bin/start" > /tmp/sulfat-dual-response.txt
cat /tmp/sulfat-dual-response.txt
cat "$APP/fake-wget.log" 2>/dev/null || true
grep -q '"router_mode":"dual-stack"' /tmp/sulfat-dual-response.txt
grep -q '"route-exclude-address"' "$APP/settings.json"
grep -q '198.51.100.2/32' "$APP/settings.json"
grep -q '2001:db8::2/128' "$APP/settings.json"
[ "$(cat "$APP/router.tun")" = tun-test ]
[ -s "$APP/router-watchdog.pid" ]
[ -s "$APP/router-host.before" ]
[ -s "$APP/router.mode" ]
[ -s "$APP/router-endpoints.json" ]
QUERY_STRING=action=status REQUEST_METHOD=GET sh "$ROOT/www/cgi-bin/router-mode" > /tmp/sulfat-dual-status.txt
grep -q '"router_mode":true' /tmp/sulfat-dual-status.txt
# Stop must signal the managed run supervisor and clear its PID without calling grpcweb /api/stop.
printf 'action=1' | PATH="$APP/fakebin:$PATH" REQUEST_METHOD=POST HTTP_HOST=192.168.80.100 HTTP_ORIGIN=http://192.168.80.100 CONTENT_LENGTH=8 sh "$ROOT/www/cgi-bin/stop" > /tmp/sulfat-stop-response.txt
grep -q '"ok":true' /tmp/sulfat-stop-response.txt
cat "$APP/host-state.log"
cat "$APP/router-disable.log" 2>/dev/null || true
grep -q restore "$APP/host-state.log"
[ ! -e "$APP/router-host.before" ]
[ ! -e "$APP/router-endpoints.json" ]
[ ! -e "$APP/core.pid" ]
grep -q "SIGINT requested" "$APP/stop-api.log"
sh "$ROOT/www/cgi-bin/router-check" | sed '1,3d' > /tmp/sulfat-router-check.json
python3 - <<'PY'
import json
d=json.load(open("/tmp/sulfat-router-check.json"))
assert set(("nftables","iproute2","iptables","ip6tables","root","tun_device","nfnetlink_queue_loaded","hiddify_core","router_mode_enabled","rollback_ready")) <= set(d)
assert d["router_mode_enabled"] is False and d["rollback_ready"] is False
assert d["ipv4_only_router_ready"] is False
PY
rm -rf "$APP"
echo "CGI subscription parsing, settings validation, rollback protection, Core launch, and local API bridge verified."
