# Changelog

All notable changes to `vlang-science/science-mcp` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-12-26

### Added
- `cmd/science-mcp/`: Standalone CLI supporting `--stdio`, `--http 127.0.0.1:PORT`, `--http-path`,
  `--workspace`, `--allow-origin`, `--server-card`, `--list-tools`, `--list-ui`, `--no-ui`,
  `--no-tasks`, and `--version` (pure JSON-RPC on stdout, logs strictly on stderr).
- `ui/`: 10 self-contained, zero-CDN, WCAG 2.2 AA interactive MCP Apps views
  (`ui://vlang-science/{workbench,vsl,vtl,vdl,vql,vpqc,llm,langchain,vsciml,vsim}`) embedded via
  `$embed_dir` with strict `UiCsp`.
- `tools/`: Expanded from 7 to 32 bounded, typed scientific tools covering all 10 Vlang Science
  domains plus Studio bridge (preserving 100% backward compatibility with all v0.1.0 tools):
  - VSL: `vsl_fft_spectrum`, `vsl_stats_inference`, `vsl_roots_integrate`, `vsl_ml_analyze`
  - VTL: `vtl_tensor_stats`, `vtl_autograd_check`, `vtl_layer_analyzer`
  - VDL: Parquet in `vdl_query_summary`, `vdl_filter_aggregate`, and `vdl_profile_sketches`
  - VQL: density-matrix + Kraus noise in `vql_simulate_circuit`, `vql_qasm3_analyze`,
    `vql_qec_decode`, and `vql_variational_qis`
  - VPQC: `vpqc_params_selftest` (zero-secret export via `x.secret` + `secure_zero`),
    `vpqc_audit_migration`
  - llama.v / GGUF: pure-V bounded `llama_inspect_gguf`, `llama_memory_budget`
  - LangChainV: `langchainv_render_prompt`, `langchainv_dedup_similarity` (`x.lsh`),
    `langchainv_eval_trace`
  - VSciML: `vsciml_heat_neural_ode`, `vsciml_sindy_uq`
  - VSim: `vsim_robotics_rl` (DoublePendulum, Planar2LinkArm, MPC, RL under `simulation_only`)
  - Studio bridge: `studio_notebook_inspect`, `studio_pipeline_validate`, `studio_template_catalog`
- `server/`: Enabled MCP async Tasks (`enable_tasks: true`), MCP Apps (`enable_ui: true`),
  `/.well-known/mcp/server-card.json` discovery alias alongside `/mcp/server-card`,
  `completion/complete` handlers, and `ScienceMcpHttpHandler` returned by `http_handler()` for
  in-process mounting inside Vlang Science Studio.
- `skills/`: Expanded from 4 to 8 version-aware agent skills covering all 10 domains.

## [0.1.0] - 2026-12-11

### Added
- `server/`: Native MCP server built on V `0.5.3` `vlib/mcp` supporting both `2025-11-25`
  (stateful sessions) and `2026-07-28` (stateless discovery & per-request `_meta`), stdio and
  Streamable HTTP transports with `Origin` validation.
- `tools/`: Bounded, JSON-Schema-validated scientific tools (`vsl_solve_linear`, `vsl_ode_rk45`,
  `vdl_query_summary`, `vql_simulate_circuit`, `vsciml_pinn_1d`, `vsim_step_sim`,
  `ecosystem_version_check`), `langchainv.tools.Tool` adapter export, and negative security tests.
- `resources/`: Read-only `vlang-science://ecosystem/matrix`, `vlang-science://adrs/index`, and
  `vlang-science://backends/maturity` resources plus `science-workflow-plan` prompt.
- `skills/`: Version-aware MCP skills (`skills/*.md` + `skills.v`) registered via `enable_skills`.
- Governance & tooling: `bin/test`, `tools/audit_public_docs.py`, `Makefile`, `dangerfile.js`,
  `.github/workflows/{ci,v-lint,danger,mega-linter}.yml`, 3 runnable examples, and `-prod`
  single-core benchmarks.
