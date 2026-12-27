# AI Brain Visualiser — Local AI & Ollama Usage Monitor

AI Brain Visualiser is a free, open-source **Ollama token monitor and local LLM activity visualizer**. Track API-reported input/output tokens, separate native prompt processing and generation speed, device CPU/RAM and supported resource metrics while using your existing compatible AI client. Exact token counts require explicit routing; the visualiser does not store conversation text or monitor cloud quotas.

| Platform | Source release | Requirements |
|---|---|---|
| macOS (native, stable) | [Latest stable Mac release](https://github.com/PragalbhShandilya/ai-brain-visualiser/releases/latest) | Apple Silicon, macOS 14+, existing Python 3.9+, Apple Command Line Tools |
| Windows / Linux (experimental local browser preview) | [Source preview](https://github.com/PragalbhShandilya/ai-brain-visualiser/releases/tag/v3.1.0-portable-preview.2) | Existing Python 3.9+ and browser |

Choose **Source code (zip)**; there is no prebuilt installer, paid signing requirement or automatic dependency/model download. Windows reports CPU and RAM where supported; Linux also supports aggregate non-loopback network rates where available. Native Mac menus, export and power/model-process estimates are not included in the browser preview. Hosted Windows/Linux/Mac fixture checks passed; no physical Windows/Linux or actual browser certification.

[Build on your Mac](#build-and-open-on-your-mac) · [Windows/Linux quick start](#windows-and-linux-quick-start) · [Connect token tracking](#connect-token-tracking) · [Menu bar and widget](#menu-bar-and-desktop-widget) · [Contribute](CONTRIBUTING.md)

![AI Brain Visualiser v3.0.2 showing both animated local LLM visualisers and separate sample Ollama prompt and generation metrics](docs/images/visualiser-demo-animated.gif)

*Actual v3.0.2 Mac interface and renderer, 900 × 605 GIF at 50 FPS (8 seconds); sample telemetry only. Activity paths are illustrative, not model internals; idle flashes are decorative.* [Full-resolution 1200 × 806 / 60 FPS video](docs/images/visualiser-demo-60fps.mp4). [Visualiser 1](docs/images/visualiser-demo.png) · [Visualiser 2](docs/images/visualiser-2-demo.png).

## Getting started — source release

**Apple Silicon · macOS 14 or newer · Ollama installed separately for Ollama tracking**

A signed, notarized macOS download is planned for later; the current release builds locally from source.

### Build and open on your Mac

No paid Apple Developer membership, Homebrew or separate Python packages are required. This compiles an app locally from source; it is not a prebuilt download.

1. Open Terminal and run `xcode-select --install` if Apple's [Command Line Tools](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools/) are not already installed. Accept the system installer and wait for it to finish.
2. Check for native Python already installed. Python 3.9+ is required; a supported current version is recommended. Only if missing or unsupported, install it separately from [python.org](https://www.python.org/downloads/macos/). The launcher does not download Python or any packages. Open a fresh Terminal window and check:

   ```sh
   uname -m
   python3 --version
   ```

   Architecture should be `arm64`. Python should report 3.9 or newer.
3. Download **Source code (zip)** from the [latest stable Mac release page](https://github.com/PragalbhShandilya/ai-brain-visualiser/releases/latest), then unzip it into a writable folder such as Documents. Open Terminal, type `cd ` (with a trailing space), drag the extracted folder into Terminal, and press Enter. Run:

   ```sh
   bash "./Open Observatory.command"
   ```

   If you prefer Git, clone the repository, enter the folder and run the same command:

   ```sh
   git clone https://github.com/PragalbhShandilya/ai-brain-visualiser.git
   cd ai-brain-visualiser
   bash "./Open Observatory.command"
   ```

4. The launcher builds and opens **AI Brain Visualiser Developer.app** in that folder. Double-click the app for future launches; keep your installed Python. If Finder cannot find Python, use the official Python installer or a supported Homebrew Python path; do not disable macOS security controls.
5. For Ollama tracking, open your existing Ollama runtime separately and select a model already installed locally. The model list refreshes. Mac resource metrics can appear without a model. For exact API-reported tokens, use **Connect token tracking** and a compatible client.

The first model load or your first model download is handled by your own runtime, not this app. A loaded model may be idle; an unknown count is not zero.

Use the compact **Setup** guide in Usage for runtime, model and usage steps. The native app may indicate that Ollama or LM Studio's GUI is registered/running at window open; that is not API availability or model execution. An absent hint is unknown, including CLI-only installations. Choose an existing runtime and enter its trusted loopback origin to perform a single explicit provider check, or deliberately start llama.cpp server metrics on an already enabled endpoint. Connection diagnostics distinguish unavailable, authentication/redirect/timeout, malformed inventory, reported loading and observed activity without testing inference.

### Windows and Linux quick start

Download and extract the [experimental browser preview source ZIP](https://github.com/PragalbhShandilya/ai-brain-visualiser/releases/tag/v3.1.0-portable-preview.2), not the Mac source. With existing Python 3.9+ installed:

- Windows: double-click **Start Visualiser.cmd** or run `& '.\Start Visualiser.cmd'` in PowerShell. The guarded launcher lists already-installed Python runtimes and rejects Store aliases; it will not install Python.
- Linux: run `sh ./start-visualiser.sh` from the extracted folder.

Keep the terminal open and paste the printed literal loopback URL (normally `http://127.0.0.1:11435/observatory`) into your existing browser. To stop, restore the client endpoint, then press Ctrl+C in the monitor terminal. Closing the browser tab does not stop the monitor. [Full preview instructions and platform limits](https://github.com/PragalbhShandilya/ai-brain-visualiser/blob/v3.1.0-portable-preview.2/README.md#windows-and-linux--experimental-browser-preview).

### Upgrade an existing source build

Quit AI Brain Visualiser and Observatory viewers before an upgrade, so they do not compete for the same loopback monitor port. In your cloned repository:

```sh
git pull --ff-only
bash "./Open Observatory.command"
```

If Git reports a conflict or local changes, stop and preserve them; don't reset the repository. If you downloaded a ZIP, extract the newer source into a separate folder instead. The launcher verifies the staged app before replacing an existing build, keeps a uniquely named previous app backup, and prints its location. Old backups are not deleted automatically.

The app never automatically starts a runtime, downloads model weights or components, installs dependencies, changes global configuration or sends prompts. The advanced private QA builder also fails if its pinned runtime cache is missing rather than downloading components. System build prerequisites and runtimes are separate, user-managed installations.

## What you can track

| Metric | What it means |
|---|---|
| Model activity | Observed routed stream or verified model-runner activity |
| Input / output tokens | Final counts reported for successful, routed requests |
| Throughput | Native generation rate, labelled wall-clock average, or observed live events (not exact counts) |
| Prompt & generation phases | Separate provider-reported native completion rates/durations; no exact live prefill or hang diagnosis |
| Sessions & history | Metadata for reported requests and selected model usage |
| CPU, RAM, network | Mac-wide CPU, estimated resident RAM and device receive/send rates |
| Matched runner | CPU and resident memory when a local model's runner can be attributed |
| Estimated Ollama power | Conditional device-draw uplift above a stable idle baseline for an isolated routed request; not directly measured model power |
| LM Studio (experimental) | Read-only loaded-instance/configuration discovery; optional trusted local-only text-chat route with successful final API-reported counts |
| MLX-LM (experimental) | Advertised model identifiers only; loading, execution and usage unverified |
| llama.cpp (experimental) | Read-only server-level processed counters, active/queued requests and reported average throughput from an explicitly enabled metrics endpoint |

### Resource coverage

| Device metric | Native Mac | Experimental Windows | Experimental Linux |
|---|---|---|---|
| CPU / RAM | Device-wide, RAM estimated | Device-wide on single-group systems; otherwise CPU unavailable / total minus available physical RAM | Kernel-visible aggregate / MemAvailable estimate |
| Network | en* interfaces (virtual interfaces possible) | Unavailable | Non-loopback aggregate; virtual/VPN overlap possible |
| Model runner CPU / RSS | Where attribution is verified | Unavailable | Unavailable |
| Device / Ollama-related power | Conditional readings / isolated incremental estimate | Unavailable | Unavailable |
| GPU utilisation / hardware VRAM | Unavailable | Unavailable | Unavailable |

Ollama may separately report loaded-model `size_vram`; this is provider metadata, not measured hardware GPU allocation or utilisation. Unknown values are not zero. [Native source checks](https://github.com/PragalbhShandilya/ai-brain-visualiser/actions/workflows/source-checks.yml) · [Experimental three-platform release CI](https://github.com/PragalbhShandilya/ai-brain-visualiser/actions/runs/52081345887).

On the native Mac app, use **Command-N** to open another view and focus on an observed local routed request. Additional views share the same monitor, not separate agents or model instances. Enable the optional **Show Menu Bar Monitor** from the app menu for a compact summary while the app is running.

Drag, rotate and zoom either visualiser. Directional path firing and material motion continue while you rotate. Signals travel from the selected source node to destination along true shortest graph paths, with a brief local afterglow. **Full Screen** hides the panels; Escape restores them. Visualiser 1 uses a faceted straight-edge map with direct graph connections between its independently rotating concentric levels; Visualiser 2 uses an intricate connected organic curved map. Both animate directionally along actual edges. Decorative idle flashes are separate from monitored activity. **View > Pause Visualisation** stops continuous drawing in the focused window while usage stays live; manual orbit, zoom and layout changes redraw a static view. Resume Visualisation restores fresh activity. Native Mac windows start active and pause is not persisted. Node inspection holds the camera while material motion continues and activity remains observable. Explicit Pause stops the animation; Reduce Motion continues to suppress automatic material movement. The viewer adapts its rendering cadence to observed workload and display timing. Large-zoom Visualiser 1 avoids drawing geometry completely outside the viewport, while preserving the graph and appearance. Fresh selected llama.cpp processing can also trigger measured whole-Mac CPU-pressure pacing; it is not server-specific CPU attribution. In an isolated synthetic six-second renderer fixture, explicit pause/hidden state eliminated recurring draws (versus 180 idle or 360 active draws before pausing), while visible paused telemetry continued. This is a draw-count measurement, not a whole-app CPU, power or model-speed benchmark.

## Connect token tracking

| Client or runtime | What can be monitored |
|---|---|
| Ollama, explicit local token route | Final reported usage for successful compatible requests |
| Ollama direct / existing Codex Desktop chat | Attributable runner activity on Mac where available; no automatic rerouting or exact counts |
| Codex CLI | Experimental explicit local base URL, separate CLI session |
| Other compatible clients | Explicit custom local base URL and supported request/response format |
| LM Studio | Experimental loaded-instance discovery; separate opt-in trusted local text-chat counts (no automatic GUI brain/activity tracking) |
| llama.cpp | [Opt-in /metrics](#experimental-llamacpp-server-metrics): server processed input (excluding cached), output, active/queued and average throughput; per-request/model and billed usage unknown |
| MLX-LM | Read-only advertised model inventory; no token routing |

```text
Direct: client → Ollama (11434)
Routed: client → local monitor (11435) → Ollama (11434)
```

**Privacy:** The optional route relays request/response bytes transiently and retains only session metadata in memory. Keep both endpoints trusted and local; the app cannot verify the upstream runtime’s offline settings. [Privacy](PRIVACY.md) · [Security](SECURITY.md) · [Source tests](ci/check-source.sh).

Select a confirmed installed Ollama model and open **Connect token tracking** in the Usage panel. Copy the command for your client and keep the visualiser open. For example, if `qwen2.5:7b` is already installed and selected:

```sh
OLLAMA_HOST=http://127.0.0.1:11435 ollama run qwen2.5:7b
```

On Windows PowerShell, open a separate terminal for the client and use the same already-installed selected tag:

```powershell
$env:OLLAMA_HOST = "http://127.0.0.1:11435"
ollama run qwen2.5:7b
```

Close that separate terminal after use to discard the scoped environment variable.

For a compatible Codex CLI version, the app also shows an experimental base-URL override:

```sh
CODEX_OSS_BASE_URL=http://127.0.0.1:11435/v1 codex --oss --local-provider ollama -m qwen2.5:7b
```

Replace the example model tag with your selected model. This starts a separate local CLI chat, not an existing Codex desktop conversation. The Codex override is experimental and may change; if your CLI version documents `--no-daemon`, you can add it to this command to avoid reusing a managed daemon environment. Only clients with explicit base-URL configuration can use this connection. An existing ChatGPT/Codex desktop chat is not automatically rerouted; direct desktop activity may be observed, but exact counts are available only through compatible explicit routes. Ollama's default upstream port is 11434; the visualiser's opt-in local route is 11435, with `/v1` for compatible clients. On macOS/Linux the inline environment variables apply only to the launched command. On Windows they apply to the dedicated terminal. Quit the routed client, restore any manually changed client base URL to its original value, and close the dedicated Windows terminal before stopping the visualiser. No global settings need changing. Never expose the loopback endpoint to another network.

After a successful, compatible routed request finishes, the API-reported input/output counts appear. Direct clients may show observed activity but no counts, and live stream events are not exact tokens. A dash means unknown, never zero. Earlier requests aren't imported retroactively; the app's memory-only session totals reset when it quits.

## Supported models and limitations

- **Ollama:** tracks confirmed, installed local models supported by Ollama. Cloud or ambiguous models are not routed.
- **Other runtimes:** experimental, read-only discovery from trusted loopback LM Studio, MLX-LM and OpenAI-compatible endpoints. LM Studio reports loaded instances and configured model context, not generation or actual context usage. MLX-LM and compatible inventories advertise IDs but do not establish loading or activity. Optional llama.cpp metrics are server-level only. Ollama history and primary usage remain Ollama-only. Explicit LM Studio text-chat routing has a separate experimental aggregate. The primary brain view can explicitly switch to observed llama.cpp server activity.
- **Token counts:** exact where the API reports final usage for a routed request. Other local clients may show activity without counts. Live stream events are not exact token counts. Responses API totals cover all compatible clients, with reported-field coverage shown when incomplete. Codex is identified only by the client’s self-reported product label, not authenticated identity.
- **Resources:** CPU, RAM and network are device-wide. RAM is an estimate (active, wired and physical compressor pages). Network rates cover en interfaces, excluding loopback and tunnels. Attributed runner RSS may include shared pages; it is not the model weight or GPU allocation.
- **Power:** estimated Ollama-related incremental device draw is available only for a fresh, isolated, verified routed request and reliable idle/active comparison. An ambiguous running inventory, competing request, changed model identity, sensor gap or charging suppresses the estimate. Direct and llama.cpp activity are not attributed as model watts. Other workloads may contribute. Device power is shown separately, not wall-socket power.
- **Graphics:** the brain is an illustrative activity visualizer, not an inspection of model internals.

Unavailable or stale measurements are displayed as unknown, not invented values.

## Optional session charts and Mac windowless monitoring

First time? **Quick tour** highlights five real controls to walk through setup, a model, connection commands, metrics and visual controls. Copy commands explicitly and run them yourself; nothing is executed by the guide. Skip dismisses the offer for this local app profile; **Help** replays it.

![Actual native setup walkthrough highlights the real Setup control (sample data)](docs/images/tutorial-setup.png)

[Connection step](docs/images/tutorial-connect.png) · [Metrics step](docs/images/tutorial-metrics.png).

Choose **Session charts** in the primary visualiser for up to 10 minutes of numeric observations at five-second resolution. The charts distinguish selected Ollama reported totals/count coverage, native eval and wall completion rates, whole-Mac estimated RAM, and estimated Ollama incremental energy only during valid covered adjacent sensor intervals. Optional llama.cpp charts remain separate server aggregates. Unavailable intervals are gaps, not zeros. The charts use existing live samples and bounded memory only; they add no polling or animation loops, and do not include LM Studio's separate route aggregate.

On the native Mac app, after enabling **Show Menu Bar Monitor**, explicitly select **Keep Monitoring After Last Window Closes** in its menu to keep the same owned local monitor running without a visualiser window. OFF by default each launch. The menu remains Ollama-scoped (device resources remain whole Mac), and can reopen the app. Choose Quit, or turn off/hide the monitor while windowless, to stop it. No background daemon, login item, or hidden animated window is created.

### Menu bar and desktop widget

**Native Mac menu (v3.0.2).** Choose **AI Brain Visualiser > Show Menu Bar Monitor** and click the transparent brain icon in the macOS menu bar. The icon adapts to light and dark appearances. Click outside the transient popover, press Escape or click the icon again to dismiss it; monitoring continues.

![Native menu panel with synthetic streaming and idle examples in dark and light appearance](docs/images/menu-bar-preview.png)

The two totals count reported input and output tokens for the selected model. The bar shows their proportions only when every routed completion reported both counts and both totals are positive. A dash means unknown. Stream events per second describe ongoing progress. The last completed rate uses native timing when available and otherwise shows a wall-clock average. Separate **Last prompt** and **Last generation** rates come from the latest successful matched native Ollama completion: reported input/output token count divided by its corresponding evaluation duration. The prompt rate can be affected by caching; it is not a live or independently measured uncached-prefill rate. Before first output, the request may be queued, loading, or evaluating its prompt. The monitor cannot diagnose a hang or distinguish those waiting phases from the stream alone. Compatible routes do not provide these native phase metrics. CPU, RAM and network cover the entire Mac. Estimated uplift is extra device power above idle during eligible Ollama activity. Other workloads can contribute.

**Desktop widgets are source prototypes only.** Both sizes show a timestamped Ollama snapshot. The medium layout adds separate native prompt/generation rates, throughput and Mac resources. The app does not install a widget or write snapshots.

![Small and medium WidgetKit source previews showing the same sample data at matching heights](docs/images/desktop-widget-prototype.png)

*Both previews use synthetic data rendered from the SwiftUI views. The surrounding menu commands and system desktop are omitted.* [Render the previews and review packaging requirements](prototypes/WidgetKit/README.md).

## Experimental LM Studio text-chat token tracking

Opt in only with your own already-running, trusted exclusively local LM Studio server (native v1 inventory and modern compatible streaming usage support required). **Disable LM Link and JIT loading yourself before enabling.** The app never downloads models/components or starts another runtime. It does not change or independently verify these provider settings; a loopback URL alone is not proof that the server executes locally. Never enable this route for a remote/linked service.

1. In **Other runtimes**, in the LM Studio token routing panel, enter the separate fixed server's HTTP loopback origin and exact already-loaded instance identifier (not a downloaded model listing). Confirm the local-only settings and select **Enable text-chat route**.
2. A separate client that permits an unauthenticated custom OpenAI-compatible base URL can use the displayed `http://127.0.0.1:11435/lmstudio/v1` (or the app's actual port). Send the exact loaded identifier to `/chat/completions`; only single-choice plain-text messages are accepted. No tools, integrations, images, stateful Responses routes, extra provider settings, or credentials are forwarded. No existing client is changed.
3. For streaming, explicitly request `stream_options: {"include_usage": true}` in your client if supported. The app forwards the request and response unchanged, and counts only final reported usage on a valid completed response matching the selected identifier. Missing counts stay unavailable; failed, truncated, canceled and mismatched responses do not contribute. Final counts may include provider-reported formatting/reasoning tokens; they are not independently tokenized.
4. Disable the route after use. While enabled, the selected server/model is fixed; an active request must finish before changing/disabling. Restart or enabling a new route starts a fresh in-memory aggregate. These counts are separate from Ollama history, brain, power, export and llama.cpp server metrics.

The app verifies the exact loaded instance and reported native model key/format against both [native model inventory](https://lmstudio.ai/docs/developer/rest/list) and compatible model listings before forwarding (not a cryptographic weights identity). It does not start the server, download/load a model, perform an automatic inference request or follow a redirect. The upstream provider controls its own runtime behavior, and the app cannot enforce your offline settings. See [LM Link](https://lmstudio.ai/docs/developer/core/lmlink), [loaded model identifiers](https://lmstudio.ai/docs/cli/local-models/load) and [server settings](https://lmstudio.ai/docs/developer/core/server/settings).

## Experimental LM Studio and MLX-LM inventory

Choose **LM Studio** or **MLX-LM** under Other runtimes, enter an explicit HTTP loopback origin for your own already-running trusted local server, and select **Discover models**. This is a deliberate one-shot query, not a scan or automatic startup. LM Studio uses its documented [native models endpoint](https://lmstudio.ai/docs/developer/rest/list), showing reported model kind, format, size, maximum context and configured loaded-instance context with coverage when available. These are model/configuration facts, not RAM allocations, live token use, concurrency, or generation.

MLX-LM uses the documented [OpenAI-compatible model list](https://github.com/ml-explore/mlx-lm/blob/main/mlx_lm/SERVER.md). It shows only advertised safe model IDs: local execution, loading, activity and usage remain unverified. No external runtime logs, credentials, model paths or prompt text are retained. MLX-LM routing is not enabled: advertised cached models do not establish loading or prevent model downloads. Optional llama.cpp aggregate metrics are separate.

## Experimental llama.cpp server metrics

If your own trusted local llama.cpp server already exposes its [optional `/metrics` exporter](https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md#get-metrics-prometheus-compatible-metrics-exporter), choose **llama.cpp metrics** under Other runtimes, enter its explicit HTTP loopback origin (for example `http://127.0.0.1:8080`), and select **Start metrics**. Stop metrics whenever you finish; changing origin or provider stops the poll. Hidden windows pause polling and resume with a fresh baseline.

Use **Visualise server** after starting metrics to explicitly switch the primary brain to fresh reported server activity (processing, queued, idle, paused or unavailable). The source label remains visible in Full Screen. **Visualise Ollama** returns to the default source; stopping metrics also returns to Ollama. This source is illustrative and aggregate, not per-agent or per-model. Ollama request history, reported tokens, timeline, secondary request views, estimated Ollama power and menu bar totals remain separate.

The panel shows server processed input (excluding cached input) and output since a fresh baseline, active/queued requests and reported server-average generation speed. It is not per-model, per-request, billed or full prompt-token usage. The first sample, a counter reset, a sampling gap or reconnect establishes a fresh baseline; differences are unavailable until the next valid adjacent sample. A genuine unchanged counter then appears as zero. The app does not enable metrics, start a server, load models, send inference, scan ports or query request slots. Authenticated, router configurations requiring a model query, and unavailable metrics are not supported. Use only a trusted loopback endpoint; the server's model execution locality is not independently verified.

## Export a session summary (native Mac only)

In the primary window, **File > Export Session Summary…** captures current reported aggregate usage and coverage in a JSON file only when you choose a destination and confirm Save. The Ollama section is the selected model's observed session, without its identity; it includes only successful routed final counts and reporting coverage (null = unknown; zero = reported zero), request totals and connection status. An explicitly monitored fresh llama.cpp source appears separately as server-level processed counts since baseline, never combined with Ollama tokens. No model names, request IDs/history, raw text, endpoint or credentials are exported. Nothing is automatically saved.

## Privacy

Monitoring uses local loopback connections. The app retains session metadata in memory such as counts, timings, model and endpoint. An explicitly routed request relays its payload to your chosen existing local provider, without retaining prompts, responses, reasoning text or packet contents. It does not send activity data to a cloud service; a provider’s execution locality is not independently verified. [Privacy details](PRIVACY.md).

## Troubleshooting

- **No model detected?** Start Ollama and run `ollama list` in Terminal to check that a local model is installed. The model inventory refreshes; cloud and ambiguous identities are excluded. Avoid starting a second Ollama server.
- **No token totals?** Use the app's optional token-tracking connection and finish a supported request. A direct client may provide activity only.
- **Ollama responded, but inventory unavailable?** The local server is reachable but did not provide usable model status. Exact routing requires the installed and loaded inventories. Check the runtime and try again; the app does not start or repair it automatically.
- **Other runtime unavailable?** Use an already-running trusted server and its exact HTTP loopback origin (for example, `http://127.0.0.1:1234` for LM Studio or `http://127.0.0.1:8080` for llama.cpp if configured that way). These are examples, not discovery scans. An auth denial is unsupported; no credentials are accepted. A redirect or malformed response is refused. For llama.cpp, `/metrics` must already be enabled, and model-query/router mode is unsupported.
- **LM Studio route refused?** In LM Studio, verify the exact already-loaded instance identifier and local-only/JIT/LM Link settings, then try **Discover models** on that same explicit origin. Discovery/loaded status is not proof of active generation or locality. A failed route check does not imply that the model is unloaded; the identity might be unverified or unreachable.
- **Monitor port already in use?** Quit existing AI Brain Visualiser/Observatory windows and reopen one app. Do not kill an unfamiliar process or expose port 11435 externally.
- **Keyboard control:** Tab to focus the visualiser. Arrow keys orbit; plus/minus zoom; 0 resets zoom; Enter or Space selects a schematic node near the centre; Shift+arrows follow visible connected links. Escape clears inspection, stops manual momentum or restores panels; automatic orbit may resume. Command-N opens a new view; Command-W closes the focused view.
- **Resource or power value unavailable?** The app needs valid, fresh readings; it does not fabricate estimates. AI power also needs an appropriate baseline.
- **Local build cannot open?** Check the developer build prerequisites and the exact Terminal error. Report reproducible problems through [GitHub Issues](https://github.com/PragalbhShandilya/ai-brain-visualiser/issues) using the issue template. Do not share private logs, prompts, keys, account identifiers or local paths. Do not disable macOS security controls.

For reproducible issues, include the source tag/commit, macOS version, Apple Silicon chip, Python and Ollama/client versions, and brief synthetic steps. Read [SECURITY](SECURITY.md) before reporting vulnerabilities.

## Verification for contributors

For renderer comparisons, use `swift test_pixel_parity.swift PATH/TO/index.html` and `swift benchmark_viewport.swift PATH/TO/index.html` on two source revisions, in the same environment. The former outputs deterministic canvas pixel hashes; timings in the latter are synthetic renderer submission/readback, not LLM throughput or device power.

Run the deterministic and loopback-fixture tests on an Apple Silicon Mac from the source folder. The GitHub source-check workflow runs deterministic checks on public main-branch pushes and pull requests targeting main, with a manual run option. It does not package or publish binaries. The native WebKit fixtures (`test-native-ui.py`, `test_llama_webkit.swift`, `test_llama_source_webkit.swift`, `test_llama_multi_webkit.swift`, `test_power_scope_webkit.swift`, `test_session_export_webkit.swift`, `test_pause_webkit.swift`, `test_node_inspection_webkit.swift` and `test_token_count_fit.swift`) require a local macOS window environment; they are not included in the hosted source-only workflow:

```sh
python3 -B -m unittest -v test_inventory.py test_device_resources.py
python3 -B test_monitor.py
python3 -B test_model_aliases.py
python3 -B test_discovery_endpoint.py
python3 -B test_llama_metrics.py
python3 -B test_llama_endpoint.py
swift test_llama_ui.swift
swift test_llama_source.swift
swift test_llama_webkit.swift
swift test_llama_source_webkit.swift
swift test_llama_multi_webkit.swift
swift test_power_scope_webkit.swift
python3 -B test_session_export_policy.py
swift test_session_export_webkit.swift
python3 -B test_long_session.py
swift test_pause.swift
swift test_pause_webkit.swift
swift test_node_inspection_reduced.swift
swift test_node_inspection_webkit.swift
swift test_token_count_fit.swift index.html
python3 -B test_power_accuracy.py
python3 -B test_responses_coverage.py
swift test_responses_ui.swift
python3 -B test_python_resolver.py Observatory.swift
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
swift test_motion_time.swift
swift test_ambient_cadence.swift
swift test_combined_pressure.swift
swift test_accuracy_ui.swift
swift test_four_views.swift
python3 -B test_runner_cadence.py
python3 -B test_accuracy.py
python3 -B test_security.py
python3 -B test_faults.py
python3 -B test_restore_disabled.py
python3 -B test_launcher_rollback.py
python3 -B test-native-ui.py
swiftc MenuBarMonitor.swift UsageSummary.swift TestMenuBarMonitor.swift -framework AppKit -o /tmp/ai-brain-menu-test
/tmp/ai-brain-menu-test
```

For advanced private packaging and release-manager verification, see [release checklist](RELEASING.md). No prebuilt binary is available through this source release. See [privacy](PRIVACY.md) and [security](SECURITY.md).

## Project

Created by **Pragalbh Shandilya**. Released under the [MIT License](LICENSE). Bundled dependencies retain their respective [licenses and notices](third-party-notices/README.md).
