---
name: vsciml-vsim-bounded-tools
description: Bounded VSciML 1D PINNs and VSim simulation-only control loops.
---

# VSciML & VSim Bounded Tools Skill (`vsciml v0.1.0`, `vsim v0.1.0`)

## Tools

- `vsciml_pinn_1d`: Solves 1D Poisson `-u''(x) = f(x)` on `[0, 1]` using
  `vsciml.pinn.solve_poisson_1d` (`epochs <= 500`, `n_collocation <= 64`, `hidden_dim <= 32`).
- `vsim_step_sim`: Runs closed-loop `CartPole` + `PIDController` simulation gated by
  `vsim.safety.SafetyInterlock` (`DeploymentMode.simulation_only`, `steps <= 2000`, `dt <= 0.1`).

## Safety Invariant

- Physical hardware actuation is unconditionally disabled in `science-mcp` (`ADR-008`).
