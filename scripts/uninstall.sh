#!/usr/bin/env bash
set -euo pipefail

APP_NAME="ZoneLatch"
APP_BUNDLE="$HOME/Applications/$APP_NAME.app"

echo "==> Unregistering Login Item and stopping $APP_NAME..."
if [[ -x "$APP_BUNDLE/Contents/MacOS/$APP_NAME" ]]; then
    "$APP_BUNDLE/Contents/MacOS/$APP_NAME" --unregister-login-item 2>/dev/null || true
fi
pkill -x "$APP_NAME" 2>/dev/null || true

echo "==> Removing $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"

echo "==> Uninstalled $APP_NAME. (Saved layouts & scenes preserved at ~/Library/Application Support/ZoneLatch/config.json)"
