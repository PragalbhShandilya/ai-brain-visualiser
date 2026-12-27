# Changes

## 3.1.0-portable-preview.2 — guided browser monitoring

- Five-step interactive first-run walkthrough highlights existing Setup, model selection, explicit client connection, genuine usage state and Compact view. Back, Next, Skip, Escape and Help replay; only local dismissal preference saved. No provider/model execution or install/download CTAs.
- Compact browser dashboard with matching native menu usage hierarchy, light/dark appearance, reported token coverage, separate native prompt/output rates, labeled live events and available device resources. Compact pauses canvas work, not telemetry; this is not a native tray or desktop widget.
- Native Ollama completion reports expose separate prompt and output timing/rates only when valid counts and durations are supplied. Compatible API final counts stay distinct; absent timing stays unavailable. Waiting may include queue, model load or prompt evaluation.
- Source-only Windows/Linux/macOS browser preview: no package or model downloads, no automatic runtime startup, no paid identity or binary installer. Automated source/fixture checks do not certify physical Windows/Linux browser performance.

## 3.1.0-portable-preview.1 — experimental Windows/Linux source preview

- Dependency-free foreground browser companion using the existing local monitor and renderer, already-installed Python 3.9+, exact canonical loopback URL and explicit terminal lifecycle. Windows launcher lists only pre-existing runtimes and disables install-on-demand; no browser or provider starts automatically.
- Platform-aware device counters: Windows single-group CPU and physical RAM; Linux kernel-visible CPU, approximate RAM and non-loopback interface rates. Unavailable power/runner/GPU/Windows network stay unknown.
- Browser-only Pause/Resume and visibility throttling, no native menus, export, GUI hints or automatic stored-model restoration. Stable native Mac v3.0.1 remains unchanged. Source-only experimental hosted CI; physical Windows/Linux devices not tested.

## 3.0.1 — intricate maps and directional graph firing

- Visualiser 1 uses direct straight graph edges between concentric levels, with denser real branching junctions and cross-level routing. Visualiser 2 adds intricate organic connections without isolated decorative tracks.
- Both maps now propagate an electrical front along the selected exact shortest path, with distance-based local illumination, branch timing and analytic afterglow. Reduced-motion, pause, hidden-view behavior and telemetry scope remain unchanged; the animation is illustrative, not actual neural activation.

## 3.0.0 — source release: guided local setup and telemetry reliability

- Compact first-run setup guide distinguishes a registered/running GUI app, actual API inventory, model readiness and reported usage. Positive native hints for known Ollama and LM Studio bundle identities appear only at primary window load; no app/process launch, extra provider scans, automatic requests or downloads. Editable provider port suggestions never start a runtime.
- Connection diagnostics use existing read-only status results and explicit user-selected provider checks, distinguish unavailable/unknown/reported loading and usage, and explain unsupported endpoints/auth, timeouts and malformed results without leaking raw backend errors. Beginner source build and troubleshooting instructions clarified.
- Power attribution captures request/model/eligibility before sensor acquisition; workload-transition samples cannot enter a different request's median or idle baseline. Whole-device readings age from the start of acquisition.
- Ollama streaming completion requires complete declared transfer framing and valid protocol terminal/error events before usage is committed; malformed/truncated responses cannot contribute exact counts. Non-stream responses are relayed in bounded chunks; oversized bodies remain uncounted.

## 3.0.0 beta.28 — explicit runtime usage, session charts and windowless menu monitoring

- Experimental LM Studio compatible single-choice text-chat route, explicitly configured by the user for a trusted local-only server with LM Link and JIT loading disabled. Exact loaded instance, native model key/format and compatible inventory rechecked before every request; no automatic startup/loading, settings edits, credentials, tools or redirects. Valid terminal API reports only, with unknown/zero/failed coverage, separate aggregate. External locality cannot be independently verified; MLX-LM remains discovery-only because advertised cached IDs do not guarantee preloaded/offline execution.
- Optional primary-window memory-only session charts for selected Ollama report totals/coverage, completion rates, whole-Mac RAM, estimated Ollama energy over valid covered adjacent intervals; optional llama.cpp server charts separate. Bounded 120 five-second samples, gaps for unavailable metrics, no extra polling, animation loops or disk history. LM Studio aggregate is separate, not charted.
- Optional menu-bar monitor setting to keep the app-owned monitor alive after closing the last window, disabled by default and session-only; no hidden visualiser window, separate daemon or login item. Reopen creates a primary window; disabling monitoring or choosing Quit when windowless stops the app-owned child. Menu stats remain Ollama-scoped; device figures remain whole Mac.

