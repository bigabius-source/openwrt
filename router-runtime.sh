#!/bin/sh
# Runtime-only helpers for Sulfat router mode. Core owns routing and IPv6 state.
APP="${APP:-/tmp/sulfat-router}"
LOG="$APP/router-mode.log"
TUN_SYSFS="${TUN_SYSFS:-/sys/class/net}"

log_router() { printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo router)" "$*" >> "$LOG"; }

prepare_router_path() {
  mkdir -p "$APP/bin"
  if [ -n "${ROUTER_PATH_SOURCE_DIRS:-}" ]; then set -- $ROUTER_PATH_SOURCE_DIRS; else set -- /bin /usr/bin /sbin /usr/sbin; fi
  for dir do
    [ -d "$dir" ] || continue
    for src in "$dir"/*; do
      [ -x "$src" ] && [ ! -d "$src" ] || continue
      name="${src##*/}"
      [ "$name" = fw4 ] && continue
      [ -e "$APP/bin/$name" ] || ln -s "$src" "$APP/bin/$name" 2>/dev/null || true
    done
  done
  rm -f "$APP/bin/fw4"
  [ -x "$APP/bin/ip" ] || { log_router "ip utility is unavailable in isolated PATH"; return 1; }
  [ -x "$APP/bin/modprobe" ] || { log_router "modprobe is unavailable in isolated PATH"; return 1; }
  [ ! -e "$APP/bin/fw4" ] || return 1
}

# Reserve only IPv4 identifiers. Sulfat must never inspect or modify IPv6 policy state.
check_route_collisions() {
  rules="$(ip -4 rule show 2>/dev/null || true)"
  if printf '%s\n' "$rules" | awk -F: '$1+0 >= 9000 && $1+0 <= 9010 {found=1} END {exit !found}'; then
    log_router "IPv4 rule priorities 9000-9010 are already in use"; return 1
  fi
  if printf '%s\n' "$rules" | awk -F: '$1+0 == 32768 && /lookup 2022/ {found=1} END {exit !found}'; then
    log_router "IPv4 fallback rule for table 2022 is already in use"; return 1
  fi
  routes="$(ip -4 route show table 2022 2>/dev/null || true)"
  if [ -n "$routes" ]; then log_router "IPv4 route table 2022 is not empty"; return 1; fi
  return 0
}

detect_tun_interface() {
  found=""
  for entry in "$TUN_SYSFS"/*/tun_flags; do
    [ -r "$entry" ] || continue
    dir="${entry%/tun_flags}"; name="${dir##*/}"
    if [ -n "$found" ]; then
      log_router "multiple TUN interfaces exist; refusing to guess which one belongs to Core"
      return 1
    fi
    found="$name"
  done
  [ -n "$found" ] || return 1
  printf '%s\n' "$found"
}

ensure_fw4_rules() {
  tun="$1"
  nft list chain inet fw4 input >/dev/null 2>&1 || { log_router "fw4 input chain is unavailable"; return 1; }
  nft list chain inet fw4 forward >/dev/null 2>&1 || { log_router "fw4 forward chain is unavailable"; return 1; }
  for spec in "input:iifname" "forward:iifname" "forward:oifname"; do
    chain="${spec%%:*}"; direction="${spec#*:}"
    comment="sulfat-runtime-${chain}-${direction}-${tun}"
    if ! nft -a list chain inet fw4 "$chain" 2>/dev/null | grep -Fq "$comment"; then
      nft insert rule inet fw4 "$chain" "$direction" "$tun" accept comment "$comment" || { log_router "failed to add temporary fw4 rule: $comment"; return 1; }
      log_router "added temporary fw4 rule: $comment"
    fi
  done
}

