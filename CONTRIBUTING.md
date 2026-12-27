# Contributing

AI Brain Visualiser is an open-source local AI usage tracker for Apple Silicon macOS. Contributions that improve accuracy, privacy, performance, accessibility or documentation are welcome.

## Report an issue

Use the repository's [issue templates](https://github.com/PragalbhShandilya/ai-brain-visualiser/issues/new/choose) for reproducible bugs or feature proposals. Include the app tag or commit, macOS and Apple Silicon version, relevant runtime/client versions, and steps using synthetic data. Do not include real prompts, responses, credentials, personal identifiers, local paths or private logs. Report potential vulnerabilities using [SECURITY.md](SECURITY.md), not public issues.

## Develop and test

1. Fork or clone the source and follow the [local build instructions](README.md#build-and-open-on-your-mac).
2. Make a focused change on a branch; use synthetic fixtures for telemetry and renderer checks.
3. On an Apple Silicon Mac, run `bash ci/check-source.sh`. For native UI changes, also run the relevant [local WebKit fixtures](README.md#verification-for-contributors).
4. Explain the change, checks and any limitations in your pull request. Keep real model inference, private data, new dependencies and release artifacts out of routine tests.

Preserve the distinction between reported token counts and activity-only observations, between device-wide resources and model-attributable estimates, and between illustrative graphics and actual model internals. Unavailable data stays unknown. Any new runtime integration must remain explicit, local-only and privacy-preserving.

See the [MIT license](LICENSE) and [privacy policy](PRIVACY.md).

For experimental Windows/Linux browser-preview issues, include preview tag, OS and architecture, Python/browser versions, and a minimal synthetic reproduction. No credentials, private paths, prompt text, conversation log or screenshots with sensitive details. State whether the issue occurs in the foreground launcher, browser UI or an explicitly configured local provider.