## 3.0.0 beta.27 — runtime inventory and rendering efficiency

- Dedicated read-only MLX-LM advertised model discovery and allowlisted LM Studio native model format/type, reported size, maximum context and loaded configured-context range/coverage. Generation, exact usage and execution locality stay unknown; no external model routing, startup, scan or log access.
- Ollama conflicting name/model aliases fail closed across both inventories and the final routing recheck; equal aliases and single-field compatibility preserved.
- Reused renderer depth buffers and static trigonometry, reduced transient quaternion arrays, and skipped completely offscreen straight Visualiser 1 geometry at large zoom with a conservative margin. Exact pixel parity across both styles, active/idle, three zooms, three poses and node inspection in 36 synthetic offscreen samples. Fresh explicitly selected llama.cpp processing now also participates in measured whole-Mac CPU-pressure pacing; queued, idle, stale or unselected server state does not. These changes reduce draw work, not a measured device CPU/RAM/watts or LLM throughput claim.

## 3.0.0 beta.26 — compact readability and accessible node inspection

- Complete long token counts stay readable in compact windows, rather than ellipsizing, with existing theme and layout preserved.
- Node inspection holds the camera while material motion and activity flashes continue. Enter/Space selects a nearby node, Shift+arrows traverse actual visible graph links, Escape clears inspection; explicit Pause and Reduce Motion remain respected. No extra visible controls.
- Offscreen tests verify both visualisers at 480×560 and 1200×850, connected keyboard navigation, moving material and stable inspection camera, source/pause/reduced-motion and two-window independence.

## 3.0.0 beta.25 — optional visual pause

- Native View menu pauses or resumes continuous canvas animation per focused owned window, default active; telemetry and usage export remain current, manual orbit/zoom/mode/resize gives a static redraw, resume observes fresh progress without replay. No persistent setting or visible control added.
- Reproducible 4,000-request mixed native/compatible synthetic stress fixture validates aggregate/final counts, scope and recent history for fixed model identities without storing any state. One bounded history per distinct observed identity is retained only in memory; not a universal memory bound.

## 3.0.0 beta.24 — optional session summary export

- Native File menu export from a fresh, owned primary view, with explicit Save confirmation. Strict native validation writes only the selected file, with fixed aggregate usage/coverage fields and separate optional llama.cpp server scope. Unknown counts stay null; true reported zero is retained. No session export is created automatically, no model or request identifiers, prompt/response text, endpoint or history in the JSON.
- Added strict numeric/schema, cancel/no-write and synthetic local-only save tests, plus two offscreen native WebKit freshness/owner/source-scope fixtures.

## 3.0.0 beta.23 — trustworthy power and source checks

- Estimated Ollama-related device uplift now requires a complete verified running inventory, fresh sensor baseline and samples, and one isolated request with matching model digest/session identity. Sampling gaps, request/model changes or transient overlapping requests cannot revive old active medians. Whole-Mac power stays separate.
- Device resource freshness is aged conservatively from earliest acquisition, so a delayed collection cannot make older CPU data look new.
- Usage/menu power labels specify Ollama even when the brain shows llama.cpp aggregate activity. Menu selects the freshest matched stream. Added native two-view, power scope and deterministic freshness regressions.
- Automatic source-only checks on the public repository, using the standard Apple Silicon hosted runner with read-only permissions and no artifacts, cache or binary publication.

## 3.0.0 beta.22 — explicit server activity visual source

- Optional primary brain source switch after explicit llama.cpp metrics start. Fresh server processing drives illustrative paths; queued/stale/hidden/unknown states do not simulate activity. A source label remains visible with panels hidden. Default Ollama remains separate, including exact routed counts, history, timeline and secondary request views.
- Compatible Responses API totals cover all clients with incomplete reported-field coverage; Codex is identified only by its reported product category. No raw User-Agent is retained. True zero and unknown remain distinct.
- Native Finder launcher checks that Python is ARM64 and meets the runtime version requirement; bundled production runtime stays isolated. Keyboard instructions clarify automatic orbit may resume after Escape. Added deterministic and native synthetic fixtures; no live llama.cpp or LM Studio runtime claim.

## 3.0.0 beta.21 — experimental llama.cpp metrics

