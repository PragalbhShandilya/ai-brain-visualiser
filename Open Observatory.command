#!/bin/bash
set -euo pipefail
unset OBSERVATORY_RESTORE_STATE

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }
case "${1:-}" in ""|--no-launch) ;; *) die "Usage: bash './Open Observatory.command' [--no-launch]" ;; esac
[[ $# -le 1 ]] || die "Only --no-launch is supported."
cd "$(dirname "$0")" || die "Unable to open the source folder."
echo "Building the local AI Brain Visualiser developer application..."
[[ "$(uname -s)" == Darwin ]] || die "This source build requires macOS."
[[ "$(uname -m)" == arm64 ]] || die "Requires an Apple Silicon Mac and native arm64 Terminal (not Rosetta)."
OS="$(/usr/bin/sw_vers -productVersion)"
MAJOR="${OS%%.*}"
[[ "$MAJOR" =~ ^[0-9]+$ ]] && (( MAJOR >= 14 )) || die "macOS 14 or newer is required (found $OS)."
if ! /usr/bin/xcode-select -p >/dev/null 2>&1 || ! /usr/bin/xcrun --find swiftc >/dev/null 2>&1; then
    die "Install Apple's free Command Line Tools using xcode-select --install. Wait for installation, then rerun this command."
fi
SDK="$(/usr/bin/xcrun --sdk macosx --show-sdk-version 2>/dev/null)" || die "macOS SDK unavailable. Update Command Line Tools."
SDKMAJOR="${SDK%%.*}"
[[ "$SDKMAJOR" =~ ^[0-9]+$ ]] && (( SDKMAJOR >= 14 )) || die "macOS SDK 14 or newer required (found $SDK). Update Command Line Tools."
PYTHON="$(command -v python3 || true)"
if [[ -z "$PYTHON" ]] || ! "$PYTHON" -I -B -c 'import sys,platform; assert sys.version_info >= (3,9) and platform.machine()=="arm64"' >/dev/null 2>&1; then
    die "A native Python 3.9+ interpreter is required. Install a currently supported universal2 Python from https://www.python.org/downloads/macos/ and reopen Terminal."
fi
for f in Observatory.swift MenuBarMonitor.swift UsageSummary.swift gemma-monitor.py local_inventory.py routed_usage.py device_resources.py index.html AppIcon.icns AppIcon.png LICENSE; do
    [[ -f "$f" && -r "$f" ]] || die "Missing source file: $f. Extract the complete GitHub source archive or clone again."
done
APP="$PWD/AI Brain Visualiser Developer.app"
if [[ -L "$APP" || (-e "$APP" && ! -d "$APP") ]]; then
    die "The destination is not a normal app directory: $APP. Move it aside before rebuilding."
fi

ensure_quit() {
    # The developer and older Observatory executables use this exact name and
    # the same default monitor port. Conservatively stop on any matching process;
    # never terminate it or try to replace a running app.
    if [[ -e "$APP" ]] && /usr/bin/pgrep -x Observatory >/dev/null 2>&1; then
        die "Quit AI Brain Visualiser / Observatory before replacing the existing app, then rerun. No running process was changed."
    fi
}
ensure_quit

# One launcher per source directory; never erase an existing lock or app silently.
LOCK="$PWD/.observatory-build.lock"
mkdir "$LOCK" 2>/dev/null || die "Build folder is not writable or a build is already running. Use a writable source folder, or inspect .observatory-build.lock if an earlier build was interrupted."
TMP=""
OLD=""
VERIFIED=0
BUNDLE=""
cleanup() {
    # On interruption between backing up and verifying promotion, recover the
    # previous app if it can be restored without overwriting another file.
    if [[ "$VERIFIED" == 0 && -n "$OLD" && -d "$OLD" ]]; then
        if [[ ! -e "$APP" && ! -L "$APP" ]]; then
            mv "$OLD" "$APP" || printf 'Rollback needed; previous app is at %s\n' "$OLD" >&2
        elif [[ -n "$BUNDLE" && ! -e "$BUNDLE" && -d "$APP" && ! -L "$APP" ]]; then
            RECOVERY="$(mktemp -d "$PWD/.Observatory-previous-interrupted.XXXXXX" 2>/dev/null)" || RECOVERY=""
            if [[ -n "$RECOVERY" ]] && mv "$APP" "$RECOVERY/AI Brain Visualiser Developer.app"; then
                mv "$OLD" "$APP" || printf 'Rollback needed; previous app is at %s\n' "$OLD" >&2
            else
                printf 'Interrupted install; previous app is preserved at %s. Do not launch.\n' "$OLD" >&2
            fi
        fi
    fi
    if [[ -n "$TMP" && -d "$TMP" ]]; then rm -rf -- "$TMP"; fi
    rmdir "$LOCK" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
TMP="$(mktemp -d "$PWD/.observatory-build.XXXXXX")" || die "Cannot create a temporary build directory here. Check write access and free space."
BUNDLE="$TMP/AI Brain Visualiser Developer.app"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp Observatory.swift "$TMP/main.swift"
/usr/bin/xcrun swiftc -target arm64-apple-macos14.0 -O "$TMP/main.swift" MenuBarMonitor.swift UsageSummary.swift -framework AppKit -framework WebKit -o "$BUNDLE/Contents/MacOS/Observatory"
cp gemma-monitor.py local_inventory.py routed_usage.py device_resources.py index.html AppIcon.icns AppIcon.png LICENSE "$BUNDLE/Contents/Resources/"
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
<key>CFBundleShortVersionString</key><string>3.0.1</string>
<key>CFBundleVersion</key><string>30030</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST
/usr/bin/plutil -lint "$BUNDLE/Contents/Info.plist"
[[ -x "$BUNDLE/Contents/MacOS/Observatory" ]] || die "Compiled executable missing."
/usr/bin/codesign --force --sign - "$BUNDLE"
/usr/bin/codesign --verify --strict "$BUNDLE" || die "Staged app verification failed; current app is unchanged."

ensure_quit
# Preserve the earlier app, if any, in a unique same-volume directory.
# Never overwrite or delete older backups. Both pre- and post-install checks
# happen before launch; if promotion fails, restore the previous app.
if [[ -e "$APP" ]]; then
    BACKUP_DIR="$(mktemp -d "$PWD/.Observatory-previous-$(date +%Y%m%d-%H%M%S).XXXXXX")" || die "Cannot allocate a rollback folder; current app is unchanged."
    OLD="$BACKUP_DIR/AI Brain Visualiser Developer.app"
    mv "$APP" "$OLD" || die "Cannot move existing app to backup; close the app and rerun."
fi
if [[ -e "$APP" || -L "$APP" ]] || ! mv "$BUNDLE" "$APP"; then
    if [[ -n "$OLD" && ! -e "$APP" && ! -L "$APP" ]]; then
        mv "$OLD" "$APP" || die "Install failed and rollback could not be completed. Your previous app is preserved at $OLD."
    fi
    die "Install failed; your previous app has not been deleted. Check free space and folder access."
fi
if ! /usr/bin/codesign --verify --strict "$APP"; then
    FAILED_DIR="$(mktemp -d "$PWD/.Observatory-previous-failed.XXXXXX")" || die "Installed app verification failed. Previous app, if any: $OLD. Do not launch."
    mv "$APP" "$FAILED_DIR/AI Brain Visualiser Developer.app" || die "Cannot isolate failed install. Previous app, if any: $OLD. Do not launch."
    if [[ -n "$OLD" ]]; then
        mv "$OLD" "$APP" || die "Rollback failed; previous app is preserved at $OLD. Do not launch."
    fi
    die "Installed app verification failed; previous app restored if present. Failed app isolated at $FAILED_DIR."
fi
VERIFIED=1
if [[ -n "$OLD" ]]; then
    echo "Previous app preserved at: $OLD"
fi
if [ "${1:-}" = "--no-launch" ]; then
  echo "Built AI Brain Visualiser Developer.app without opening a window."
  exit 0
fi
echo "Opening native app. In the future, double-click AI Brain Visualiser Developer.app."
open "$APP"
