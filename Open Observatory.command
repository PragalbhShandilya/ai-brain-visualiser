#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
echo "Building the local AI Brain Visualiser developer application..."
if ! /usr/bin/xcode-select -p >/dev/null 2>&1 || ! /usr/bin/xcrun --find swiftc >/dev/null 2>&1; then
    echo "Apple Command Line Tools are required for this first-time build."
    echo "Run: xcode-select --install    then rerun this launcher when the installation finishes."
    read -r -p "Press Enter to close."
    exit 1
fi
PYTHON="$(command -v python3 || true)"
if [ -z "$PYTHON" ] || ! "$PYTHON" -c 'import sys; assert sys.version_info >= (3,9)' >/dev/null 2>&1; then
    echo "Python 3.9 or newer is needed. Install Python 3 and rerun this launcher."
    read -r -p "Press Enter to close."
    exit 1
fi
APP="$PWD/AI Brain Visualiser Developer.app"
TMP="$(mktemp -d "$PWD/.observatory-build.XXXXXX")"
trap 'rm -rf -- "$TMP"' EXIT
BUNDLE="$TMP/AI Brain Visualiser Developer.app"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp Observatory.swift "$TMP/main.swift"
/usr/bin/xcrun swiftc -target arm64-apple-macos14.0 -O "$TMP/main.swift" MenuBarMonitor.swift -framework AppKit -framework WebKit -o "$BUNDLE/Contents/MacOS/Observatory"
cp gemma-monitor.py local_inventory.py device_resources.py index.html AppIcon.icns AppIcon.png LICENSE "$BUNDLE/Contents/Resources/"
cat > "$BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Observatory</string>
<key>CFBundleIdentifier</key><string>local.ai.brainvisualiser.dev</string>
<key>CFBundleName</key><string>AI Brain Visualiser Developer</string>
<key>CFBundleDisplayName</key><string>AI Brain Visualiser Developer</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleShortVersionString</key><string>3.0.0</string>
<key>CFBundleVersion</key><string>30011</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST
/usr/bin/codesign --force --sign - "$BUNDLE"
if [ -e "$APP" ]; then
    OLD="$PWD/.Observatory-previous-$(date +%Y%m%d-%H%M%S).app.backup"
    mv "$APP" "$OLD"
fi
mv "$BUNDLE" "$APP"
/usr/bin/codesign --verify --strict "$APP"
if [ "${1:-}" = "--no-launch" ]; then
  echo "Built AI Brain Visualiser Developer.app without opening a window."
  exit 0
fi
echo "Opening native app. In the future, double-click AI Brain Visualiser Developer.app."
if [ -n "${OBSERVATORY_RESTORE_STATE:-}" ]; then
  open "$APP" --env "OBSERVATORY_RESTORE_STATE=$OBSERVATORY_RESTORE_STATE"
else
  open "$APP"
fi
