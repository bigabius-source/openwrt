#!/bin/sh
# Automatic subscription <-> standalone Psiphon failover for transparent router mode.
set -u
trap '' HUP
APP="${APP:-/tmp/sulfat-router}"
STATE="${STATE:-/etc/sulfat/psiphon-failover.state}"
PIDFILE="$APP/psiphon-failover.pid"
LOG="$APP/psiphon-failover.log"
API="http://127.0.0.1:18088"
INTERVAL=60
RECOVERY_INTERVAL=300
PROBE_INTERVAL=15
BAD_LIMIT=3
GOOD_LIMIT=2
COOLDOWN=300
RECOVERY_LOCK="$APP/psiphon-recovery.lock"

log(){ printf '[%s] %s\n' "$(date)" "$*" >> "$LOG"; }
read_setting(){
  [ -s "$APP/settings.json" ] || return 1
  jq -r '."sulfat-psiphon-mode" // "off"' "$APP/settings.json" 2>/dev/null
}
read_mode(){ sed -n 's/^mode=//p' "$STATE" 2>/dev/null | head -n 1; }
read_time(){ sed -n 's/^changed=//p' "$STATE" 2>/dev/null | head -n 1; }
read_reason(){ sed -n 's/^reason=//p' "$STATE" 2>/dev/null | head -n 1; }
write_state(){
  mode="$1"; reason="$2"; tmp="$STATE.tmp.$$"
  mkdir -p /etc/sulfat
  {
    printf 'mode=%s\n' "$mode"
    printf 'reason=%s\n' "$reason"
    printf 'changed=%s\n' "$(date +%s)"
  } > "$tmp" && chmod 0600 "$tmp" && mv "$tmp" "$STATE"
}
core_alive(){
  p="$(cat "$APP/core.pid" 2>/dev/null || true)"
  case "$p" in ''|*[!0-9]*) return 1;; esac
  kill -0 "$p" 2>/dev/null && [ -r "/proc/$p/cmdline" ] &&
    tr '\000' ' ' < "/proc/$p/cmdline" | grep -Fq "$APP/hiddify-core"
}
pool_buildable(){
  SULFAT_PERSIST_DIR="${SULFAT_PERSIST_DIR:-/etc/sulfat/subscriptions}" sh "$APP/server-pool.sh" >> "$LOG" 2>&1 || return 1
  jq -e '((.outbounds // [])|length)>0 or ((.endpoints // [])|length)>0' "$APP/server-pool.json" >/dev/null 2>&1 || return 1
  "$APP/hiddify-core" build -c "$APP/server-pool.json" -d "$APP/settings.json" -o "$APP/psiphon-recovery-check.json" >> "$LOG" 2>&1 || return 1
  [ -s "$APP/psiphon-recovery-check.json" ]
}
healthy_subscription_servers(){
  wget -qO "$APP/psiphon-failover-urltest.tmp" -T 60 --header='Content-Type: application/json' --post-data='{"tag":"select"}' "$API/api/urltest" 2>/dev/null || return 2
  grep -q '"error"' "$APP/psiphon-failover-urltest.tmp" && { rm -f "$APP/psiphon-failover-urltest.tmp"; return 2; }
  rm -f "$APP/psiphon-failover-urltest.tmp"
  sleep 8
  wget -qO "$APP/psiphon-failover-status.tmp" -T 10 "$API/api/status" 2>/dev/null || return 2
  [ -s "$APP/psiphon-failover-status.tmp" ] || return 2
  count="$(jq -r '[.proxies.items[]? | select((.tag // .Tag)=="select") | .items[]? | (.urlTestDelay // .url_test_delay // -1) | select(type=="number" and .>0 and .<65000)] | length' "$APP/psiphon-failover-status.tmp" 2>/dev/null || echo 0)"
  rm -f "$APP/psiphon-failover-status.tmp"
  case "$count" in ''|*[!0-9]*) count=0;; esac
  [ "$count" -gt 0 ]
}
transition(){
  target="$1"; reason="$2"
  previous="$(read_mode)"
  [ -n "$previous" ] || previous=subscription
  [ "$previous" != "$target" ] || return 0
  write_state "$target" "$reason" || return 1
  log "Switching router mode from $previous to $target ($reason)"
  # Reuse the one existing transparent TUN path. No UCI, LAN, firewall config,
  # or routing-policy files are edited; router-mode owns temporary runtime rules.
  QUERY_STRING=action=disable REQUEST_METHOD=POST SULFAT_INTERNAL_ACTION=1 SULFAT_FAILOVER_TRANSITION=1 sh "$APP/www/cgi-bin/router-mode" >> "$LOG" 2>&1 || { write_state "$previous" transition-disable-failed; return 1; }
  if ! QUERY_STRING=action=enable REQUEST_METHOD=POST CONTENT_LENGTH=8 SULFAT_INTERNAL_ACTION=1 SULFAT_FAILOVER_TRANSITION=1 sh "$APP/www/cgi-bin/router-mode" >> "$LOG" 2>&1 <<'ACTION'
action=1
ACTION
  then
    log "Could not start target mode $target; restoring $previous"
  fi
  status="$(QUERY_STRING=action=status sh "$APP/www/cgi-bin/router-mode" 2>/dev/null || true)"
  if printf '%s\n' "$status" | grep -q '"router_mode":true' &&
     printf '%s\n' "$status" | grep -Fq "\"psiphon_failover\":\"$target\""; then
    log "Router mode restarted successfully in confirmed $target mode"
    return 0
  fi
  log "Target mode $target was not confirmed by router-mode status: $status"
  write_state "$previous" transition-start-failed
  QUERY_STRING=action=enable REQUEST_METHOD=POST CONTENT_LENGTH=8 SULFAT_INTERNAL_ACTION=1 SULFAT_FAILOVER_TRANSITION=1 sh "$APP/www/cgi-bin/router-mode" >> "$LOG" 2>&1 <<'ACTION'
action=1
ACTION
  status="$(QUERY_STRING=action=status sh "$APP/www/cgi-bin/router-mode" 2>/dev/null || true)"
  if printf '%s\n' "$status" | grep -q '"router_mode":true' &&
     printf '%s\n' "$status" | grep -Fq "\"psiphon_failover\":\"$previous\""; then
    log "Previous $previous mode restored and confirmed after failed transition"
  else
    log "CRITICAL: failed to start target $target and failed to restore $previous"
  fi
  return 1
}
resolve_mode(){
  pool_available="$1"; internal_transition="$2"
  case "$pool_available" in 0|1) ;; *) return 2;; esac
  case "$internal_transition" in 0|1) ;; *) return 2;; esac
  if [ "$internal_transition" = 1 ]; then
    current="$(read_mode)"
    case "$current" in
      standalone) printf 'standalone\n'; return 0;;
      subscription)
        [ "$pool_available" = 1 ] || return 1
        printf 'subscription\n'
        return 0
        ;;
      *) return 1;;
    esac
  fi
  if [ "$pool_available" = 1 ]; then
    printf 'subscription\n'
  else
    printf 'standalone\n'
  fi
}
stop_watch(){
  # Do not terminate the watcher while it is replacing a failed Core/TUN
  # generation. A manual disable waits for the recovery transaction to finish.
  while [ -d "$RECOVERY_LOCK" ]; do
    owner="$(cat "$RECOVERY_LOCK/pid" 2>/dev/null || true)"
    case "$owner" in ''|*[!0-9]*) owner="";; esac
    if [ -z "$owner" ] || ! kill -0 "$owner" 2>/dev/null; then
      rm -rf "$RECOVERY_LOCK"
      break
    fi
    sleep 1
  done
  old="$(cat "$PIDFILE" 2>/dev/null || true)"
  case "$old" in ''|*[!0-9]*) old="";; esac
  if [ -n "$old" ] && [ "$old" != "$$" ] && [ -r "/proc/$old/cmdline" ]; then
    cmd="$(tr '\000' ' ' < "/proc/$old/cmdline" 2>/dev/null || true)"
    case "$cmd" in *"$APP/psiphon-failover.sh watch"*) kill "$old" 2>/dev/null || true;; esac
  fi
  rm -f "$PIDFILE"
}
router_runtime_healthy(){
  status="$(QUERY_STRING=action=status sh "$APP/www/cgi-bin/router-mode" 2>/dev/null || true)"
  printf '%s\n' "$status" | grep -q '"router_mode":true' || return 1
  tun="$(cat "$APP/router.tun" 2>/dev/null || true)"
  [ -n "$tun" ] && [ -r "/sys/class/net/$tun/tun_flags" ]
}
recover_router_mode(){
  [ -s /etc/sulfat/router-mode.enabled ] && [ ! -s /etc/sulfat/router-mode.disabled ] || return 1
  if ! mkdir "$RECOVERY_LOCK" 2>/dev/null; then
    owner="$(cat "$RECOVERY_LOCK/pid" 2>/dev/null || true)"
    case "$owner" in ''|*[!0-9]*) owner="";; esac
    if [ -n "$owner" ] && kill -0 "$owner" 2>/dev/null; then return 1; fi
    rm -rf "$RECOVERY_LOCK"
    mkdir "$RECOVERY_LOCK" 2>/dev/null || return 1
  fi
  printf '%s\n' "$$" > "$RECOVERY_LOCK/pid"
  chmod 0700 "$RECOVERY_LOCK" 2>/dev/null || true
  chmod 0600 "$RECOVERY_LOCK/pid" 2>/dev/null || true

  # Wait for the per-Core watchdog to finish ownership-safe cleanup. Starting
  # a replacement before that cleanup ends could race the old network snapshot.
  n=0
  while [ "$n" -lt 45 ]; do
    wp="$(cat "$APP/router-watchdog.pid" 2>/dev/null || true)"
    case "$wp" in ''|*[!0-9]*) wp="";; esac
    if [ -n "$wp" ] && kill -0 "$wp" 2>/dev/null && [ -r "/proc/$wp/cmdline" ] &&
       tr '\000' ' ' < "/proc/$wp/cmdline" | grep -Fq "$APP/router-runtime.sh watch"; then
      sleep 1
      n=$((n+1))
      continue
    fi
    break
  done
  if [ "$n" -ge 45 ]; then
    log "Recovery deferred: previous router-mode watchdog is still cleaning up"
    rm -rf "$RECOVERY_LOCK"
    return 1
  fi
  if [ "$(read_setting)" != auto ] || [ ! -s /etc/sulfat/router-mode.enabled ] || [ -s /etc/sulfat/router-mode.disabled ]; then
    rm -rf "$RECOVERY_LOCK"
    return 1
  fi
  if router_runtime_healthy; then
    rm -rf "$RECOVERY_LOCK"
    return 0
  fi

  # Preserve the selected failover target across a Core restart. A merely
  # buildable pool is only a reason to run a live canary, never proof of health.
  current_mode="$(read_mode)"
  if [ "$current_mode" != standalone ]; then
    if pool_buildable; then
      write_state subscription subscription-pool-probe
    else
      write_state standalone no-subscription-servers
    fi
  fi

  log "Transparent router runtime is down; attempting serialized Core/TUN recovery"
  QUERY_STRING=action=enable REQUEST_METHOD=POST CONTENT_LENGTH=8 SULFAT_INTERNAL_ACTION=1 SULFAT_FAILOVER_TRANSITION=1 SULFAT_RECOVERY_RESTART=1 sh "$APP/www/cgi-bin/router-mode" >> "$LOG" 2>&1 <<'ACTION'
