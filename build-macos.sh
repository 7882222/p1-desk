#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then echo "Run this script on macOS." >&2; exit 1; fi
if ! xcrun --find swiftc >/dev/null 2>&1 || ! xcrun --find clang >/dev/null 2>&1; then
  echo "Install Apple's command line developer tools: xcode-select --install" >&2; exit 1
fi
APP="$PWD/build/P1 Desk.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
xcrun clang -Wall -Wextra -Wno-unused-parameter -O2 Tools/hid-monitor.c -framework CoreFoundation -framework IOKit -o "$APP/Contents/Resources/hid-monitor"
xcrun swiftc -swift-version 5 -O -target "$(uname -m)-apple-macos13.0" Sources/*.swift \
  -framework SwiftUI -framework AppKit -framework UniformTypeIdentifiers -framework AVFoundation -framework CoreAudio \
  -o "$APP/Contents/MacOS/P1Desk"
cp Info.plist "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"
codesign --force --sign - "$APP/Contents/Resources/hid-monitor"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Built: $APP"
echo "Launch: open \"$APP\""
