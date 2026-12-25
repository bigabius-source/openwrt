#!/bin/sh
# Runtime-only helpers for Hiddify Core router mode.
APP="${APP:-/tmp/sulfat-router}"
LOG="$APP/router-mode.log"
OWNED_DIR="$APP/router-network-owned"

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


# Recover a table left by a crashed Sulfat Core only when its complete
# generated structure matches the known sing-tun signature. Unknown tables are
# never deleted. This path is used only when no ownership manifest exists.
cleanup_orphaned_sulfat_nft() {
  [ ! -e "$OWNED_DIR" ] || return 1
  dump="$(nft -a list table inet sing-box 2>/dev/null)" || return 0
  printf '%s\n' "$dump" | grep -Fq 'set inet4_local_address_set' || return 1
  printf '%s\n' "$dump" | grep -Fq 'set inet6_local_address_set' || return 1
  for chain in prerouting_prematch output_prematch output output_udp_icmp input prerouting prerouting_udp_icmp; do
    printf '%s\n' "$dump" | grep -Eq "^[[:space:]]*chain $chain \\{" || {
      log_router "orphan nft recovery refused: expected Sulfat chain $chain is missing"
      return 1
    }
  done
  # Require distinctive sing-tun rules, including both queue redirects and marks.
  for signature in 'queue flags bypass to 100' 'meta mark 0x00002023' 'meta mark & 0x00002025 == 0x00002024' 'redirect to :44467' 'dnat ip to 172.19.0.2' 'dnat ip6 to fdfe:dcba:9876::2'; do
    printf '%s\n' "$dump" | grep -Fq "$signature" || {
      log_router "orphan nft recovery refused: Sulfat signature missing ($signature)"
      return 1
    }
  done
  # Reject additional chains or sets: the table must have the expected layout.
  chain_count="$(printf '%s\n' "$dump" | awk '/^[[:space:]]*chain [A-Za-z0-9_]+ \\{/ {n++} END {print n+0}')"
  set_count="$(printf '%s\n' "$dump" | awk '/^[[:space:]]*set [A-Za-z0-9_]+ \\{/ {n++} END {print n+0}')"
  [ "$chain_count" = 7 ] && [ "$set_count" = 2 ] || {
    log_router "orphan nft recovery refused: unexpected chain/set count ($chain_count/$set_count)"
    return 1
  }
  nft delete table inet sing-box >/dev/null 2>&1 || {
    log_router "orphan nft recovery failed to delete verified Sulfat table"
    return 1
  }
  nft list table inet sing-box >/dev/null 2>&1 && {
    log_router "orphan nft recovery verification failed: table remains"
    return 1
  }
  log_router "removed verified orphaned Sulfat nft table inet sing-box"
  return 0
}

# Recover only orphaned Sulfat policy rules when the ownership manifest is absent.
# Require the exact distinctive mark/action signatures and empty table 2022 before
# deleting anything; any unexpected rule at a reserved priority aborts recovery.
cleanup_orphaned_sulfat_rules() {
  [ ! -e "$OWNED_DIR" ] || return 1
  for family in 4 6; do
    routes="$(ip "-$family" route show table 2022 2>/dev/null || true)"
    [ -z "$routes" ] || { log_router "orphan recovery refused: IPv$family table 2022 is not empty"; return 1; }
    rules_file="$APP/.orphan-ip$family-rules.$"
    ip "-$family" rule show > "$rules_file" 2>/dev/null || { rm -f "$rules_file"; return 1; }
    awk -F: '($1+0 >= 9000 && $1+0 <= 9010) || ($1+0 == 32768 && /lookup 2022/)' "$rules_file" > "$rules_file.conflicts"
    while IFS= read -r rule; do
      [ -n "$rule" ] || continue
      normalized="$(printf '%s\n' "$rule" | awk '{$1=$1; print}')"
      case "$normalized" in
        "9000: from all fwmark 0x2024/0x2025 goto 9002"|"9001: from all fwmark 0x2023 lookup 2022"|"9002: from all nop"|"32768: not from all fwmark 0x2024/0x2025 lookup 2022") ;;
        *) log_router "orphan recovery refused: unexpected IPv$family policy rule: $normalized"; rm -f "$rules_file" "$rules_file.conflicts"; return 1 ;;
      esac
    done < "$rules_file.conflicts"
    if [ -s "$rules_file.conflicts" ]; then
      while IFS= read -r rule; do
        [ -n "$rule" ] || continue
        priority="${rule%%:*}"
        count="$(awk -F: -v p="$priority" '$1+0 == p {n++} END {print n+0}' "$rules_file.conflicts")"
        [ "$count" = 1 ] || { log_router "orphan recovery refused: duplicate IPv$family priority $priority"; rm -f "$rules_file" "$rules_file.conflicts"; return 1; }
        if ! ip "-$family" rule del priority "$priority" >/dev/null 2>&1; then
          log_router "orphan recovery failed deleting IPv$family priority $priority"
          rm -f "$rules_file" "$rules_file.conflicts"
          return 1
        fi
        remaining="$(ip "-$family" rule show 2>/dev/null | awk -F: -v p="$priority" '$1+0 == p {n++} END {print n+0}')"
        [ "$remaining" = 0 ] || { log_router "orphan recovery verification failed for IPv$family priority $priority"; rm -f "$rules_file" "$rules_file.conflicts"; return 1; }
        log_router "removed exact orphaned Sulfat IPv$family rule priority $priority"
      done < "$rules_file.conflicts"
    fi
    rm -f "$rules_file" "$rules_file.conflicts"
  done
  return 0
}

