---
name: vsl-vtl-numerical
description: Bounded VSL linear algebra, ODE integration, and VDL read-only dataset inspection.
---

# VSL, VTL & VDL Numerical Skill (`vsl v0.2.0-beta.6`, `vtl v0.2.0-beta.6`, `vdl v0.1.0`)

## Bounded MCP Tools

- `vsl_solve_linear`: Solves dense `Ax = b` via `vsl.la.den_solve` with dimension cap
  `1 <= N <= 256` and finite/residual checks.
- `vsl_ode_rk45`: Integrates bounded IVPs (`harmonic`, `damped`, `exponential`) via Dormand-Prince
  `vsl.ode.solve_rk45` with `max_steps <= 5000`.
- `vdl_query_summary`: Read-only CSV/JSONL schema and summary statistics via `vdl.io.codecs` and
  `vdl.frame.DataFrame` within the allowlisted `workspace_root`.

## Best Practices

- Prefer `vsl.la` and `vsl.stats` over reimplementing BLAS/LAPACK loops.
- Always check `math.is_finite` and bounds before allocating matrices or reading untrusted files.
