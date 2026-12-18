#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="GCloudMenuBar"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="$ROOT_DIR/dist/$APP_NAME.app"
APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"

case "$MODE" in
  run|--debug|debug|--logs|logs|--verify|verify) ;;
  *) echo "usage: $0 [run|--debug|--logs|--verify]" >&2; exit 2 ;;
esac

"$ROOT_DIR/script/package_app.sh" --debug >/dev/null
swift "$ROOT_DIR/script/prepare_app.swift" "$APP_BUNDLE"

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

case "$MODE" in
  run)
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --verify|verify)
    open_app
    sleep 1
    pgrep -x "$APP_NAME" | while read -r pid; do ps -p "$pid" -o command=; done | grep -Fx "$APP_BINARY"
    ;;
esac
