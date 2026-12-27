# Desktop WidgetKit prototype

**Source only.** The macOS app has no widget extension or snapshot publisher. Building the app leaves the desktop and App Groups untouched.

The small widget shows the selected Ollama model, activity at capture, reported input and output tokens, and how many routed completions reported both counts. The medium size adds throughput, Mac CPU, estimated RAM and estimated extra Mac power above idle. A clock marks the capture time. Missing, stopped, future-dated and expired snapshots hide usage. WidgetKit schedules an expiry entry at five minutes and controls actual delivery.

## Preview without installing

From the repository root on Apple Silicon with macOS 14+ and Command Line Tools, run `bash ci/render-usage.sh /tmp/ai-brain-previews`. It renders the menu and both widget sizes offscreen with synthetic data. The preview shell supplies a background in place of the desktop. The small and medium samples measure 158 × 158 and 338 × 158 points. A third image exercises expiration, a long model name, partial coverage and a reported zero at 150 × 150 and 320 × 150.

## Before shipping

- Include [UsageSummary.swift](../../UsageSummary.swift) in both targets. The extension also needs both Swift files in this folder. The v2 prototype uses structured display fields in `usage-widget-v2.json`. It ignores the earlier experimental free-form v1 file.
- Provision the same App Group for both signed targets and supply `UsageWidgetAppGroupID`. Obtain explicit opt-in before publishing an atomic snapshot. Only include sanitized display metadata from the owned monitor. Exclude conversations, raw payloads, endpoints, IDs, model paths and digests. Clear the snapshot on opt-out and shutdown.
- Register and restrict the host action to `aibrainvisualiser://open`. The widget makes no network requests, starts no inference and adds no login item.
- Verify App Group access, opt-out, expiry, deep links, VoiceOver, both sizes and system tinting on a physical Mac. Validate the extension, nested signing, notarization and Gatekeeper before distribution.
