#!/bin/sh
# Independent recovery supervisor for transparent router mode.
set -u
APP="${APP:-/tmp/sulfat-router}"
PIDFILE="$APP/router-supervisor.pid"
LOG="$APP/router-supervisor.log"
INTERVAL=10

log(){ printf '[%s] %s\n' "$(date)" "$*" >> "$LOG"; }
enabled(){
  [ -s /etc/sulfat/router-mode.enabled ] && [ ! -s /etc/sulfat/router-mode.disabled ]
}
auto_mode(){
  [ -s "$APP/settings.json" ] && jq -e '."sulfat-psiphon-mode"=="auto"' "$APP/settings.json" >/dev/null 2>&1
}
router_active(){
  QUERY_STRING=action=status sh "$APP/www/cgi-bin/router-mode" 2>/dev/null | grep -q '"router_mode":true'
}
watch_loop(){
  delay=15
  while enabled; do
    if [ ! -x "$APP/www/cgi-bin/router-mode" ] || [ ! -x "$APP/hiddify-core" ]; then
      sleep "$INTERVAL"; continue
    fi
    if auto_mode; then
      # The failover worker owns recovery in auto mode: it must be allowed to
      # observe a dead Core and switch to standalone Psiphon, not race this loop.
      APP="$APP" sh "$APP/psiphon-failover.sh" start >/dev/null 2>&1 || true
    else
      if router_active; then
        delay=15
      else
        log "Persistent transparent mode is enabled but Core/TUN is inactive; requesting recovery."
        QUERY_STRING=action=enable REQUEST_METHOD=POST CONTENT_LENGTH=8 SULFAT_INTERNAL_ACTION=1 sh "$APP/www/cgi-bin/router-mode" >> "$LOG" 2>&1 <<'ACTION'
action=1
ACTION
        if router_active; then
          log "Transparent router mode recovery confirmed."
          delay=15
        else
          log "Transparent router mode recovery attempt failed; retry in ${delay}s."
          sleep "$delay"
          [ "$delay" -ge 120 ] || delay=$((delay*2))
        fi
      fi
    fi
    sleep "$INTERVAL"
  done
  rm -f "$PIDFILE"
  log "Supervisor stopped: persistent router mode is disabled."
}
start_watch(){
  enabled || return 0
  old="$(cat "$PIDFILE" 2>/dev/null || true)"
  case "$old" in ''|*[!0-9]*) old="";; esac
  if [ -n "$old" ] && kill -0 "$old" 2>/dev/null && [ -r "/proc/$old/cmdline" ] &&
     tr '\000' ' ' < "/proc/$old/cmdline" | grep -Fq "$APP/router-supervisor.sh watch"; then return 0; fi
  rm -f "$PIDFILE"
  sh "$APP/router-supervisor.sh" watch </dev/null >> "$LOG" 2>&1 &
  echo $! > "$PIDFILE"
  chmod 0600 "$PIDFILE"
}
stop_watch(){
  old="$(cat "$PIDFILE" 2>/dev/null || true)"
  case "$old" in ''|*[!0-9]*) old="";; esac
  if [ -n "$old" ] && [ "$old" != "$$" ] && [ -r "/proc/$old/cmdline" ] &&
     tr '\000' ' ' < "/proc/$old/cmdline" | grep -Fq "$APP/router-supervisor.sh watch"; then kill "$old" 2>/dev/null || true; fi
  rm -f "$PIDFILE"
}
case "${1:-}" in
  start) start_watch;;
  watch) watch_loop;;
  stop) stop_watch;;
  *) echo "usage: $0 start|watch|stop" >&2; exit 2;;
esac
