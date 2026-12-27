# Release and verification checklist

The MIT source is public. No signed prebuilt application download exists yet. Keep any binary download CTA pending until a verified, signed release.

## Source-only release

- Use the clean public source history and point the GitHub release tag (stable only after exact hosted Apple Silicon CI and local native/source archive gates pass) at the exact fully tested commit. GitHub provides its automatic Source code (zip) and Source code (tar.gz) archives. Do not attach the ad-hoc-signed QA ZIP or any application binary.
- Build from an extracted archive without `.git` using `bash "./Open Observatory.command" --no-launch` in a disposable folder, verify the native app, and run an isolated smoke test. Validate first build, staging and rollback failure fixtures.
- Include the Apple Silicon/macOS 14+, free Command Line Tools and native Python 3.9+ prerequisites. No Developer ID is needed to compile the local developer app. Ollama and a local model are installed separately. Explain exact token-count coverage and illustrative graphics.

## Advanced private packaging

This is release-manager QA only, not the beginner install path. A clean Git checkout, Apple Silicon macOS, Xcode CLI/SDK and Python 3.14+ are required. `python3 build-release.py` uses only already available pinned runtime assets in the local private cache (fails if missing, no automatic download), verifies their checksums, includes project and third-party licenses, embeds exact source hashes and the source commit, and creates a local ad-hoc-signed ZIP plus checksum under `dist/`. Run `python3 test-release.py dist/<versioned-archive>.zip` to verify it locally. Do not publish this ad-hoc archive.

## Future signed binary release

- Confirm creator credit, project MIT license, third-party notices, redistribution rights and branding review.
- Maintain a clean source-only public repository; no original private history, notes, credentials, local paths, model weights, usage logs or cached build artifacts.
- Check runtime lock hashes and publisher assets. Include project MIT license, matching upstream license notices, pinned runtime provenance and manifest.
- Run test_monitor.py, test_animation.swift, TestMenuBarMonitor.swift and native test_layout.swift against a test-only local monitor on an isolated port. Do not submit live inference automatically.
- Build clean committed arm64 macOS 14+ source. Use test-release.py to verify ZIP SHA-256, signed bundle source hashes, relocatable runtime, absent/available/cloud/ambiguous models, occupied port and no inference. Optional --real-ollama is read-only.
- Obtain approved Developer ID identity and hardened runtime configuration, sign nested code and notarize/staple the distribution. Test Gatekeeper/quarantine on a clean physical Mac with and without Ollama; do not bypass security controls.
- Visibly test explicit menu-bar enable/hide/restore, app quit, responsive window and keyboard accessibility. Desktop WidgetKit is not shipped; any future extension requires provisioned shared group, signing and testing.
- Only after approval and verified results publish a clean repository and stable release asset such as AI-Brain-Visualiser-macOS-arm64.zip, checksum, supported OS/architecture and release notes. Update README with a real verified latest-release URL.

## Experimental Windows/Linux browser-preview source release

Keep the preview on its own experimental branch, not stable Mac main/tag. Use a prerelease source tag only after the exact Windows, Linux and Apple Silicon Mac hosted CI matrix succeeds plus independent local fixture review. Publish only GitHub-generated source ZIP/tar.gz. No native installer, signing, paid identity, model or dependency downloads, physical-device certification or binary artifacts. Document manual existing Python/browser prerequisites, terminal Ctrl+C lifecycle, platform-specific metrics and unavailable native features.
