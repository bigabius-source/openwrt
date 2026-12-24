#!/bin/sh
# Shared rpcd session and same-origin helpers for the Sulfat panel.
sulfat_origin_valid() {
  [ -n "${HTTP_ORIGIN:-}" ] && [ -n "${HTTP_HOST:-}" ] &&
    [ "$HTTP_ORIGIN" = "https://$HTTP_HOST" ]
}
sulfat_session_id() {
  printf '%s' "${HTTP_COOKIE:-}" | tr ';' '\n' | sed -n 's/^[[:space:]]*sulfat_session=//p' | head -n 1
}
sulfat_session_valid() {
  sid="$(sulfat_session_id)"
  [ "${#sid}" -eq 32 ] || return 1
  case "$sid" in *[!0-9a-fA-F]*) return 1;; esac
  session_json="$(ubus call session get "{\"ubus_rpc_session\":\"$sid\"}" 2>/dev/null)" || return 1
  printf '%s' "$session_json" | jq -e '.values.username == "root"' >/dev/null 2>&1
}
