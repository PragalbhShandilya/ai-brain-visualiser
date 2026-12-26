> Template for a future verified signed binary release. No binary is published for the current source-only launch. Do not publish these placeholders.

# AI Brain Visualiser — [VERSION]

A native local AI usage tracker for Apple Silicon Macs, built by Pragalbh Shandilya.

## Download

- macOS 14+ / Apple Silicon (arm64): [VERSIONED_MACOS_ARM64_ARCHIVE]
- SHA-256: [MATCHING_SHA256_FILE]
- Signing/notarization: [VERIFIED ACTUAL STATUS]
- This is [BETA OR STABLE], [specific tested macOS versions / limitations].

## Highlights

- Local Ollama model discovery and activity visualisation in two interactive modes.
- Explicit opt-in token tracking with API-reported session counts and inference timing.
- Mac CPU, estimated RAM, interface receive/send rates and available power estimates.
- Independent multi-window views and read-only focus on verified routed requests.
- Optional menu bar monitor.
- Expanded, compact usage sections; 100% zoom fits the window and Full Screen hides panels.

## Important limitations

Exact token telemetry requires a compatible routed Ollama request with reported final usage. Runner detection is activity-only. Other runtime discovery is experimental and does not monitor their usage. Resource metrics are device-wide, except specifically attributable runner CPU/RSS. Estimated AI-related power is conditional and not a per-model electrical measurement. The visualisation is illustrative.

The app uses local loopback and does not retain prompt or response text. Ollama and models are installed separately; the packaged runtime is included.

## Verify your download

Compare the SHA-256 of the downloaded archive with the published checksum using a trusted macOS checksum tool, e.g. `shasum -a 256 <ARCHIVE>`. No Gatekeeper bypass is recommended. Do not imply Apple signing, notarization or a clean-machine test unless verified.

## Build verification (release manager)

Fill with actual results from the exact artifact: [source commit], [checksum], [artifact bytes], [monitor and UI tests], [fresh-host testing], [signing/notarization status]. Do not mark unrun checks as passed.