check_route_collisions() {
  if [ -e "$OWNED_DIR" ]; then log_router "previous ownership manifest exists; refusing preflight"; return 1; fi
  for family in 4 6; do
    rules="$(ip -"$family" rule show 2>/dev/null || true)"
    if printf '%s\n' "$rules" | awk -F: '$1+0 >= 9000 && $1+0 <= 9010 {found=1} END {exit !found}' ||
       printf '%s\n' "$rules" | awk -F: '$1+0 == 32768 && /lookup 2022/ {found=1} END {exit !found}'; then
      # An absent manifest plus the exact Sulfat-only signatures is a recoverable
      # interrupted-cleanup state. Never remove unknown rules or non-empty routes.
      if ! cleanup_orphaned_sulfat_rules; then
        log_router "policy-rule collision remains; refusing preflight"
        return 1
      fi
      rules="$(ip -"$family" rule show 2>/dev/null || true)"
      if printf '%s\n' "$rules" | awk -F: '$1+0 >= 9000 && $1+0 <= 9010 {found=1} END {exit !found}' ||
         printf '%s\n' "$rules" | awk -F: '$1+0 == 32768 && /lookup 2022/ {found=1} END {exit !found}'; then
        log_router "ip -$family Sulfat policy rules remain after orphan recovery"
        return 1
      fi
    fi
    routes="$(ip -"$family" route show table 2022 2>/dev/null || true)"
    if [ -n "$routes" ]; then
      log_router "ip -$family route table 2022 is not empty"
      return 1
    fi
  done
  return 0
}

 snapshot_core_network() {
  core_pid="$1"
  tun="$2"
  case "$core_pid" in ''|*[!0-9]*) return 1;; esac
  case "$tun" in ''|*[!A-Za-z0-9_.-]*) return 1;; esac
  [ ! -e "$OWNED_DIR" ] || return 1
  tmp="$APP/.router-network-owned.$$"
  [ ! -e "$tmp" ] || return 1
  mkdir "$tmp" || return 1
  printf '%s\n' "$core_pid" > "$tmp/core.pid"
  printf '%s\n' "$tun" > "$tmp/tun"
  token_file="$(mktemp "$APP/.router-owner.XXXXXX" 2>/dev/null || true)"
  [ -n "$token_file" ] || { rm -rf "$tmp"; return 1; }
  token="${token_file##*/}"
  rm -f "$token_file"
  printf '%s\n' "$token" > "$tmp/token"
  if nft list table inet sing-box >/dev/null 2>&1; then
    nft -a list table inet sing-box 2>/dev/null | sed -E 's/counter packets [0-9]+ bytes [0-9]+/counter/g' > "$tmp/nft.table" || { rm -rf "$tmp"; return 1; }
    printf '1\n' > "$tmp/nft.present"
  else
    : > "$tmp/nft.table"
    printf '0\n' > "$tmp/nft.present"
  fi
  for family in 4 6; do
    ip "-$family" rule show > "$tmp/ip$family.rules.all" 2>/dev/null || { rm -rf "$tmp"; return 1; }
    awk -F: '($1+0 >= 9000 && $1+0 <= 9010) || ($1+0 == 32768 && /lookup 2022/)' "$tmp/ip$family.rules.all" > "$tmp/ip$family.rules"
    ip "-$family" route show table 2022 > "$tmp/ip$family.routes" 2>/dev/null || { rm -rf "$tmp"; return 1; }
    rm -f "$tmp/ip$family.rules.all"
  done
  chmod 0700 "$tmp"
  chmod 0600 "$tmp"/*
  mv "$tmp" "$OWNED_DIR" || { rm -rf "$tmp"; return 1; }
  log_router "captured network ownership snapshot for Core pid $core_pid and TUN $tun"
}

cleanup_core_network() {
  [ -d "$OWNED_DIR" ] || { log_router "no ownership manifest; preserving Core network objects"; return 0; }
  cleanup_safe=1
  [ ! -e "$OWNED_DIR/fw4-cleanup-failed" ] || cleanup_safe=0
  tun="$(cat "$APP/router.tun" 2>/dev/null || true)"
  owned_tun="$(cat "$OWNED_DIR/tun" 2>/dev/null || true)"
  if [ -z "$owned_tun" ] || [ "$tun" != "$owned_tun" ]; then
    log_router "ownership manifest TUN mismatch; preserving network objects"
    return 1
  fi

  if [ "$(cat "$OWNED_DIR/nft.present" 2>/dev/null || true)" = 1 ]; then
    current="$APP/.router-nft-current.$$"
    if ! nft list table inet sing-box >/dev/null 2>&1; then
      log_router "sing-box table is already absent"
    elif nft -a list table inet sing-box 2>/dev/null | sed -E 's/counter packets [0-9]+ bytes [0-9]+/counter/g' > "$current"; then
      if cmp -s "$OWNED_DIR/nft.table" "$current"; then
        if ! nft delete table inet sing-box >/dev/null 2>&1; then log_router "failed to delete unchanged sing-box table"; cleanup_safe=0; fi
      else
        log_router "sing-box table changed since ownership snapshot; preserving it"
        cleanup_safe=0
      fi
    else
      log_router "cannot inspect sing-box table; preserving it"
      cleanup_safe=0
    fi
    rm -f "$current"
  fi

  for family in 4 6; do
    current_rules="$APP/.router-ip$family-rules-current.$$"
    current_routes="$APP/.router-ip$family-routes-current.$$"
    if ip "-$family" rule show > "$current_rules" 2>/dev/null; then
      awk -F: '($1+0 >= 9000 && $1+0 <= 9010) || ($1+0 == 32768 && /lookup 2022/)' "$current_rules" > "$current_rules.filtered"
      if [ ! -s "$current_rules.filtered" ]; then
        # Core may already have removed every recorded policy rule during shutdown.
        # An empty live set is safe: there is nothing left to delete or preserve.
        log_router "all previously-owned IPv$family policy rules are already absent"
      else
        # Compare each live rule with the ownership snapshot independently.
      # Core/watchdog cleanup may already have removed only part of the snapshot.
      awk '{$1=$1; print}' "$OWNED_DIR/ip$family.rules" > "$current_rules.snapshot-normalized"
      awk '{$1=$1; print}' "$current_rules.filtered" > "$current_rules.live-normalized"
      rules_safe=1
      while IFS= read -r live_rule; do
        [ -n "$live_rule" ] || continue
        matches="$(awk -v r="$live_rule" '$0 == r {n++} END {print n+0}' "$current_rules.snapshot-normalized")"
        if [ "$matches" != 1 ]; then
          log_router "unowned or duplicate IPv$family policy rule detected; preserving policy rules"
          rules_safe=0
          cleanup_safe=0
        fi
      done < "$current_rules.live-normalized"
      while IFS= read -r snapshot_rule; do
        [ -n "$snapshot_rule" ] || continue
        matches="$(awk -v r="$snapshot_rule" '$0 == r {n++} END {print n+0}' "$current_rules.live-normalized")"
        [ "$matches" -le 1 ] || { log_router "duplicate IPv$family snapshot rule is present; preserving policy rules"; rules_safe=0; cleanup_safe=0; }
      done < "$current_rules.snapshot-normalized"
      if [ "$rules_safe" = 1 ]; then
        while IFS= read -r rule; do
          [ -n "$rule" ] || continue
          normalized_rule="$(printf '%s\n' "$rule" | awk '{$1=$1; print}')"
          matches="$(awk -v r="$normalized_rule" '$0 == r {n++} END {print n+0}' "$current_rules.live-normalized")"
          if [ "$matches" = 1 ]; then
            priority="${rule%%:*}"
            case "$priority" in ''|*[!0-9]*) log_router "invalid priority in IPv$family ownership snapshot"; cleanup_safe=0; continue;; esac
            # Delete by unique priority only. The full live rule was just
            # compared with the ownership snapshot above; passing a reconstructed
            # selector to "ip rule del" is fragile across iproute2 builds (notably
            # fwmark masks, goto actions, and "not from all" rules).
            live_priority="$(ip "-$family" rule show 2>/dev/null | awk -F: -v p="$priority" '$1+0 == p { $1=""; sub(/^:[[:space:]]*/, ""); gsub(/[[:space:]]+/, " "); print }')"
            live_priority_count="$(ip "-$family" rule show 2>/dev/null | awk -F: -v p="$priority" '$1+0 == p { n++ } END { print n+0 }')"
            snapshot_body="$(printf '%s\n' "$normalized_rule" | awk -F: '{$1=""; sub(/^:[[:space:]]*/, ""); gsub(/[[:space:]]+/, " "); print}')"
            if [ "$live_priority_count" = 1 ] && [ "$live_priority" = "$snapshot_body" ]; then
              if ip "-$family" rule del priority "$priority" >/dev/null 2>&1; then
                remaining="$(ip "-$family" rule show 2>/dev/null | awk -F: -v p="$priority" '$1+0 == p { n++ } END { print n+0 }')"
                if [ "$remaining" = 0 ]; then
                  log_router "removed owned IPv$family rule priority $priority"
                else
                  log_router "IPv$family rule priority $priority remains after delete; preserving ownership manifest"
                  cleanup_safe=0
                fi
              else
                log_router "failed to delete unchanged IPv$family rule priority $priority by unique priority"
                cleanup_safe=0
              fi
            else
              log_router "IPv$family rule priority $priority changed or is not unique at deletion time; preserving it"
              cleanup_safe=0
            fi
          fi
        done < "$OWNED_DIR/ip$family.rules"
      fi
        rm -f "$current_rules.snapshot-normalized" "$current_rules.live-normalized"
      fi
    else
      log_router "cannot inspect IPv$family policy rules; preserving them"
      cleanup_safe=0
    fi
    if ip "-$family" route show table 2022 > "$current_routes" 2>/dev/null; then
      if [ ! -s "$current_routes" ]; then
        # Core may already have removed every recorded route during shutdown.
        # An empty table is safe: there is nothing left to delete or preserve.
        log_router "all previously-owned IPv$family routes are already absent"
      elif cmp -s "$OWNED_DIR/ip$family.routes" "$current_routes"; then
        while IFS= read -r route; do
          [ -n "$route" ] || continue
          set -f
          set -- $route
          if ! ip "-$family" route del table 2022 "$@" >/dev/null 2>&1; then log_router "failed to delete unchanged IPv$family route"; cleanup_safe=0; fi
        done < "$OWNED_DIR/ip$family.routes"
      else
        log_router "IPv$family route table 2022 changed since ownership snapshot; preserving it"
        cleanup_safe=0
      fi
    else
      log_router "cannot inspect IPv$family route table 2022; preserving it"
      cleanup_safe=0
    fi
    rm -f "$current_rules" "$current_rules.filtered" "$current_routes"
  done
  if [ "$cleanup_safe" = 1 ]; then
    rm -rf "$OWNED_DIR"
    log_router "finished conservative cleanup of unchanged network objects recorded for this Core generation"
  else
    log_router "ownership manifest retained because some network objects changed"
  fi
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
  token="$(cat "$OWNED_DIR/token" 2>/dev/null || true)"
  [ -n "$token" ] || { log_router "missing ownership token; refusing fw4 rule creation"; return 1; }
  nft list chain inet fw4 input >/dev/null 2>&1 || { log_router "fw4 input chain is unavailable"; return 1; }
  nft list chain inet fw4 forward >/dev/null 2>&1 || { log_router "fw4 forward chain is unavailable"; return 1; }
  for spec in "input:iifname" "forward:iifname" "forward:oifname"; do
    chain="${spec%%:*}"
    direction="${spec#*:}"
    comment="sulfat-runtime-${token}-${chain}-${direction}-${tun}"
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
  token="$(cat "$OWNED_DIR/token" 2>/dev/null || true)"
  [ -n "$token" ] || { log_router "missing ownership token; preserving fw4 rules"; return 0; }
  rm -f "$OWNED_DIR/fw4-cleanup-failed"
  for chain in input forward; do
    nft -a list chain inet fw4 "$chain" >/dev/null 2>&1 || { : > "$OWNED_DIR/fw4-cleanup-failed"; continue; }
    nft -a list chain inet fw4 "$chain" 2>/dev/null | awk -v prefix="comment \"sulfat-runtime-${token}-" -v chain="$chain" -v tun="$tun" '
      index($0, prefix chain "-") && index($0, "-" tun "\"") {
        for (i=1; i<=NF; i++) if ($i=="handle") print $(i+1)
      }' | while IFS= read -r handle; do
        case "$handle" in ''|*[!0-9]*) continue;; esac
        nft delete rule inet fw4 "$chain" handle "$handle" >/dev/null 2>&1 || : > "$OWNED_DIR/fw4-cleanup-failed"
      done
  done
  log_router "removed temporary fw4 rules for $tun"
}