# Delete only the exact temporary fw4 rules bearing our unique comments.
# Never flush route tables, delete policy rules, or delete Core-owned nftables tables.
cleanup_fw4_rules() {
  tun="$1"; [ -n "$tun" ] || return 0
  for chain in input forward; do
    nft -a list chain inet fw4 "$chain" 2>/dev/null | awk -v prefix="sulfat-runtime-" -v chain="$chain" -v tun="$tun" '
      index($0, "comment \"" prefix chain "-") && index($0, tun "\"") {
        for (i=1; i<=NF; i++) if ($i=="handle") print $(i+1)
      }' | while IFS= read -r handle; do
        case "$handle" in ''|*[!0-9]*) continue;; esac
        nft delete rule inet fw4 "$chain" handle "$handle" >/dev/null 2>&1 || true
      done
  done
  log_router "removed only Sulfat temporary fw4 rules for $tun"
}

core_matches() {
  pid="$1"; [ -r "/proc/$pid/cmdline" ] || return 1
  cmdline="$(tr '\000' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)"
  case "$cmdline" in *"$APP/hiddify-core"*run*"$APP/settings.json"*) ;; *) return 1;; esac
  grep -Eq '"router-mode"[[:space:]]*:[[:space:]]*true' "$APP/settings.json" 2>/dev/null
}

stop_router_core() {
  core_pid="$1"
  if core_matches "$core_pid"; then kill -INT "$core_pid" 2>/dev/null || true; fi
  n=0
  while kill -0 "$core_pid" 2>/dev/null && core_matches "$core_pid" && [ "$n" -lt 15 ]; do sleep 1; n=$((n+1)); done
  if core_matches "$core_pid"; then
    log_router "Core did not stop gracefully; leaving router state and tagged firewall rules for manual recovery"
    return 1
  fi
  return 0
}

router_watch() {
  core_pid="$1"; tun="$2"
  while kill -0 "$core_pid" 2>/dev/null && core_matches "$core_pid"; do
    expected_endpoints="$(cat "$APP/router-endpoints.json" 2>/dev/null || true)"
    current_endpoints="$(APP="$APP" sh "$APP/router-endpoints.sh" wg0 2>/dev/null)" || {
      log_router "WireGuard endpoint set or independent route is no longer valid; stopping Core to protect wg0"
      stop_router_core "$core_pid" || exit 1
      break
    }
    if [ -z "$expected_endpoints" ] || [ "$current_endpoints" != "$expected_endpoints" ]; then
      log_router "WireGuard endpoint set changed; stopping Core to avoid routing wg0 through the TUN"
      stop_router_core "$core_pid" || exit 1
      break
    fi
    if [ ! -r "$TUN_SYSFS/$tun/tun_flags" ]; then
      log_router "Core TUN interface disappeared; stopping router-mode Core"
      stop_router_core "$core_pid" || exit 1
      break
    fi
    retries=0
    while ! ensure_fw4_rules "$tun"; do
      retries=$((retries+1)); [ "$retries" -lt 5 ] || break; sleep 2
    done
    if [ "$retries" -ge 5 ]; then
      log_router "firewall4 did not recover after retries; stopping router-mode Core"
      stop_router_core "$core_pid" || exit 1
      break
    fi
    sleep 2
  done
  APP="$APP" sh "$APP/router-host-state.sh" restore >> "$LOG" 2>&1 || { log_router "router sysctl recovery failed; preserving snapshot and firewall state"; exit 1; }
  cleanup_fw4_rules "$tun"
  rm -f "$APP/router.mode" "$APP/router.tun" "$APP/router-watchdog.pid" "$APP/router-endpoints.json" "$APP/core.pid"
  log_router "router-mode watchdog exited; no IPv4/IPv6 policy cleanup was attempted"
}

case "${1:-}" in
  prepare-path) prepare_router_path ;;
  detect) detect_tun_interface ;;
  ensure) ensure_fw4_rules "$2" ;;
  preflight) check_route_collisions ;;
  cleanup) cleanup_fw4_rules "$2" ;;
  watch) router_watch "$2" "$3" ;;
  *) echo "usage: $0 prepare-path|ensure TUN|cleanup TUN|watch PID TUN" >&2; exit 2 ;;
esac
