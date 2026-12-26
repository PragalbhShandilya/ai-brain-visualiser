# AI Brain Visualiser — Local AI Usage Tracker for Mac

**Know how your local AI is being used.**

A local AI usage tracker and interactive brain visualizer for Apple Silicon Macs. Monitor Ollama model activity, reported token usage, inference speed, Mac resources and estimated AI-related power, all in one native desktop app.

![AI Brain Visualiser on macOS showing the amber interactive visualiser and local AI usage statistics with simulated demonstration data](docs/images/visualiser-demo.png)

*Demonstration using synthetic example metrics. The visualisation indicates observed activity; it does not show actual neural activations. Idle glows are decorative, not inference.* [See Visualiser 2.](docs/images/visualiser-2-demo.png)

## Getting started — source release

**Apple Silicon · macOS 14 or newer · Ollama installed separately**

This is a free MIT-licensed **source release**. A signed, notarized macOS download is planned for later; no downloadable binary is being published yet.

To build and use the application locally:

1. Install or open [Ollama for Mac](https://ollama.com/download/mac) with a locally downloaded model.
2. Install Apple's Xcode Command Line Tools (`xcode-select --install`) and Python 3.9 or later. Make sure `python3` in your terminal is the installed Python.
3. Clone or download this repository, open its folder in Terminal, then run:

   ```sh
   bash "./Open Observatory.command"
   ```

   The developer launcher compiles a native app in that folder and opens it. Future launches can use **AI Brain Visualiser Developer.app** in Finder. The locally compiled developer app uses your installed Python.
4. Choose a verified installed Ollama model. To collect API-reported tokens, follow the **Connect token tracking** section to explicitly connect your compatible client.

The app does not automatically restart Ollama, download models, change global configuration or send prompts.

## What you can track

| Metric | What it means |
|---|---|
| Model activity | Observed routed stream or verified model-runner activity |
| Input / output tokens | Final counts reported for successful, routed requests |
| Throughput | Native evaluation rate, or labelled wall-clock average when native timing is unavailable |
| Sessions & history | Metadata for reported requests and selected model usage |
| CPU, RAM, network | Mac-wide CPU, estimated resident RAM and device receive/send rates |
| Matched runner | CPU and resident memory when a local model's runner can be attributed |
| Estimated AI power | Conditional device-draw uplift above a stable idle baseline; not directly measured model power |

Use **Command-N** to open another view and focus on an observed local routed request. Additional views share the same monitor, not separate agents or model instances. Enable the optional **Show Menu Bar Monitor** from the app menu for a compact summary while the app is running.

Drag, rotate and zoom either visualiser. Path flashes and material motion continue while you rotate. **Full Screen** hides the panels; Escape restores them. Visualiser 1 uses a faceted straight-edge map with angular shortest-path flashes between its rotating concentric shells; Visualiser 2 uses connected curved paths. Decorative idle flashes are separate from monitored activity. The viewer adapts its rendering cadence to observed workload and display timing to reduce its own resource use; this is not a model-speed benchmark.

## Supported models and limitations

- **Ollama:** tracks confirmed, installed local models supported by Ollama. Cloud or ambiguous models are not routed.
- **Other runtimes:** experimental, read-only discovery from a trusted loopback LM Studio or OpenAI-compatible endpoint. Usage tracking and routing are Ollama-only for now.
- **Token counts:** exact where the API reports final usage for a routed request. Other local clients may show activity without counts. Live stream events are not exact token counts.
- **Resources:** CPU, RAM and network are device-wide. RAM is an estimate (active, wired and physical compressor pages). Network rates cover en interfaces, excluding loopback and tunnels. Attributed runner RSS may include shared pages; it is not the model weight or GPU allocation.
- **Power:** estimated incremental device draw is available only when a reliable idle/active comparison is possible. Other workloads may contribute. Device power is shown separately, not wall-socket power.
- **Graphics:** the brain is an illustrative activity visualizer, not an inspection of model internals.

Unavailable or stale measurements are displayed as unknown, not invented values.

## Privacy

Monitoring uses local loopback connections. The app retains session metadata in memory such as counts, timings, model and endpoint, but does not store prompts, responses, reasoning text or packet contents. It does not send activity data to a cloud service.

## Troubleshooting

- **No model detected?** Start Ollama and ensure a model is downloaded locally. The model list refreshes.
- **No token totals?** Use the app's optional token-tracking connection and finish a supported request. A direct client may provide activity only.
- **Resource or power value unavailable?** The app needs valid, fresh readings; it does not fabricate estimates. AI power also needs an appropriate baseline.
- **Local build cannot open?** Check the developer build prerequisites and the exact Terminal error. Report reproducible problems through GitHub Issues without private logs or prompt contents. Do not disable macOS security controls.

## Verification for contributors

Run the deterministic and loopback-fixture tests on an Apple Silicon Mac from the source folder. The manual GitHub source-check workflow runs the same source-only checks; it does not package or publish binaries. The native WebKit fixture requires a local macOS window environment:

```sh
python3 -B -m unittest -v test_inventory.py test_device_resources.py
python3 -B test_monitor.py
python3 -B test_discovery_endpoint.py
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
python3 -B test_runner_cadence.py
python3 -B test-native-ui.py
swiftc MenuBarMonitor.swift TestMenuBarMonitor.swift -framework AppKit -o /tmp/ai-brain-menu-test
/tmp/ai-brain-menu-test
```

For advanced local packaging, a **clean Git checkout**, Apple Silicon macOS, Xcode CLI/SDK and Python 3.14+ are required. `python3 build-release.py` produces a private, ad-hoc-signed, non-notarized beta archive and checksum in `dist/` (not for public distribution). It downloads only the pinned runtime assets, verifies hashes, includes project and third-party notices, and embeds the source commit. To verify that locally built package, run `python3 test-release.py dist/ai-brain-visualiser-3.0.0-beta.17-macos-arm64.zip`. No automatic release publishing or signing enrollment is performed. See [release checklist](RELEASING.md), [privacy](PRIVACY.md) and [security](SECURITY.md).

## Project

Created by **Pragalbh Shandilya**. Released under the [MIT License](LICENSE). Bundled dependencies retain their respective [licenses and notices](third-party-notices/README.md).