core_matches() {
  pid="$1"
  [ -r "/proc/$pid/cmdline" ] || return 1
  tr '\000' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -Fq "$APP/hiddify-core" && tr '\000' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -Fq -- "--router"
}

router_recover_if_enabled() {
  # The per-Core watchdog must not be the end of supervision. Keep this process
  # alive after a Core/TUN failure and hand off to a fresh generation only after
  # the previous generation has been fully cleaned up.
  delay=5
  while [ -s /etc/sulfat/router-mode.enabled ] && [ ! -s /etc/sulfat/router-mode.disabled ]; do
    status="$(QUERY_STRING=action=status sh "$APP/www/cgi-bin/router-mode" 2>/dev/null || true)"
    if printf '%s\n' "$status" | grep -q '"router_mode":true'; then
      log_router "router-mode recovery already completed by another start request"
      return 0
    fi
    log_router "persistent router mode is enabled; attempting Core/TUN recovery"
    QUERY_STRING=action=enable REQUEST_METHOD=POST CONTENT_LENGTH=8 SULFAT_INTERNAL_ACTION=1 SULFAT_RECOVERY_RESTART=1 sh "$APP/www/cgi-bin/router-mode" >/dev/null 2>&1 <<'ACTION'
action=1
ACTION
    status="$(QUERY_STRING=action=status sh "$APP/www/cgi-bin/router-mode" 2>/dev/null || true)"
    if printf '%s\n' "$status" | grep -q '"router_mode":true'; then
      log_router "Core/TUN recovery succeeded; new generation owns its watchdog"
      return 0
    fi
    # A user-requested disable always wins over automatic recovery.
    [ -s /etc/sulfat/router-mode.enabled ] && [ ! -s /etc/sulfat/router-mode.disabled ] || break
    log_router "Core/TUN recovery did not start; retrying in $delay seconds"
    sleep "$delay"
    [ "$delay" -ge 60 ] || delay=$((delay*2))
    [ "$delay" -le 60 ] || delay=60
  done
  log_router "automatic router-mode recovery stopped because persistent mode is disabled"
}

