#!/bin/sh
# Resolve WireGuard peer endpoints into CIDRs safe to exclude from the Hiddify TUN.
# Prints a JSON array. Never prints public keys or raw wg output.
set -eu
umask 077
iface="${1:-wg0}"
command -v wg >/dev/null 2>&1 || { echo "wg utility is unavailable" >&2; exit 1; }
command -v ip >/dev/null 2>&1 || { echo "ip utility is unavailable" >&2; exit 1; }
tmp="${TMPDIR:-/tmp}/sulfat-wg-endpoints.$$"
trap 'rm -f "$tmp"' EXIT HUP INT TERM
wg show "$iface" endpoints > "$tmp" 2>/dev/null || { echo "WireGuard interface or endpoint list unavailable" >&2; exit 1; }
[ -s "$tmp" ] || { echo "WireGuard has no peers" >&2; exit 1; }
out=""
count=0
while IFS=' 	' read -r peer endpoint rest; do
  [ -n "${peer:-}" ] || continue
  [ -n "${endpoint:-}" ] && [ "$endpoint" != "(none)" ] || { echo "A WireGuard peer has no configured endpoint" >&2; exit 1; }
  case "$endpoint" in
    \[*\]:*)
      host="${endpoint#\[}"; host="${host%%\]*}"
      port="${endpoint##*\]:}"
      case "$host" in *%*|*\[*|*\]*) echo "Invalid IPv6 WireGuard endpoint" >&2; exit 1;; esac
      case "$port" in ''|*[!0-9]*) echo "Invalid WireGuard endpoint port" >&2; exit 1;; esac
      [ "$port" -ge 1 ] 2>/dev/null && [ "$port" -le 65535 ] 2>/dev/null || { echo "Invalid WireGuard endpoint port" >&2; exit 1; }
      route="$(ip -6 route get "$host" 2>/dev/null)" || { echo "No independent IPv6 route to WireGuard endpoint" >&2; exit 1; }
      cidr="$host/128"
      ;;
    *:*)
      host="${endpoint%:*}"; port="${endpoint##*:}"
      case "$host" in *:*|*[!0-9.]*|'') echo "Invalid IPv4 WireGuard endpoint" >&2; exit 1;; esac
      case "$port" in ''|*[!0-9]*) echo "Invalid WireGuard endpoint port" >&2; exit 1;; esac
      [ "$port" -ge 1 ] 2>/dev/null && [ "$port" -le 65535 ] 2>/dev/null || { echo "Invalid WireGuard endpoint port" >&2; exit 1; }
      printf '%s\n' "$host" | awk -F. 'NF!=4 {exit 1} {for(i=1;i<=4;i++) if($i !~ /^[0-9]+$/ || $i<0 || $i>255) exit 1}' || { echo "Invalid IPv4 WireGuard endpoint" >&2; exit 1; }
      route="$(ip -4 route get "$host" 2>/dev/null)" || { echo "No independent IPv4 route to WireGuard endpoint" >&2; exit 1; }
      cidr="$host/32"
      ;;
    *) echo "Unsupported WireGuard endpoint format" >&2; exit 1;;
  esac
  dev="$(printf '%s\n' "$route" | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')"
  [ -n "$dev" ] || { echo "Could not identify WireGuard endpoint route interface" >&2; exit 1; }
  case "$dev" in wg*|tun*|tap*|tailscale*|zt*|vpn*|sulfat*) echo "WireGuard endpoint route loops through a tunnel" >&2; exit 1;; esac
  case " $out " in *" $cidr "*) ;; *) out="$out $cidr"; count=$((count+1));; esac
done < "$tmp"
[ "$count" -gt 0 ] || { echo "No usable WireGuard peer endpoints" >&2; exit 1; }
printf '['
first=1
for cidr in $out; do
  [ "$first" -eq 1 ] || printf ','
  printf '"%s"' "$cidr"
  first=0
done
printf ']\n'
