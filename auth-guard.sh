#!/bin/sh
# This file is sourced at the start of every browser-facing CGI endpoint.
# Direct shell invocations used by boot hooks and tests are not HTTP requests.
[ -z "${REQUEST_METHOD:-}" ] && return 0
. /tmp/sulfat-router/auth-lib.sh
# Core's private loopback listener and the boot-time internal router action bypass browser auth.
case "${REMOTE_ADDR:-}" in 127.0.0.1|::1) return 0;; esac
[ "${SULFAT_INTERNAL_ACTION:-0}" = 1 ] && return 0
if ! sulfat_session_valid; then
  printf 'Status: 401 Unauthorized\r\nContent-Type: application/json; charset=utf-8\r\nCache-Control: no-store\r\n\r\n'
  printf '{"error":"AUTH_REQUIRED","auth_required":true}\n'
  exit 0
fi
