#!/bin/sh
# Snapshot and recover only sysctls that Hiddify Core router-mode may change.
set -eu
APP="${APP:-/tmp/sulfat-router}"
PROC_SYS_ROOT="${PROC_SYS_ROOT:-/proc/sys}"
STATE="$APP/router-host.before"
umask 077
snapshot() {
  [ ! -e "$STATE" ] || { echo "router host snapshot already exists" >&2; exit 1; }
  mkdir -p "$APP"
  tmp="$STATE.tmp"
  : > "$tmp"
  for path in "$PROC_SYS_ROOT/net/ipv4/ip_forward" "$PROC_SYS_ROOT/net/ipv6/conf/all/forwarding" "$PROC_SYS_ROOT"/net/ipv6/conf/*/accept_ra; do
    [ -r "$path" ] || continue
    value="$(cat "$path" 2>/dev/null || true)"
    case "$value" in 0|1|2) printf '%s|%s\n' "$path" "$value" >> "$tmp";; *) rm -f "$tmp"; echo "unsupported sysctl value; refusing snapshot" >&2; exit 1;; esac
  done
  [ -s "$tmp" ] || { rm -f "$tmp"; echo "router sysctls are unavailable" >&2; exit 1; }
  mv "$tmp" "$STATE"
}
restore() {
  [ -s "$STATE" ] || exit 0
  # Restore forwarding first, matching Core's own restore order.
  failed=0
  while IFS='|' read -r path old; do
    case "$path" in
      "$PROC_SYS_ROOT/net/ipv4/ip_forward"|"$PROC_SYS_ROOT/net/ipv6/conf/all/forwarding")
        [ -e "$path" ] || continue
        [ -r "$path" ] || { failed=1; continue; }
        current="$(cat "$path" 2>/dev/null || true)"
        if [ "$old" != 1 ] && [ "$current" = 1 ]; then printf '%s' "$old" > "$path" 2>/dev/null || failed=1; fi
        ;;
    esac
  done < "$STATE"
  while IFS='|' read -r path old; do
    case "$path" in
      "$PROC_SYS_ROOT/net/ipv6/conf/"*/accept_ra)
        [ -e "$path" ] || continue
        [ -r "$path" ] || { failed=1; continue; }
        current="$(cat "$path" 2>/dev/null || true)"
        if [ "$old" = 1 ] && [ "$current" = 2 ]; then printf '1' > "$path" 2>/dev/null || failed=1; fi
        ;;
    esac
  done < "$STATE"
  if [ "$failed" -eq 0 ]; then
    rm -f "$STATE"
  else
    echo "one or more router sysctls could not be restored; snapshot retained" >&2
    return 1
  fi
}
case "${1:-}" in
  snapshot) snapshot ;;
  restore) restore ;;
  *) echo "Usage: $0 snapshot|restore" >&2; exit 2 ;;
esac
