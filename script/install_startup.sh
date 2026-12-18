#!/usr/bin/env bash
set -euo pipefail

APP_NAME="GCloudMenuBar"
BUNDLE_ID="com.reem.GCloudMenuBar"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGE_SCRIPT="$ROOT_DIR/script/package_app.sh"
SOURCE_APP="$ROOT_DIR/dist/$APP_NAME.app"
INSTALL_DIR="${INSTALL_DIR:-$HOME/Applications}"
INSTALL_APP="$INSTALL_DIR/$APP_NAME.app"
LAUNCH_AGENTS_DIR="$HOME/Library/LaunchAgents"
PLIST="$LAUNCH_AGENTS_DIR/$BUNDLE_ID.plist"
USER_DOMAIN="gui/$(id -u)"

"$PACKAGE_SCRIPT" --release >/dev/null

mkdir -p "$INSTALL_DIR" "$LAUNCH_AGENTS_DIR"
swift "$ROOT_DIR/script/prepare_app.swift" "$SOURCE_APP" "$INSTALL_APP"
/usr/bin/codesign --verify --strict "$INSTALL_APP"

if [[ -f "$PLIST" ]] && [[ "$(/usr/bin/plutil -extract ProgramArguments.2 raw "$PLIST")" == "$INSTALL_APP" ]] &&
    [[ "$(/usr/bin/plutil -extract ProgramArguments.4 raw "$PLIST" 2>/dev/null)" == "--background" ]] &&
    /bin/launchctl print "$USER_DOMAIN/$BUNDLE_ID" >/dev/null 2>&1; then
  /usr/bin/open -g "$INSTALL_APP" --args --background
  echo "Updated $INSTALL_APP"
  exit 0
fi

cat >"$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$BUNDLE_ID</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/open</string>
    <string>-g</string>
    <string>$INSTALL_APP</string>
    <string>--args</string>
    <string>--background</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>LimitLoadToSessionType</key>
  <string>Aqua</string>
</dict>
</plist>
PLIST

/bin/launchctl bootout "$USER_DOMAIN" "$PLIST" >/dev/null 2>&1 || true
/bin/launchctl bootstrap "$USER_DOMAIN" "$PLIST"

echo "Installed $INSTALL_APP"
echo "Registered $PLIST"
