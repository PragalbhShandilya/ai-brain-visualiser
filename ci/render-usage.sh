#!/bin/bash
# Render the production menu panel and prototype widget content offscreen.
set -euo pipefail
if [[ $# -ne 1 ]]; then echo "Supply an output folder" >&2; exit 1; fi
mkdir -p "$1"
out="$(cd "$1" && pwd)"
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf -- "$temp"' EXIT
swiftc -target arm64-apple-macos14.0 -D USAGE_PREVIEW MenuBarMonitor.swift UsageSummary.swift \
    prototypes/WidgetKit/UsageWidgetShared.swift prototypes/WidgetKit/UsageDesktopWidget.swift \
    ci/UsagePreview.swift -o "$temp/preview"
"$temp/preview" "$out"
