#!/bin/sh
set -eux
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
APP=/tmp/sulfat-router
rm -rf "$APP"
mkdir -p "$APP/work"
cat > "$APP/hiddify-core" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > /tmp/sulfat-router/core-args.txt
exec sleep 20
EOF
chmod 0755 "$APP/hiddify-core"
EXPECTED='https://example.com/sub?token=abc+/='
PAYLOAD="$(EXPECTED="$EXPECTED" python3 -c 'import base64,os,urllib.parse; print(urllib.parse.urlencode({"subscription":base64.b64encode(os.environ["EXPECTED"].encode()).decode()}))')"
printf '%s' "$PAYLOAD" | CONTENT_LENGTH="${#PAYLOAD}" sh "$ROOT/www/cgi-bin/start" > /tmp/sulfat-start-response.txt
cat /tmp/sulfat-start-response.txt
[ -s "$APP/subscription.txt" ]
grep -q '"ok":true' /tmp/sulfat-start-response.txt
[ "$(cat "$APP/subscription.txt")" = "$EXPECTED" ]
grep -qx -- '-D' "$APP/core-args.txt"
[ "$(sed -n '1p' "$APP/core-args.txt")" = '-D' ]
[ "$(sed -n '2p' "$APP/core-args.txt")" = "$APP/work" ]
[ "$(sed -n '3p' "$APP/core-args.txt")" = 'run' ]
[ "$(sed -n '4p' "$APP/core-args.txt")" = '-c' ]
[ "$(sed -n '5p' "$APP/core-args.txt")" = "$APP/subscription.txt" ]
mkdir -p "$APP/fakebin"
cat > "$APP/fakebin/wget" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > /tmp/sulfat-router/wget-args.txt
case "$*" in
  */api/status*) echo '{"core":{"coreState":"STARTED"},"proxies":{"items":[]}}';;
  *) echo '{"ok":true}';;
esac
EOF
chmod 0755 "$APP/fakebin/wget"
PATH="$APP/fakebin:$PATH" QUERY_STRING=action=status REQUEST_METHOD=GET sh "$ROOT/www/cgi-bin/api" > /tmp/sulfat-api-status.txt
grep -q '"coreState":"STARTED"' /tmp/sulfat-api-status.txt
grep -q '127.0.0.1:18088/api/status' "$APP/wget-args.txt"
BODY='{"groupTag":"select","outboundTag":"Node"}'
printf '%s' "$BODY" | PATH="$APP/fakebin:$PATH" QUERY_STRING=action=select REQUEST_METHOD=POST CONTENT_LENGTH="${#BODY}" sh "$ROOT/www/cgi-bin/api" > /tmp/sulfat-api-select.txt
grep -q '"ok":true' /tmp/sulfat-api-select.txt
grep -q -- '--post-data={"groupTag":"select","outboundTag":"Node"}' "$APP/wget-args.txt"
kill "$(cat "$APP/core.pid")" 2>/dev/null || true
rm -rf "$APP"
echo "CGI subscription decoding, Core launch, and local API bridge verified."
