#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/status.json" <<'JSON'
{"proxies":{"items":[{"tag":"select","items":[{"tag":"manual-healthy","urlTestDelay":143},{"tag":"manual-dead","urlTestDelay":65000}]},{"tag":"lowest","selected":"backup-fast"}]}}
JSON
healthy="$(sh "$ROOT/connection-watch.sh" inspect "$TMP/status.json" manual-healthy)"
dead="$(sh "$ROOT/connection-watch.sh" inspect "$TMP/status.json" manual-dead)"
missing="$(sh "$ROOT/connection-watch.sh" inspect "$TMP/status.json" removed-server)"
cat > "$TMP/no-selector.json" <<'JSON'
{"proxies":{"items":[{"tag":"lowest","selected":"backup-fast"}]}}
JSON
unknown="$(sh "$ROOT/connection-watch.sh" inspect "$TMP/no-selector.json" manual-healthy)"
backup="$(sh "$ROOT/connection-watch.sh" inspect-lowest "$TMP/status.json")"
[ "$healthy" = 143 ]
[ "$dead" = 65000 ]
[ "$missing" = -1 ]
[ "$unknown" = -2 ]
[ "$backup" = backup-fast ]
grep -Fq 'STATE="/etc/sulfat/connection-failover.state"' "$ROOT/connection-watch.sh"
grep -Fq 'preserve' "$ROOT/connection-watch.sh"
grep -Fq 'force' "$ROOT/connection-watch.sh"
grep -Fq 'api_select lowest' "$ROOT/connection-watch.sh"
grep -Fq 'api_select "$OUTBOUND"' "$ROOT/connection-watch.sh"
grep -Fq 'api/urltest' "$ROOT/connection-watch.sh"
grep -Fq 'connection-watch.sh" start "$newpid"' "$ROOT/www/cgi-bin/start"
grep -Fq 'connection-watch.sh" start "$newpid"' "$ROOT/www/cgi-bin/router-mode"
grep -Fq 'connection-watch.sh" stop' "$ROOT/www/cgi-bin/stop"
echo "Manual health detection, unavailable-server classification and failover hooks verified."
