# Science MCP Benchmarks

Reproducible single-core (`taskset -c 0`) `-prod` benchmarks measuring JSON-RPC dispatch and
bounded tool execution latency on `vlib/mcp` (`2025-11-25` & `2026-07-28`), paired with a
Python 3 `json` dispatch baseline.

## Running Locally

```bash
python3 science-mcp/benchmarks/run_benchmarks.py
```

See [`RESULTS.md`](./RESULTS.md) for measured environment details and recorded latencies.
