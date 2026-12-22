#!/bin/sh
APP="/tmp/sulfat-router"
LIMIT=1048576
KEEP=524288
while [ -d "$APP" ]; do
  for file in "$APP"/*.log; do
    [ -f "$file" ] || continue
    size="$(wc -c < "$file" 2>/dev/null | tr -d ' ')"
    case "$size" in ''|*[!0-9]*) continue;; esac
    if [ "$size" -gt "$LIMIT" ]; then
      tmp="$file.trim.$$"
      if tail -c "$KEEP" "$file" > "$tmp" 2>/dev/null && [ -s "$tmp" ]; then
        cat "$tmp" > "$file"
      fi
      rm -f "$tmp"
    fi
  done
  sleep 10
done
