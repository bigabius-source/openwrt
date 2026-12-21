#!/bin/sh
set -eu
INSTALL="install.sh"
grep -Fq 'REPO_RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/feature/router-dualstack-clean"' "$INSTALL"
! grep -Fq 'REPO_RAW="https://raw.githubusercontent.com/bigabius-source/openwrt/main"' "$INSTALL"
! grep -Fq '"$APP_DIR"/subscription*.txt' "$INSTALL"
! grep -Fq '"$APP_DIR"/settings*.json' "$INSTALL"
! grep -Fq 'rm -f "$APP_DIR/access.txt"' "$INSTALL"
! grep -Fq 'rm -rf "$APP_DIR/work" "$APP_DIR/data"' "$INSTALL"
grep -Fq 'Сохраняю существующие учётные данные панели.' "$INSTALL"
grep -Fq 'mkdir -p "$APP_DIR/work" "$APP_DIR/data"' "$INSTALL"
echo "Installer source pin and runtime-data preservation checks passed."