router_watch() {
  core_pid="$1"
  tun="$2"
  while kill -0 "$core_pid" 2>/dev/null && core_matches "$core_pid"; do
    if [ ! -r "/sys/class/net/$tun/tun_flags" ]; then
      log_router "Core TUN interface disappeared; stopping router-mode Core"
      if core_matches "$core_pid"; then kill "$core_pid" 2>/dev/null || true; fi
      n=0
      while kill -0 "$core_pid" 2>/dev/null && core_matches "$core_pid" && [ "$n" -lt 8 ]; do sleep 1; n=$((n+1)); done
      if core_matches "$core_pid"; then kill -9 "$core_pid" 2>/dev/null || true; fi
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
      break
    fi
    sleep 2
  done

  # Do not clean up routing while the old Core is still tearing down its TUN.
  n=0
  while core_matches "$core_pid" && [ "$n" -lt 8 ]; do sleep 1; n=$((n+1)); done
  if core_matches "$core_pid"; then
    log_router "Core did not exit gracefully; sending SIGKILL to the same verified Core process"
    kill -9 "$core_pid" 2>/dev/null || true
    n=0
    while core_matches "$core_pid" && [ "$n" -lt 3 ]; do sleep 1; n=$((n+1)); done
  fi

  cleanup_fw4_rules "$tun"
  cleanup_core_network
  rm -f "$APP/router.mode" "$APP/router.tun" "$APP/router-watchdog.pid" "$APP/core.pid"
  log_router "router-mode generation stopped; owned network cleanup finished"
  router_recover_if_enabled
  log_router "router-mode watchdog/supervisor exited"
}

case "${1:-}" in
  prepare-path) prepare_router_path ;;
  ensure) ensure_fw4_rules "$2" ;;
  preflight) check_route_collisions ;;
  cleanup-orphan-nft) cleanup_orphaned_sulfat_nft ;;
  snapshot) snapshot_core_network "$2" "$3" ;;
  cleanup) cleanup_fw4_rules "$2"; cleanup_core_network ;;
  watch) router_watch "$2" "$3" ;;
  *) echo "usage: $0 prepare-path|preflight|snapshot PID TUN|ensure TUN|cleanup TUN|watch PID TUN" >&2; exit 2 ;;
esac
