# Science MCP Examples

All examples compile and execute cleanly from `$VMODULES` via `./bin/test`:

| Example | Description |
|---|---|
| [`stdio_server/main.v`](./stdio_server/main.v) | Standalone server entrypoint MCP clients launch: `--stdio` or `--http 127.0.0.1:<port>` (no args prints usage + tool list) |
| [`stdio_roundtrip/main.v`](./stdio_roundtrip/main.v) | Demonstrates `ScienceMCPServer` stdio server mode (`--serve-stdio`) and self-contained JSON-RPC client round-trip (`vsl_solve_linear`, `vsl_ode_rk45`, `ecosystem_version_check`) |
| [`http_origin_and_tools/main.v`](./http_origin_and_tools/main.v) | Demonstrates Streamable HTTP `Origin` validation (`403` on untrusted origin, `200` on localhost) plus `vql_simulate_circuit`, `vsciml_pinn_1d`, and `vsim_step_sim` |
| [`skills_and_resources/main.v`](./skills_and_resources/main.v) | Demonstrates `2026-07-28` stateless MCP discovery, `vlang-science://` resources, `skills/list` / `skills/get`, and `langchainv` bounded tool adapter export |
