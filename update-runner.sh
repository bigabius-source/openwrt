#!/bin/sh
# Detached updater supervisor: survives the panel CGI process and records the final result.
set +e
BRANCH="${1:-main}"
case "$BRANCH" in ""|*[!A-Za-z0-9._/-]*) BRANCH=main ;; esac
mkdir -p /etc/sulfat
finish() {
  result="$1"
  printf '%s\n' "$result" > /etc/sulfat/update.exit.tmp
  mv -f /etc/sulfat/update.exit.tmp /etc/sulfat/update.exit
  if [ "$result" -eq 0 ]; then state=success; else state=error; fi
  printf '%s\n' "$state" > /etc/sulfat/update.state.tmp
  mv -f /etc/sulfat/update.state.tmp /etc/sulfat/update.state
}
trap 'finish $?' EXIT
trap 'exit 1' HUP INT TERM
SULFAT_REPO_BRANCH="$BRANCH" sh /tmp/sulfat-router-update.sh > /etc/sulfat/update.log 2>&1
exit $?
