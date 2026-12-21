#!/bin/sh
# Runtime-only helpers for Hiddify Core router mode.
APP="${APP:-/tmp/sulfat-router}"
LOG="$APP/router-mode.log"

log_router() { printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo router)" "$*" >> "$LOG"; }

prepare_router_path() {
  mkdir -p "$APP/bin"
  if [ -n "${ROUTER_PATH_SOURCE_DIRS:-}" ]; then
    set -- $ROUTER_PATH_SOURCE_DIRS
  else
    set -- /bin /usr/bin /sbin /usr/sbin
  fi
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


check_route_collisions() {
  for family in 4 6; do
    rules="$(ip -"$family" rule show 2>/dev/null || true)"
    if printf '%s\n' "$rules" | awk -F: '$1+0 >= 9000 && $1+0 <= 9010 {found=1} END {exit !found}'; then
      log_router "ip -$family rule priorities 9000-9010 are already in use"
      return 1
    fi
    if printf '%s\n' "$rules" | awk -F: '$1+0 == 32768 && /lookup 2022/ {found=1} END {exit !found}'; then
      log_router "ip -$family fallback rule for table 2022 is already in use"
      return 1
    fi
    routes="$(ip -"$family" route show table 2022 2>/dev/null || true)"
    if [ -n "$routes" ]; then
      log_router "ip -$family route table 2022 is not empty"
      return 1
    fi
  done
  return 0
}

cleanup_core_network() {
  # Hiddify Core v6.1.1 pins sing-tun defaults: route table 2022,
  # rule priorities 9000-9010, and auto-redirect fallback priority 32768.
  nft delete table inet sing-box >/dev/null 2>&1 || true
  for family in 4 6; do
    for priority in 9000 9001 9002 9003 9004 9005 9006 9007 9008 9009 9010; do
      ip -"$family" rule del priority "$priority" >/dev/null 2>&1 || true
    done
    ip -"$family" rule del priority 32768 table 2022 >/dev/null 2>&1 || true
    ip -"$family" route flush table 2022 >/dev/null 2>&1 || true
  done
  log_router "removed residual Core nftables and policy-routing state"
}

detect_tun_interface() {
  for entry in /sys/class/net/*/tun_flags; do
    [ -r "$entry" ] || continue
    dir="${entry%/tun_flags}"
    printf '%s\n' "${dir##*/}"
    return 0
  done
  return 1
}

ensure_fw4_rules() {
  tun="$1"
  nft list chain inet fw4 input >/dev/null 2>&1 || { log_router "fw4 input chain is unavailable"; return 1; }
  nft list chain inet fw4 forward >/dev/null 2>&1 || { log_router "fw4 forward chain is unavailable"; return 1; }
  for spec in "input:iifname" "forward:iifname" "forward:oifname"; do
    chain="${spec%%:*}"
    direction="${spec#*:}"
    comment="sulfat-runtime-${chain}-${direction}-${tun}"
    if ! nft -a list chain inet fw4 "$chain" 2>/dev/null | grep -Fq "$comment"; then
      nft insert rule inet fw4 "$chain" "$direction" "$tun" accept comment "$comment" || {
        log_router "failed to add temporary fw4 rule: $comment"
        return 1
      }
      log_router "added temporary fw4 rule: $comment"
    fi
  done
}

cleanup_fw4_rules() {
  tun="$1"
  [ -n "$tun" ] || return 0
  for chain in input forward; do
    nft -a list chain inet fw4 "$chain" 2>/dev/null | awk -v prefix="sulfat-runtime-" -v chain="$chain" -v tun="$tun" '
      index($0, "comment \"" prefix chain "-") && index($0, tun "\"") {
        for (i=1; i<=NF; i++) if ($i=="handle") print $(i+1)
      }' | while IFS= read -r handle; do
        case "$handle" in ''|*[!0-9]*) continue;; esac
        nft delete rule inet fw4 "$chain" handle "$handle" >/dev/null 2>&1 || true
      done
  done
  log_router "removed temporary fw4 rules for $tun"
}

core_matches() {
  pid="$1"
  [ -r "/proc/$pid/cmdline" ] || return 1
  tr '\000' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -Fq "$APP/hiddify-core" && tr '\000' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -Fq -- "--router"
}

router_watch() {
  core_pid="$1"
  tun="$2"
  while kill -0 "$core_pid" 2>/dev/null && core_matches "$core_pid"; do
    if [ ! -r "/sys/class/net/$tun/tun_flags" ]; then
      log_router "Core TUN interface disappeared; stopping router-mode Core"
      if core_matches "$core_pid"; then kill "$core_pid" 2>/dev/null || true; fi
      break
    fi
    retries=0
    while ! ensure_fw4_rules "$tun"; do
      retries=$((retries+1))
      [ "$retries" -lt 5 ] || break
      sleep 2
    done
    if [ "$retries" -ge 5 ]; then
      log_router "firewall4 did not recover after retries; stopping router-mode Core"
      if core_matches "$core_pid"; then kill "$core_pid" 2>/dev/null || true; fi
      n=0
      while kill -0 "$core_pid" 2>/dev/null && [ "$n" -lt 8 ]; do sleep 1; n=$((n+1)); done
      break
    fi
    sleep 2
  done
  cleanup_fw4_rules "$tun"
  cleanup_core_network
  rm -f "$APP/router.mode" "$APP/router.tun" "$APP/router-watchdog.pid" "$APP/core.pid"
  log_router "router-mode watchdog exited"
}

case "${1:-}" in
  prepare-path) prepare_router_path ;;
  ensure) ensure_fw4_rules "$2" ;;
  preflight) check_route_collisions ;;
  cleanup) cleanup_fw4_rules "$2"; cleanup_core_network ;;
  watch) router_watch "$2" "$3" ;;
  *) echo "usage: $0 prepare-path|ensure TUN|cleanup TUN|watch PID TUN" >&2; exit 2 ;;
esac
