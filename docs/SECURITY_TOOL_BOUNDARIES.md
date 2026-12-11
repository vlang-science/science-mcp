# Science MCP Tool Security & Resource Boundaries

This specification documents the enforced bounds and negative guarantees for every MCP tool in
`vlang-science/science-mcp` (`ADR-008`).

## 1. Zero Arbitrary Code Execution Default

- `default_tool_descriptors` registers **only** 7 deterministic, strongly typed scientific tools.
- Forbidden arbitrary execution names (`run_shell`, `eval_v_code`, `exec_shell`, `execute_command`,
  `os_execute`, `run_command`, `shell`, `bash`, `sh`, `eval`) are explicitly rejected by
  `register_default_tools` and `new_science_mcp_server`.

## 2. Per-Tool Resource & Input Caps (`ToolPolicy`)

| Tool | Cap / Boundary | Enforcement |
|---|---|---|
| `vsl_solve_linear` | `1 <= N <= 256`, square finite `f64` matrix | Rejects oversized/non-square/NaN/Inf/singular inputs before LAPACK |
| `vsl_ode_rk45` | Allowed systems only (`harmonic`, `damped`, `exponential`), `max_steps <= 5000`, `t_end - t_start <= 1000` | Rejects arbitrary code strings & unbounded integration horizons |
| `vdl_query_summary` | Read-only CSV/JSONL inside `workspace_root`, `<= 1 MiB`, `<= 10,000` rows | Rejects `..`, NUL, `\`, `%2e`/`%2f`, `/`, `~`, and symlinks escaping `workspace_root` |
| `vql_simulate_circuit` | `statevector <= 14` qubits, `stabilizer <= 100` qubits, `gates <= 2000`, `shots <= 4096` | Enforces `vql.sim.SimulationConfig` OOM admission & Clifford gate restriction |
| `vsciml_pinn_1d` | `epochs <= 500`, `n_collocation <= 64`, `hidden_dim <= 32` | Fixed 1D Poisson RHS modes (`sin_pi`, `constant`) |
| `vsim_step_sim` | `DeploymentMode.simulation_only`, `steps <= 2000`, `0 < dt <= 0.1`, `|init_theta| <= 1.0` | Enforces `vsim.safety.SafetyInterlock`; hardware actuation disabled |
| `ecosystem_version_check` | Read-only `v.mod` metadata scan | Surfaces `hardware-unverified` GPU and `draft-unaudited` `vpqc` gate status |

## 3. HTTP Origin Validation

Streamable HTTP delegates `Origin` header verification to `vlib/mcp`'s `allowed_origins` guard.
By default (`allowed_origins: []`), requests carrying any non-loopback `Origin` receive HTTP `403`.