action=1
ACTION
  if router_runtime_healthy; then
    log "Transparent router runtime recovered successfully"
    rm -rf "$RECOVERY_LOCK"
    return 0
  fi
  log "Transparent router recovery attempt did not produce a healthy Core/TUN; will retry"
  rm -rf "$RECOVERY_LOCK"
  return 1
}
watch_loop(){
  # A watcher must own PIDFILE before entering the recovery loop. This also
  # makes pre-fix duplicate processes self-retire if they are restarted.
  owner=""
  n=0
  while [ "$n" -lt 10 ]; do
    owner="$(cat "$PIDFILE" 2>/dev/null || true)"
    case "$owner" in ''|*[!0-9]*) owner="";; esac
    if [ "$owner" = "$$" ]; then break; fi
    if [ -n "$owner" ] && kill -0 "$owner" 2>/dev/null &&
       [ -r "/proc/$owner/cmdline" ] &&
       tr '\000' ' ' < "/proc/$owner/cmdline" | grep -Fq "$APP/psiphon-failover.sh watch"; then
      log "Duplicate watcher $$ detected; active watcher is $owner"
      return 0
    fi
    sleep 1
    n=$((n+1))
  done
  if [ "$owner" != "$$" ]; then
    log "Watcher $$ did not acquire PIDFILE; exiting without changing it"
    return 1
  fi
  bad=0; good=0; next_check=0
  # Stay alive independently of an individual Core process. The per-Core
  # watchdog intentionally stops a Core whose TUN disappears; recover it here.
  while [ -s /etc/sulfat/router-mode.enabled ] && [ ! -s /etc/sulfat/router-mode.disabled ]; do
    [ "$(read_setting)" = auto ] || { log "Automatic Psiphon mode disabled; watcher exits"; break; }
    if ! router_runtime_healthy; then
      recover_router_mode || true
      bad=0; good=0; next_check=0
      sleep 5
      continue
    fi

    now="$(date +%s)"
    changed="$(read_time)"; case "$changed" in ''|*[!0-9]*) changed=0;; esac
    mode="$(read_mode)"; [ "$mode" = standalone ] || mode=subscription
    reason="$(read_reason)"
    if [ "$now" -ge "$next_check" ]; then
      if [ "$mode" = subscription ]; then
        if healthy_subscription_servers; then
          bad=0
          case "$reason" in
            subscription-pool-probe|subscription-pool-returned)
              good=$((good+1))
              log "Live subscription canary succeeded ($good/$GOOD_LIMIT)"
              if [ "$good" -ge "$GOOD_LIMIT" ]; then
                write_state subscription subscription-recovered
                good=0
                log "Subscription mode confirmed by consecutive live Core URL tests"
              fi
              ;;
            *) good=0 ;;
          esac
        else
          good=0
          bad=$((bad+1))
          log "No healthy subscription server (check $bad/$BAD_LIMIT)"
          case "$reason" in
            subscription-pool-probe|subscription-pool-returned)
              if [ "$bad" -ge 2 ]; then
                log "Subscription canary failed live reachability checks; returning to standalone Psiphon"
                transition standalone subscription-probe-unhealthy || true
                bad=0; good=0; next_check=$((now+RECOVERY_INTERVAL))
              fi
              ;;
            *)
              if [ "$bad" -ge "$BAD_LIMIT" ] && [ $((now-changed)) -ge "$COOLDOWN" ]; then
                transition standalone all-subscription-servers-unavailable || true
                bad=0; good=0; next_check=$((now+RECOVERY_INTERVAL))
              fi
              ;;
          esac
        fi
      else
        if pool_buildable; then
          good=$((good+1))
          log "Subscription pool build check succeeded ($good/$GOOD_LIMIT); live canary still required"
          if [ "$good" -ge "$GOOD_LIMIT" ] && [ $((now-changed)) -ge "$COOLDOWN" ]; then
            if transition subscription subscription-pool-probe; then
              bad=0; good=0; next_check=$((now+PROBE_INTERVAL))
            else
              good=0; next_check=$((now+RECOVERY_INTERVAL))
            fi
          fi
        else
          good=0
          log "Subscription pool is still empty or invalid; staying on standalone Psiphon"
        fi
      fi

      mode_after="$(read_mode)"
      reason_after="$(read_reason)"
      if [ "$mode_after" = standalone ]; then
        [ "$next_check" -gt "$now" ] || next_check=$((now+RECOVERY_INTERVAL))
      elif [ "$reason_after" = subscription-pool-probe ] || [ "$reason_after" = subscription-pool-returned ]; then
        [ "$next_check" -gt "$now" ] || next_check=$((now+PROBE_INTERVAL))
      else
        [ "$next_check" -gt "$now" ] || next_check=$((now+INTERVAL))
      fi
    fi
    sleep 5
  done
  owner="$(cat "$PIDFILE" 2>/dev/null || true)"
  [ "$owner" = "$$" ] && rm -f "$PIDFILE"
  log "Automatic Psiphon failover/recovery watcher stopped"
}
start_watch(){
  [ "$(read_setting)" = auto ] || return 0
  # Serialize all launch paths (router-mode and router-supervisor). Without
  # this lock, simultaneous start requests can both observe an empty PIDFILE
  # and leave two independent recovery loops running.
  START_LOCK="$APP/psiphon-failover.start.lock"
  if ! mkdir "$START_LOCK" 2>/dev/null; then
    owner="$(cat "$START_LOCK/pid" 2>/dev/null || true)"
    case "$owner" in ''|*[!0-9]*) owner="";; esac
    if [ -n "$owner" ] && kill -0 "$owner" 2>/dev/null; then return 0; fi
    # A previous launcher may have been killed between mkdir and writing pid.
    sleep 1
    owner="$(cat "$START_LOCK/pid" 2>/dev/null || true)"
    case "$owner" in ''|*[!0-9]*) owner="";; esac
    if [ -n "$owner" ] && kill -0 "$owner" 2>/dev/null; then return 0; fi
    rmdir "$START_LOCK" 2>/dev/null || return 0
    mkdir "$START_LOCK" 2>/dev/null || return 0
  fi
  printf '%s\n' "$$" > "$START_LOCK/pid"
  chmod 0700 "$START_LOCK" 2>/dev/null || true
  chmod 0600 "$START_LOCK/pid" 2>/dev/null || true

  old="$(cat "$PIDFILE" 2>/dev/null || true)"
  case "$old" in ''|*[!0-9]*) old="";; esac
  if [ -n "$old" ] && kill -0 "$old" 2>/dev/null && [ -r "/proc/$old/cmdline" ] &&
     tr '\000' ' ' < "/proc/$old/cmdline" | grep -Fq "$APP/psiphon-failover.sh watch"; then
    # Keep the PIDFILE owner and retire only additional, exact-command matches.
    for proc in /proc/[0-9]*; do
      p="${proc#/proc/}"
      [ "$p" = "$old" ] && continue
      [ -r "$proc/cmdline" ] || continue
      cmd="$(tr '\000' ' ' < "$proc/cmdline" 2>/dev/null || true)"
      case "$cmd" in
        *"$APP/psiphon-failover.sh watch"*)
          log "Stopping duplicate watcher PID $p; PIDFILE owner is $old"
          kill "$p" 2>/dev/null || true
          ;;
      esac
    done
    rm -rf "$START_LOCK"
    return 0
  fi
  rm -f "$PIDFILE"
  sh "$APP/psiphon-failover.sh" watch </dev/null >> "$LOG" 2>&1 &
  watcher=$!
  printf '%s\n' "$watcher" > "$PIDFILE"
  chmod 0600 "$PIDFILE"
  rm -rf "$START_LOCK"
}
case "${1:-}" in
  start) start_watch;;
  watch) watch_loop;;
  resolve-mode) resolve_mode "${2:-}" "${3:-0}";;
  stop) stop_watch;;
  inspect) printf 'mode=%s\nreason=%s\nchanged=%s\n' "$(read_mode)" "$(sed -n 's/^reason=//p' "$STATE" 2>/dev/null | head -n 1)" "$(read_time)";;
  *) echo "usage: $0 start|watch|stop|inspect" >&2; exit 2;;
esac
