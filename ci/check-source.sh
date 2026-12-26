#!/bin/bash
# Source-only verification on an Apple Silicon Mac. No binary packaging, upload or inference.
set -euo pipefail
cd "$(dirname "$0")/.."
test "$(uname -s)" = Darwin
test "$(uname -m)" = arm64
PYTHON="${PYTHON:-python3}"
"$PYTHON" -c 'import sys;assert sys.version_info >= (3,9)'
"$PYTHON" -B -m unittest -v test_inventory.py test_device_resources.py
"$PYTHON" -B test_monitor.py
"$PYTHON" -B test_discovery_endpoint.py
swift test_animation.swift
swift test_shortest.swift
swift test_focus.swift
swift test_idle.swift
swift test_idle_reduced.swift
swift test_drag_continuous.swift
swift test_retina.swift
swift test_cross_level.swift
swift test_angular.swift
swift test_performance.swift
"$PYTHON" -B test_runner_cadence.py
D="$(mktemp -d)"
trap 'rm -rf -- "$D"' EXIT
swiftc MenuBarMonitor.swift TestMenuBarMonitor.swift -framework AppKit -o "$D/menu-test"
"$D/menu-test"
swiftc -typecheck prototypes/WidgetKit/UsageWidgetShared.swift prototypes/WidgetKit/UsageDesktopWidget.swift
