# ADR-001: Bounded Typed MCP Tools and Zero Arbitrary Code Execution Default

**Status:** Accepted  
**Date:** 2026-12-11  
**Initiative:** `vlang-science/science-mcp` (implements org `ADR-008`)

## Context

Exposing scientific computing libraries (`vsl`, `vtl`, `vql`, `vdl`, `vsciml`, `vsim`) to AI
coding agents over the Model Context Protocol creates severe security and resource-exhaustion
risks if implemented as generic shell runners (`os.execute`) or dynamic V eval (`v run`).
Unbounded inputs can also trigger host OOM (e.g., allocating a 30-qubit quantum statevector) or
arbitrary host filesystem reads via path traversal.

## Decision

1. Build `science-mcp` natively on V `0.5.3` `vlib/mcp` (`2025-11-25` & `2026-07-28`) over stdio
   and localhost Streamable HTTP (`Origin` validation).
2. Expose **only** bounded, JSON-Schema-validated, typed scientific tools (`vsl_solve_linear`,
   `vsl_ode_rk45`, `vdl_query_summary`, `vql_simulate_circuit`, `vsciml_pinn_1d`, `vsim_step_sim`,
   `ecosystem_version_check`) and read-only resources/skills.
3. Enforce a **hard zero arbitrary execution default**: never register `run_shell`, `eval_v_code`,
   or unrestricted command execution tools, and assert this invariant in automated tests.
4. Enforce `v.mod` `name: 'science_mcp'` with a documented
   `~/.vmodules/science_mcp -> ~/.vmodules/science-mcp` symlink for VPM import compatibility.

## Consequences

- **Positive:** AI agents obtain safe, reproducible scientific capabilities with deterministic
  resource bounds and zero host shell exposure.
- **Negative:** Custom ad-hoc V expressions cannot be evaluated remotely through `science-mcp`;
  new analytical workloads must be added as reviewed, bounded tools.
