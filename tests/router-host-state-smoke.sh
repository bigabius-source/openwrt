#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
T=/tmp/sulfat-router-host-state-test
SYS="$T/proc/sys"
APP="$T/app"
rm -rf "$T"
mkdir -p "$SYS/net/ipv4" "$SYS/net/ipv6/conf/all" "$SYS/net/ipv6/conf/eth0" "$SYS/net/ipv6/conf/lo" "$APP"
printf '0\n' > "$SYS/net/ipv4/ip_forward"
printf '0\n' > "$SYS/net/ipv6/conf/all/forwarding"
printf '1\n' > "$SYS/net/ipv6/conf/eth0/accept_ra"
printf '0\n' > "$SYS/net/ipv6/conf/lo/accept_ra"
APP="$APP" PROC_SYS_ROOT="$SYS" sh "$ROOT/router-host-state.sh" snapshot
if APP="$APP" PROC_SYS_ROOT="$SYS" sh "$ROOT/router-host-state.sh" snapshot >/dev/null 2>&1; then echo "overwrote an existing sysctl snapshot" >&2; exit 1; fi
# Simulate exactly the changes Hiddify Core router mode makes.
printf '1\n' > "$SYS/net/ipv4/ip_forward"
printf '1\n' > "$SYS/net/ipv6/conf/all/forwarding"
printf '2\n' > "$SYS/net/ipv6/conf/eth0/accept_ra"
APP="$APP" PROC_SYS_ROOT="$SYS" sh "$ROOT/router-host-state.sh" restore
[ "$(cat "$SYS/net/ipv4/ip_forward")" = 0 ]
[ "$(cat "$SYS/net/ipv6/conf/all/forwarding")" = 0 ]
[ "$(cat "$SYS/net/ipv6/conf/eth0/accept_ra")" = 1 ]
[ "$(cat "$SYS/net/ipv6/conf/lo/accept_ra")" = 0 ]
[ ! -e "$APP/router-host.before" ]
# Do not overwrite a value that no longer matches Core's changed value.
APP="$APP" PROC_SYS_ROOT="$SYS" sh "$ROOT/router-host-state.sh" snapshot
printf '0\n' > "$SYS/net/ipv4/ip_forward"
printf '0\n' > "$SYS/net/ipv6/conf/eth0/accept_ra"
APP="$APP" PROC_SYS_ROOT="$SYS" sh "$ROOT/router-host-state.sh" restore
[ "$(cat "$SYS/net/ipv4/ip_forward")" = 0 ]
[ "$(cat "$SYS/net/ipv6/conf/eth0/accept_ra")" = 0 ]
rm -rf "$T"
echo "Router-mode sysctl snapshot restores only Core-owned changes and preserves unrelated updates."
