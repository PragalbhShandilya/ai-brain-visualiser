> Archived read-only design prototype. The hardened version is now integrated in the root local_inventory.py; do not use this earlier prototype as shipped implementation.

# AI Brain Visualiser · discovery prototype

Run `python3 -B -m unittest -v` in this directory. Standard library only. Tests mock HTTP and never contact a runtime.

1. Add an explicit disabled-by-default provider setting. Ask for a trusted HTTP origin with a port, e.g. `http://localhost:1234`, without a path or credentials. On a background worker, call `Inventory("lmstudio", origin).snapshot()` or `Inventory("openai-compatible", origin).snapshot()`. No automatic probes or port scans. Only numeric loopback is dialled. Refresh on demand, with one outstanding call and a UI deadline. The socket timeout is per operation, not an overall deadline.
2. In gemma-monitor.py, preserve OllamaProvider.snapshot and check_health. Add a separate provider_inventories array to Monitor.state. Never feed these rows into installed_models, model_ready, automatic selection, routing, runner or power attribution. Clear stale results on failure. A connected HTTP server can still have unavailable discovery. Render model names as text only. Keep IDs in memory. Endpoint namespace distinguishes local services but does not prove process or weight identity.
3. Show advertised, loaded, or load unknown. A reported empty instance list means no loaded instances. Installation, activity and usage remain unknown. Untrusted metadata is filtered conservatively and may exclude genuine models. Loopback does not prove inference locality. No authentication, TLS, fallback or redirect support. Only trust endpoints the user explicitly controls.
4. Future instrumentation requires separate explicit consent and independently verified local execution. Use a metadata-only completion event carrying provider ID, model ID, verified identity, request ID, terminal status, delivered flag, optional input/output counts and usage provenance. Deduplicate successfully delivered terminal events and accept only final provider-reported nonnegative integer counts. Missing stays null. Track activity separately. Never collect text, tool arguments, raw errors or credentials. No such proxy is implemented here.

Official specifications
- https://lmstudio.ai/docs/developer/rest/list
- https://platform.openai.com/docs/api-reference/models/list

Generic compatibility is conditional on the configured server implementing GET /v1/models. No live LM Studio, llama.cpp or MLX version was certified.
