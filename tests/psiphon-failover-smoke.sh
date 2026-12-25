#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
sh -n "$ROOT/psiphon-failover.sh"
sh -n "$ROOT/router-supervisor.sh"
sh -n "$ROOT/router-runtime.sh"
grep -Fq 'core_matches "$core_pid" && [ "$n" -lt 8 ]' "$ROOT/router-runtime.sh"
sh -n "$ROOT/www/cgi-bin/router-mode"
grep -Fq 'BAD_LIMIT=3' "$ROOT/psiphon-failover.sh"
grep -Fq 'GOOD_LIMIT=2' "$ROOT/psiphon-failover.sh"
grep -Fq 'COOLDOWN=300' "$ROOT/psiphon-failover.sh"
grep -Fq 'api/urltest' "$ROOT/psiphon-failover.sh"
grep -Fq 'while [ -s /etc/sulfat/router-mode.enabled ] && [ ! -s /etc/sulfat/router-mode.disabled ]; do' "$ROOT/psiphon-failover.sh"
! grep -Fq 'while [ -s "$APP/router.mode" ] && core_alive' "$ROOT/psiphon-failover.sh"
grep -Fq 'router_runtime_healthy()' "$ROOT/psiphon-failover.sh"
grep -Fq 'recover_router_mode()' "$ROOT/psiphon-failover.sh"
grep -Fq 'START_LOCK="$APP/psiphon-failover.start.lock"' "$ROOT/psiphon-failover.sh"
grep -Fq 'mkdir "$START_LOCK"' "$ROOT/psiphon-failover.sh"
grep -Fq 'Stopping duplicate watcher PID $p; PIDFILE owner is $old' "$ROOT/psiphon-failover.sh"
grep -Fq 'Duplicate watcher $$ detected; active watcher is $owner' "$ROOT/psiphon-failover.sh"
grep -Fq '[ "$owner" = "$" ] && rm -f "$PIDFILE"' "$ROOT/psiphon-failover.sh"
grep -Fq "tr '\\000' ' '" "$ROOT/psiphon-failover.sh"
grep -Fq 'simultaneous start requests can both observe an empty PIDFILE' "$ROOT/psiphon-failover.sh"
grep -Fq 'psiphon-recovery.lock' "$ROOT/psiphon-failover.sh"
grep -Fq 'previous router-mode watchdog is still cleaning up' "$ROOT/psiphon-failover.sh"
grep -Fq 'Transparent router runtime recovered successfully' "$ROOT/psiphon-failover.sh"
grep -Fq 'Do not terminate the watcher while it is replacing a failed Core/TUN' "$ROOT/psiphon-failover.sh"
grep -Fq 'PROBE_INTERVAL=15' "$ROOT/psiphon-failover.sh"
grep -Fq 'subscription-pool-probe' "$ROOT/psiphon-failover.sh"
grep -Fq 'Live subscription canary succeeded' "$ROOT/psiphon-failover.sh"
grep -Fq 'Subscription mode confirmed by consecutive live Core URL tests' "$ROOT/psiphon-failover.sh"
grep -Fq 'subscription-probe-unhealthy' "$ROOT/psiphon-failover.sh"
grep -Fq 'SULFAT_FAILOVER_TRANSITION=1 sh "$APP/www/cgi-bin/router-mode"' "$ROOT/psiphon-failover.sh"
grep -Fq 'router-supervisor.sh' "$ROOT/www/cgi-bin/router-mode"
grep -Fq 'router-supervisor.sh' "$ROOT/install.sh"
grep -Fq 'router-supervisor.sh' "$ROOT/update-panel.sh"
grep -Fq 'server-pool.sh' "$ROOT/psiphon-failover.sh"
grep -Fq 'SULFAT_FAILOVER_TRANSITION=1' "$ROOT/psiphon-failover.sh"
grep -Fq 'resolve-mode' "$ROOT/www/cgi-bin/router-mode"
grep -Fq 'confirmed $target mode' "$ROOT/psiphon-failover.sh"
grep -Fq 'psiphon-failover.sh' "$ROOT/www/cgi-bin/router-mode"
grep -Fq 'FAILOVER_MODE' "$ROOT/www/cgi-bin/router-mode"
grep -Fq 'reason=subscription-pool-available' "$ROOT/www/cgi-bin/router-mode"
grep -Fq "selectedMode==='auto'" "$ROOT/www/app.js"
grep -Fq "if((persistent||selectedMode==='auto')&&selectedMode!=='standalone')" "$ROOT/www/app.js"
grep -Fq 'sulfat-psiphon-mode' "$ROOT/www/cgi-bin/router-mode"
grep -Fq 'option value="auto"' "$ROOT/www/index.html"
grep -Fq "psiphonMode==='auto'" "$ROOT/www/app.js"
grep -Fq "d.psiphon_failover==='standalone'" "$ROOT/www/app.js"
# Behavioral regression: a populated pool must not override an explicit standalone target.
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
printf 'mode=standalone\nreason=test\nchanged=1\n' > "$TMP/state"
[ "$(APP="$TMP" STATE="$TMP/state" sh "$ROOT/psiphon-failover.sh" resolve-mode 1 1)" = standalone ]
printf 'mode=subscription\nreason=test\nchanged=1\n' > "$TMP/state"
[ "$(APP="$TMP" STATE="$TMP/state" sh "$ROOT/psiphon-failover.sh" resolve-mode 1 1)" = subscription ]
if APP="$TMP" STATE="$TMP/state" sh "$ROOT/psiphon-failover.sh" resolve-mode 0 1 >/dev/null 2>&1; then
  echo "Subscription target must fail when the pool is unavailable" >&2
  exit 1
fi
[ "$(APP="$TMP" STATE="$TMP/state" sh "$ROOT/psiphon-failover.sh" resolve-mode 1 0)" = subscription ]
[ "$(APP="$TMP" STATE="$TMP/state" sh "$ROOT/psiphon-failover.sh" resolve-mode 0 0)" = standalone ]
! grep -Eq 'uci[[:space:]]+(set|commit).*network|/etc/config/network' "$ROOT/psiphon-failover.sh"
echo "Automatic Psiphon fallback state machine and shared router-mode integration checks passed."
