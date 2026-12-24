#!/bin/sh
# Protect manual server selection with automatic lowest-latency failover.
set -u
trap '' HUP
APP="${APP:-/tmp/sulfat-router}"
POLICY="/etc/sulfat/connection-policy"
STATE="/etc/sulfat/connection-failover.state"
PIDFILE="$APP/connection-watch.pid"
LOG="$APP/connection-watch.log"
API="http://127.0.0.1:18088"

escape_json() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g; s/\r//g; s/\n/ /g'; }
read_policy() {
  MODE=auto; OUTBOUND=""; INTERVAL=5m
  if [ -s "$POLICY" ]; then
    MODE="$(sed -n 's/^mode=//p' "$POLICY" | head -n 1)"
    OUTBOUND="$(sed -n 's/^outbound=//p' "$POLICY" | head -n 1)"
    INTERVAL="$(sed -n 's/^interval=//p' "$POLICY" | head -n 1)"
  fi
  case "$MODE" in auto|manual|round_robin) ;; *) MODE=auto;; esac
  case "$INTERVAL" in 1m|3m|5m|10m|15m) ;; *) INTERVAL=5m;; esac
}
core_matches() {
  p="$1"
  [ -r "/proc/$p/cmdline" ] || return 1
  cmd="$(tr '\000' ' ' < "/proc/$p/cmdline" 2>/dev/null)"
  case "$cmd" in *"$APP/hiddify-core"*" run "*|*"$APP/hiddify-core"*" srun "*) return 0;; *) return 1;; esac
}
api_select() {
  target="$1"
  target_json="$(escape_json "$target")"
  body="$(printf '{"groupTag":"select","outboundTag":"%s"}' "$target_json")"
  wget -qO "$APP/connection-watch-select.tmp" -T 8 --header='Content-Type: application/json' --post-data="$body" "$API/api/select" 2>/dev/null || return 1
  if grep -q '"error"' "$APP/connection-watch-select.tmp"; then rm -f "$APP/connection-watch-select.tmp"; return 1; fi
  rm -f "$APP/connection-watch-select.tmp"
  return 0
}
api_select_retry() {
  target="$1"; attempt=0
  while [ "$attempt" -lt 10 ]; do
    api_select "$target" && return 0
    attempt=$((attempt+1))
    sleep 2
  done
  return 1
}
stop_watch() {
  old="$(cat "$PIDFILE" 2>/dev/null || true)"
  case "$old" in ''|*[!0-9]*) old="";; esac
  if [ -n "$old" ] && [ -r "/proc/$old/cmdline" ]; then
    cmd="$(tr '\000' ' ' < "/proc/$old/cmdline" 2>/dev/null)"
    case "$cmd" in *"$APP/connection-watch.sh"*" watch "*)
      kill "$old" 2>/dev/null || true
      n=0
      while kill -0 "$old" 2>/dev/null && [ "$n" -lt 3 ]; do sleep 1; n=$((n+1)); done
      if kill -0 "$old" 2>/dev/null; then kill -9 "$old" 2>/dev/null || true; fi
      ;;
    esac
  fi
  rm -f "$PIDFILE"
}
write_state() {
  active="$1"; active_outbound="$2"; delay="$3"; reason="$4"
  tmp="$STATE.tmp.$$"
  {
    printf 'active=%s\n' "$active"
    printf 'active_outbound=%s\n' "$active_outbound"
    printf 'manual_outbound=%s\n' "$OUTBOUND"
    printf 'manual_delay=%s\n' "$delay"
    printf 'reason=%s\n' "$reason"
    printf 'updated=%s\n' "$(date +%s)"
  } > "$tmp" && mv "$tmp" "$STATE"
  chmod 0600 "$STATE" 2>/dev/null || true
}
read_manual_delay() {
  status_file="$1"
  tag="$2"
  jq -r --arg tag "$tag" '
    ([.proxies.items[]? | select((.tag // .Tag) == "select") | .items[]? | select((.tag // .Tag) == $tag) | (.urlTestDelay // .url_test_delay // -1)] | first) //
    (if any(.proxies.items[]?; (.tag // .Tag) == "select") then -1 else -2 end)
  ' "$status_file" 2>/dev/null
}
lowest_selected() {
  status_file="$1"
  jq -r '([.proxies.items[]? | select((.tag // .Tag) == "lowest") | (.selected // .Selected // .now // empty)] | first) // "lowest"' "$status_file" 2>/dev/null
}
probe_manual() {
  wget -qO "$APP/connection-watch-probe.tmp" -T 60 --header='Content-Type: application/json' --post-data='{"tag":"select"}' "$API/api/urltest" 2>/dev/null || return 2
  if grep -q '"error"' "$APP/connection-watch-probe.tmp"; then rm -f "$APP/connection-watch-probe.tmp"; return 2; fi
  rm -f "$APP/connection-watch-probe.tmp"
  sleep 6
  wget -qO "$APP/connection-watch-status.tmp" -T 8 "$API/api/status" 2>/dev/null || return 2
  [ -s "$APP/connection-watch-status.tmp" ] || return 2
  delay="$(read_manual_delay "$APP/connection-watch-status.tmp" "$OUTBOUND")"
  case "$delay" in ''|*[!0-9-]*) return 2;; esac
  printf '%s\n' "$delay"
  return 0
}
watch_loop() {
  core_pid="$1"
  active=manual; bad_count=0; good_count=0; next_probe=0
  previous_active="$(sed -n 's/^active=//p' "$STATE" 2>/dev/null | head -n 1)"
  previous_manual="$(sed -n 's/^manual_outbound=//p' "$STATE" 2>/dev/null | head -n 1)"
  if [ "$previous_active" = lowest ] && [ "$previous_manual" = "$OUTBOUND" ]; then active=lowest; fi
  while kill -0 "$core_pid" 2>/dev/null && core_matches "$core_pid"; do
    read_policy
    [ "$MODE" = manual ] && [ -n "$OUTBOUND" ] || break
    now="$(date +%s)"
    if [ "$now" -ge "$next_probe" ]; then
      delay="$(probe_manual 2>/dev/null)" || delay=unknown
      case "$delay" in
        ''|unknown|-2) : ;;
        *)
          if [ "$delay" -gt 0 ] && [ "$delay" -lt 65000 ]; then
            bad_count=0
            good_count=$((good_count+1))
          else
            good_count=0
            bad_count=$((bad_count+1))
          fi
          if [ "$active" = manual ] && [ "$bad_count" -ge 2 ]; then
            if api_select lowest; then
              active=lowest
              best="$(lowest_selected "$APP/connection-watch-status.tmp")"
              write_state lowest "$best" "$delay" "manual-unavailable"
              printf '[%s] Manual server %s unavailable (delay=%s); switched selector to lowest.\n' "$(date)" "$OUTBOUND" "$delay" >> "$LOG"
            fi
          elif [ "$active" = lowest ] && [ "$good_count" -ge 2 ]; then
            if api_select "$OUTBOUND"; then
              active=manual
              write_state manual "$OUTBOUND" "$delay" "manual-recovered"
              printf '[%s] Manual server %s recovered; returned from lowest to manual.\n' "$(date)" "$OUTBOUND" >> "$LOG"
            fi
          fi
          if [ "$active" = lowest ]; then
            best="$(lowest_selected "$APP/connection-watch-status.tmp")"
            write_state lowest "$best" "$delay" "manual-unavailable"
          else
            write_state manual "$OUTBOUND" "$delay" "manual-healthy"
          fi
          ;;
      esac
      rm -f "$APP/connection-watch-status.tmp"
      next_probe=$((now+60))
    fi
    sleep 10
  done
  printf '[%s] Connection failover watcher stopped.\n' "$(date)" >> "$LOG"
}
start_watch() {
  core_pid="$1"
  preserve="${2:-preserve}"
  read_policy
  stop_watch
  if [ "$MODE" = auto ]; then
    api_select_retry lowest || return 1
    rm -f "$STATE"
    return 0
  elif [ "$MODE" = round_robin ]; then
    api_select_retry balance || return 1
    rm -f "$STATE"
    return 0
  fi
  [ -n "$OUTBOUND" ] || return 1
  previous_active="$(sed -n 's/^active=//p' "$STATE" 2>/dev/null | head -n 1)"
  previous_manual="$(sed -n 's/^manual_outbound=//p' "$STATE" 2>/dev/null | head -n 1)"
  if [ "$preserve" != force ] && [ "$previous_active" = lowest ] && [ "$previous_manual" = "$OUTBOUND" ]; then
    api_select_retry lowest || return 1
    wget -qO "$APP/connection-watch-status.tmp" -T 8 "$API/api/status" 2>/dev/null || true
    best="lowest"
    [ ! -s "$APP/connection-watch-status.tmp" ] || best="$(lowest_selected "$APP/connection-watch-status.tmp")"
    rm -f "$APP/connection-watch-status.tmp"
    write_state lowest "$best" "unknown" "manual-unavailable"
  else
    api_select_retry "$OUTBOUND" || return 1
    write_state manual "$OUTBOUND" "unknown" "checking-manual"
  fi
  sh "$APP/connection-watch.sh" watch "$core_pid" </dev/null >> "$LOG" 2>&1 &
  echo $! > "$PIDFILE"
  chmod 0600 "$PIDFILE"
  [ -s "$PIDFILE" ]
}
case "${1:-}" in
  inspect) read_manual_delay "$2" "$3" ;;
  inspect-lowest) lowest_selected "$2" ;;
  start) start_watch "${2:-}" "${3:-preserve}" ;;
  watch) watch_loop "${2:-}" ;;
  stop) stop_watch ;;
  *) echo "usage: $0 start PID [force|preserve]|watch PID|stop|inspect STATUS.json TAG|inspect-lowest STATUS.json" >&2; exit 2 ;;
esac
