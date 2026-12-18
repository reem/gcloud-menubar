#!/usr/bin/env bash
set -euo pipefail

BUNDLE_ID="com.reem.GCloudMenuBar"
PLIST="$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"
USER_DOMAIN="gui/$(id -u)"

/bin/launchctl bootout "$USER_DOMAIN" "$PLIST" >/dev/null 2>&1 || true
rm -f "$PLIST"

echo "Removed $PLIST"
