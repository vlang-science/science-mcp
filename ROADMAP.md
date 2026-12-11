# Science MCP Roadmap

Linked GitHub Project: [Vlang Science Ecosystem Tracker](https://github.com/orgs/vlang-science/projects) (`Project #8` — `science-mcp`).

## `v0.1.0` (Current Vertical Slice)
- [x] `server/`: Dual-stack `vlib/mcp` server (`2025-11-25` stateful & `2026-07-28` stateless),
      stdio JSON-RPC + localhost Streamable HTTP with `Origin` validation
- [x] `tools/`: Seven bounded, typed tools (`vsl_solve_linear`, `vsl_ode_rk45`,
      `vdl_query_summary`, `vql_simulate_circuit`, `vsciml_pinn_1d`, `vsim_step_sim`,
      `ecosystem_version_check`) with zero arbitrary execution default and negative security tests
- [x] `resources/`: Read-only MCP resources (`vlang-science://ecosystem/matrix`,
      `vlang-science://adrs/index`, `vlang-science://backends/maturity`) and the
      `science-workflow-plan` prompt
- [x] `skills/`: Version-aware reusable agent skills (`vlang-science-ecosystem`,
      `vsl-vtl-numerical`, `vql-vpqc-quantum-crypto`, `vsciml-vsim-bounded-tools`)
- [x] `langchainv` integration via `tools.to_langchain_tools`

## `v0.2.0` (Planned)
- [ ] Optional read-only Parquet/Arrow IPC metadata inspection in `vdl_query_summary`
- [ ] Cooperative cancellation & `notifications/progress` streaming for longer `vsciml`/`vql` runs
- [ ] 2026-07-28 MRTR elicitation prompt templates for multi-step scientific workflows
- [ ] MCP Registry packaging metadata and client interoperability conformance matrix
