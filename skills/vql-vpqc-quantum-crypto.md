---
name: vql-vpqc-quantum-crypto
description: Bounded VQL quantum circuit simulation and VPQC cryptographic isolation boundaries.
---

# VQL & VPQC Skill (`vql v0.3.0`, `vpqc v0.4.0`)

## Quantum Simulation Bounds (`vql_simulate_circuit`)

- `statevector`: capped at `n_qubits <= 14` (`2^14 = 16,384` amplitudes) with
  `vql.sim.SimulationConfig` OOM admission.
- `stabilizer`: capped at `n_qubits <= 100` using Aaronson-Gottesman Clifford tableaux (`h`, `x`,
  `y`, `z`, `s`, `sdg`, `cx`, `cz`, `cy`, `swap` only; non-Clifford gates are rejected).
- `vql` uses canonical **little-endian** qubit ordering (`q_0` = LSB).

## Post-Quantum Cryptography Isolation (`vpqc`)

- `vpqc` maintains `dependencies: []` and zero `libcrypto` in default Pure-V builds (`ADR-004`).
- `science-mcp` NEVER exposes `vpqc` private keys or signing secrets via MCP tools;
  `ecosystem_version_check` reports `vpqc` expert-review gate status (`draft`/`unaudited` until
  independent cryptographic audit).
