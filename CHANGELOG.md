# Changes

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
