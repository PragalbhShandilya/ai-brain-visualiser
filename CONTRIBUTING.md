# Contributing

AI Brain Visualiser is an open-source local AI usage tracker with a native Apple Silicon macOS app and an experimental Windows/Linux local browser preview. Contributions that improve accuracy, privacy, performance, accessibility or documentation are welcome.

## Report an issue

Use the repository's [issue templates](https://github.com/PragalbhShandilya/ai-brain-visualiser/issues/new/choose) for reproducible bugs or feature proposals. Include the app tag or commit, OS, architecture, Python/browser versions (for the preview), relevant runtime/client versions, and steps using synthetic data. Do not include real prompts, responses, credentials, personal identifiers, local paths or private logs. Report potential vulnerabilities using [SECURITY.md](SECURITY.md), not public issues.

## Where to start

| Source | Responsibility |
|---|---|
| `gemma-monitor.py`, `routed_usage.py` | Loopback monitor/proxy and final reported usage validation |
| `local_inventory.py` | Explicit read-only runtime discovery and server metrics |
| `device_resources.py` | Mac device resource sampling |
| `index.html` | Visualisation, telemetry panels, browser rendering and interaction |
| `Observatory.swift`, `MenuBarMonitor.swift`, `UsageSummary.swift` | Native Mac app shell, lifecycle and menu |
| `Open Observatory.command`, `ci/check-source.sh` | Local source build and deterministic tests |

The [experimental preview branch](https://github.com/PragalbhShandilya/ai-brain-visualiser/tree/experimental/windows-linux) also contains `portable_app.py`, `windows_resources.py`, `linux_resources.py` and `ci/check-portable.py`. Start from the branch matching your target platform.

A quick no-inference smoke check using existing Python 3.9+, from the source directory:

```sh
python3 -B -m unittest -v test_inventory.py test_device_resources.py
```

Good small contributions include additional synthetic response/unknown-metric fixtures or keyboard-accessibility and documentation fixes. Keep the change focused and preserve source-specific reporting.

## Develop and test

1. Fork or clone the source and follow the [local build instructions](README.md#build-and-open-on-your-mac).
2. Make a focused change on a branch; use synthetic fixtures for telemetry and renderer checks.
3. On an Apple Silicon Mac, run `bash ci/check-source.sh`. For native UI changes, also run the relevant [local WebKit fixtures](README.md#verification-for-contributors).
4. Explain the change, checks and any limitations in your pull request. Keep real model inference, private data, new dependencies and release artifacts out of routine tests.

Preserve the distinction between reported token counts and activity-only observations, between device-wide resources and model-attributable estimates, and between illustrative graphics and actual model internals. Unavailable data stays unknown. Any new runtime integration must remain explicit, local-only and privacy-preserving.

See the [MIT license](LICENSE) and [privacy policy](PRIVACY.md).
