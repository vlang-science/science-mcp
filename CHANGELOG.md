# Changelog

All notable changes to `vlang-science/science-mcp` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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