- Explicit opt-in read-only `/metrics` polling for a trusted local llama.cpp server. Separate server-scope processed input (excluding cached tokens), output, active/queued requests and reported average throughput. No routing or inference.
- Baseline/gap/reset/disconnect remains unknown until consecutive valid samples; hidden windows pause and resume with a fresh baseline. Stop or origin/provider changes abort pending work. Ollama exact usage, request history and animation are unaffected.
- Native LM Studio discovery accepts documented nullable format, without inferring generation or locality. Added strict parser, app-owned endpoint and native WebKit isolation tests.

## 3.0.0 beta.20 — completion and inventory reliability

- Complete native and compatible API streams must have the expected terminal marker; malformed, truncated, ambiguous, unexpectedly encoded, or post-terminal application data remain unverified and do not commit exact usage counts. Valid multiline SSE remains compatible.
- Local inventory discovery has an absolute timeout and bounded response size. Stale health snapshots become unknown/nonroutable until fresh validated inventory returns.
- Added isolated fault tests covering cancellation, partial responses, terminal validation, absolute deadlines, recovery and no retained prompt text; four-view focus and animation regression included.
- Default startup no longer imports ambient historical metadata; new sessions start empty.

## 3.0.0 beta.19 — validation and source onboarding

- Local request framing rejects ambiguous JSON, duplicate framing, unsupported content types and incomplete, slow uploads before inference routing.
- Startup probe stays on its exact owned loopback endpoint, does not follow redirects or retain cookies, and discards unused monitor output. The local visualiser page restricts external subresources.
- Developer source launcher checks native Apple Silicon, macOS/SDK, Python and source prerequisites; verifies a staged app before replacement, refuses to replace a running viewer, and preserves rollback backups.

## 3.0.0 beta.18 — timing, accessibility and usage accuracy

- Frame-rate-independent material motion and damped orbit; brief whole-path flashes stay visible under lower adaptive refresh rates. More reliable decorative idle cadence.
- Model-identity epochs reject stale runner CPU/RSS samples. A later explicit model mismatch retracts provisional events; final reported totals remain separate. Disconnected totals are labelled last reported.
- Native Cut/Copy/Paste/Select All and owned-window close shortcuts; wide toolbar alignment and keyboard-only camera instructions for accessibility.

## 3.0.0 beta.17 — resource-aware rendering

- Adaptive rendering at native display cadence when budgets permit, with lower cadence for hidden/background/idle or observed local work under high device CPU load.
- Visible active telemetry retains 250 ms observation polling; confirmed idle and hidden windows poll less frequently with immediate, fresh resume.
- Bounded exact-route reuse for the static organic graph and slower idle runner checks, without caching moving amber geometry or changing API-reported usage accounting.
- More focused wire illumination and reduced diffuse glow; added performance, freshness, and visibility race regressions.

## 3.0.0 beta.16 — angular network source update

- Visualiser 1 uses straight graph edges, angular junctions and faceted concentric bands; connected flashes follow exact shortest paths.
- Fewer amber graph edges preserve the interconnected network while reducing rendering work.
- Added checks for straight-edge tracing, rotating cross-shell attachment and exact route weights; Visualiser 2 is unchanged.

## 3.0.0 beta.15 — cross-level source update

- Visualiser 1 has thin flexible connections from the central nucleus through its inner, middle and outer rotating rings and tilted gimbals.
- Shortest paths are selected at the current pose using real connected geometry; selected paths stay attached as the shells rotate.
- Added independent shortest-path, moving-contact and cross-level coverage tests.
- Visualiser 2, usage tracking, telemetry and the local build workflow remain unchanged.

## 3.0.0 beta.14 — source update

- Longer connected, woven and bent routes with exact shortest-path flashes in both visual styles.
- More visible decorative idle flashes, with conservative idle confirmation and separate activity counters.
- Intrinsic animation continues during drag; camera remains under your control. Native refresh-aware frame pacing and Retina canvas scaling.
- Removed redundant canvas captions while keeping the illustrative-activity and privacy explanations in usage details.
- Expanded regression coverage for drag, idle, route integrity and display pacing.

## 3.0.0 beta.11 — initial source release

- Native Apple Silicon macOS visualiser with connected, weighted shortest-path glows and separate decorative idle glows.
- Two visual styles, drag/zoom/momentum, Full Screen and independent request-focused windows sharing one monitor.
- Optional Ollama API-reported token tracking; local model discovery with read-only experimental other-runtime inventory.
- Device CPU, estimated RAM, interface RX/TX, matched runner activity/RSS and conditional power estimates.
- Optional menu-bar monitor. Desktop WidgetKit remains a source-only prototype.
- Local use through the source developer launcher; a signed binary release is not published yet.
