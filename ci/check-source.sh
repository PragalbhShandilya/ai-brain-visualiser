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
"$PYTHON" -B test_ollama_stream_framing.py
"$PYTHON" -B test_ollama_buffered_relay.py
"$PYTHON" -B test_model_aliases.py
"$PYTHON" -B test_power_accuracy.py
"$PYTHON" -B test_discovery_endpoint.py
"$PYTHON" -B test_external_route.py
"$PYTHON" -B test_llama_metrics.py
"$PYTHON" -B test_llama_endpoint.py
swift test_llama_ui.swift
swift test_llama_source.swift
swift test_session_charts.swift
swift test_guided_setup.swift
swift test_connection_diagnostics.swift
"$PYTHON" -B test_responses_coverage.py
swift test_responses_ui.swift
"$PYTHON" -B test_python_resolver.py Observatory.swift
"$PYTHON" -B test_session_export_policy.py
"$PYTHON" -B test_long_session.py
swift test_pause.swift
swift test_node_inspection_reduced.swift
swift test_animation.swift
swift test_shortest.swift
swift test_directional.swift
swift test_focus.swift
swift test_idle.swift
swift test_idle_reduced.swift
swift test_drag_continuous.swift
swift test_retina.swift
swift test_cross_level.swift
swift test_angular.swift
swift test_performance.swift
swift test_motion_time.swift
swift test_ambient_cadence.swift
swift test_combined_pressure.swift
swift test_accuracy_ui.swift
swift test_four_views.swift
"$PYTHON" -B test_runner_cadence.py
"$PYTHON" -B test_accuracy.py
"$PYTHON" -B test_security.py
"$PYTHON" -B test_faults.py
"$PYTHON" -B test_restore_disabled.py
"$PYTHON" -B test_launcher_rollback.py
"$PYTHON" -B test_private_builder_cache.py
D="$(mktemp -d)"
trap 'rm -rf -- "$D"' EXIT
swiftc MenuBarMonitor.swift UsageSummary.swift TestMenuBarMonitor.swift -framework AppKit -o "$D/menu-test"
"$D/menu-test"
swiftc MenuBarMonitor.swift UsageSummary.swift test_accuracy_menu.swift -framework AppKit -o "$D/menu-accuracy"
"$D/menu-accuracy"
swiftc MenuBarMonitor.swift UsageSummary.swift test_redirect.swift -framework AppKit -o "$D/redirect-test"
"$PYTHON" -B test_redirect.py "$D/redirect-test"
swiftc -application-extension -typecheck UsageSummary.swift prototypes/WidgetKit/UsageWidgetShared.swift prototypes/WidgetKit/UsageDesktopWidget.swift
swiftc UsageSummary.swift prototypes/WidgetKit/UsageWidgetShared.swift ci/TestUsageWidget.swift -o "$D/widget-test"
"$D/widget-test"
bash ci/render-usage.sh "$D/previews"
