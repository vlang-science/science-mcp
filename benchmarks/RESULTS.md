# Science MCP v0.1.0 Benchmark Results

Measured with pinned single-core execution (`taskset -c 0`) and `-prod` builds.

## Environment & Flags

- **Compiler:** `V 0.5.3 2ff4c3d` / `gcc`
- **Build flags:** `v -no-parallel -cc gcc -prod -cflags -fno-lto`
- **Pinning:** `taskset -c 0`, `VJOBS=1`, `systemd-run` (`MemoryMax=2G`, `MemorySwapMax=0`)
- **Reproduce:** `python3 benchmarks/run_benchmarks.py`

## Results

Measured over 500 JSON-RPC iterations / 200 tool iterations after 5 warm-up rounds:

| Benchmark | Mean Latency (us) | Notes |
|---|---:|---|
| `science_mcp_tools_list_us` | 40.153 | Full `InProcessTransport` HTTP + JSON-RPC `tools/list` dispatch |
| `science_mcp_vsl_solve_8x8_us` | 64.446 | End-to-end MCP `tools/call` + `vsl.la.den_solve` (`8x8`) |
| `science_mcp_vql_statevector_4q_us` | 36.391 | End-to-end MCP `tools/call` + 4-qubit GHZ statevector |
| `science_mcp_vql_stabilizer_16q_us` | 40.022 | End-to-end MCP `tools/call` + 16-qubit GHZ Clifford stabilizer |
| `science_mcp_resources_read_us` | 13.284 | End-to-end MCP `resources/read` (`backends/maturity`) |
| `python_jsonrpc_tools_list_us` | 7.201 | Python 3 `json.loads` / `json.dumps` micro-baseline (no HTTP/MCP dispatch) |
